import Foundation
import Security

struct ServiceError: LocalizedError {
    let errorDescription: String?
    init(_ reason: String) { errorDescription = reason }
}

struct MemberUnavailable: LocalizedError {
    var errorDescription: String? { "This account is no longer available to you." }
}

struct LoginOptions: Decodable, Equatable {
    enum Mode { case oneTap, email }
    let mode: Mode
    let canRegister: Bool
    let emailAvailable: Bool
    static let preferenceKey = CodingUserInfoKey(rawValue: "Sisi.entry.preference")!

    init(from decoder: Decoder) throws {
        struct Settings: Decodable {
            struct Providers: Decodable {
                let anonymous_users: Bool
                let email: Bool
            }
            let external: Providers
            let disable_signup: Bool
        }
        let settings = try Settings(from: decoder)
        emailAvailable = settings.external.email
        if decoder.userInfo[Self.preferenceKey] as? String == "one_tap",
           settings.external.anonymous_users, !settings.disable_signup {
            mode = .oneTap
        } else if settings.external.email {
            mode = .email
        } else if settings.external.anonymous_users && !settings.disable_signup {
            mode = .oneTap
        } else {
            throw LoginIssue.unavailable
        }
        canRegister = mode == .email && !settings.disable_signup
    }
}

enum LoginIssue: Error {
    case unavailable, changed, confirmationRequired
}

enum SignInRequest {
    case oneTap
    case email(address: String, password: String, register: Bool)
}

struct Session: Codable {
    struct Identity: Codable {
        let id: UUID
        let is_anonymous: Bool?
        let email: String?
    }
    let access_token, refresh_token: String
    var user: Identity
    var linkingEmail: String?
    var erasure: UUID?
    var removalAccepted: Bool?

    static func newAnonymous(from data: Data) throws -> Session {
        guard let session = try? JSONDecoder().decode(Session.self, from:data),
              session.user.is_anonymous == true, !session.access_token.isEmpty,
              !session.refresh_token.isEmpty, session.erasure == nil, session.removalAccepted == nil else {
            throw ServiceError("Couldn’t start a session. Please try again.")
        }
        return session
    }

    static func emailSession(from data: Data, address: String, registering: Bool) throws -> Session {
        guard let session = try? JSONDecoder().decode(Session.self, from: data) else {
            if registering, let identity = try? JSONDecoder().decode(Identity.self, from: data),
               identity.email?.lowercased() == address.lowercased(), identity.is_anonymous != true {
                throw LoginIssue.confirmationRequired
            }
            throw ServiceError("Couldn’t open your account. Please sign in again.")
        }
        guard session.user.is_anonymous != true, session.user.email?.lowercased() == address.lowercased(),
              !session.access_token.isEmpty, !session.refresh_token.isEmpty,
              session.erasure == nil, session.removalAccepted == nil else {
            throw ServiceError("Couldn’t verify this account. Please sign in again.")
        }
        return session
    }
}

struct DeletionStatus: Decodable {
    enum State: String, Decodable { case unknown, accepted, complete }
    let state: State
    let receipt: UUID?
}

struct DeletionTicket: Codable {
    let deletionReceipt: UUID
}

private enum Vault {
    enum Entry {
        case session(Session)
        case deletion(DeletionTicket)
    }

    static var key: [String:Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: Bundle.main.bundleIdentifier ?? "Sisi",
         kSecAttrAccount as String: "session-\(Bundle.main.infoDictionary?["CloudHost"] as? String ?? "")"]
    }
    static func read() throws -> Entry? {
        var request = key
        request[kSecReturnData as String] = true
        var result: CFTypeRef?
        let status = SecItemCopyMatching(request as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = result as? Data else {
            throw ServiceError("Couldn’t open your account. Please unlock and try again.")
        }
        if let ticket = try? JSONDecoder().decode(DeletionTicket.self, from: data) {
            return .deletion(ticket)
        }
        guard let session = try? JSONDecoder().decode(Session.self, from: data),
              !session.access_token.isEmpty, !session.refresh_token.isEmpty else {
            throw ServiceError("Couldn’t open your account. Please unlock and try again.")
        }
        return .session(session)
    }
    static func save(_ session: Session?) throws {
        try store(session.map { try JSONEncoder().encode($0) })
    }
    static func saveTicket(_ ticket: DeletionTicket) throws {
        try store(JSONEncoder().encode(ticket))
    }
    private static func store(_ data: Data?) throws {
        if let data {
            let attrs: [String:Any] = [kSecValueData as String: data,
                                       kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly]
            var result = SecItemUpdate(key as CFDictionary, attrs as CFDictionary)
            if result == errSecItemNotFound {
                result = SecItemAdd(key.merging(attrs) { _,new in new } as CFDictionary, nil)
            }
            guard result == errSecSuccess else { throw ServiceError("This session couldn’t be stored securely.") }
        } else {
            let result = SecItemDelete(key as CFDictionary)
            guard result == errSecSuccess || result == errSecItemNotFound else {
                throw ServiceError("Unlock the device and try again.")
            }
        }
    }
}

@MainActor
final class Cloud {
    static let shared = Cloud()
    private let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        configuration.httpShouldSetCookies = false
        return URLSession(configuration: configuration)
    }()
    private let host = Bundle.main.infoDictionary?["CloudHost"] as? String ?? ""
    private let key = Bundle.main.infoDictionary?["PublishableKey"] as? String ?? ""
    private var stored = try? Vault.read()
    private var auth: Session? {
        get {
            guard case .session(let session)? = stored else { return nil }
            return session
        }
        set { stored = newValue.map(Vault.Entry.session) }
    }
    private var deletionTicket: DeletionTicket? {
        guard case .deletion(let ticket)? = stored else { return nil }
        return ticket
    }
    private var signingIn = false
    private var roomWrite: Task<Set<String>, Error>?
    private var roomVersion = UUID()
    private var refreshing: Task<Void, Error>?
    private(set) var sessionExpired = false
    var deletionSubmitted: Bool { deletionTicket != nil }
    var deletingAccount: Bool { auth?.erasure != nil || deletionSubmitted }
    var user: UUID? { deletingAccount ? nil : auth?.user.id }
    private var finishingRemoval = false
    private var lastSignupAttempt: Date?
    private struct Transfer {
        let id = UUID()
        let program: Bool
        let task: Task<Data, Error>
        var readers = 0
    }
    private var transfers = [String: Transfer]()
    private var programLinks = [String: (url: URL, until: ContinuousClock.Instant)]()
    private var quotaUntil: [String:Date] = [:]
    private var lastReport: [String: Date] = [:]
    private var deferredReports = Set<String>()

    func report(_ topic: String) {
        guard !deletingAccount else { return }
        guard let owner = user else { deferredReports.insert(topic); return }
        guard Date().timeIntervalSince(lastReport[topic] ?? .distantPast) >= 300 else { return }
        lastReport[topic] = Date()
        Task {
            guard owner == user else { return }
            do { _ = try await call("functions/v1/walk-media", json: ["topic": topic]) }
            catch { if owner == user { deferredReports.insert(topic) } }
        }
    }

    func flushReports() {
        guard user != nil else { return }
        for topic in Array(deferredReports) where Date().timeIntervalSince(lastReport[topic] ?? .distantPast) >= 300 {
            deferredReports.remove(topic)
            report(topic)
        }
    }
    var isDeviceAccount: Bool { auth?.user.is_anonymous == true || auth?.linkingEmail != nil }
    var linkingEmail: String? { auth?.linkingEmail }
    var accountEmail: String? { isDeviceAccount ? nil : auth?.user.email }
    var configured: Bool { host.hasSuffix(".supabase.co") && !key.isEmpty && !key.contains("$(") }
    static let offline = "Can’t load Moments. Check your connection and try again."
    private var generation = UUID() {
        didSet {
            checkedGuideImport = nil
            programLinks.removeAll()
            for transfer in transfers.values { transfer.task.cancel() }
            transfers.removeAll()
        }
    }

    private func call(_ path: String, method: String = "POST", json: [String:Any]? = nil,
                      bytes: Data? = nil, type: String = "application/json", login: Bool = false,
                      retry: Bool = true) async throws -> Data {
        guard configured, let url = URL(string: "https://\(host)/\(path)"), url.host == host else {
            throw ServiceError(Self.offline)
        }
        if deletingAccount && !path.hasPrefix("functions/v1/remove-account") && !path.hasPrefix("auth/v1/token") {
            throw CancellationError()
        }
        let stamp = generation
        let token = auth?.access_token
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: bytes == nil ? 16 : 60)
        if path == "auth/v1/settings" { req.timeoutInterval = 8 }
        if path.hasPrefix("rest/v1/sisi_entry?") { req.timeoutInterval = 8 }
        req.httpMethod = method
        req.setValue(key, forHTTPHeaderField: "apikey")
        req.setValue(type, forHTTPHeaderField: "Content-Type")
        if !login {
            guard let token else { throw ServiceError("Sign in to use Moments.") }
            req.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        }
        if let json { req.httpBody = try JSONSerialization.data(withJSONObject: json) }
        else { req.httpBody = bytes }
        let (data, response) = try await session.data(for: req)
        guard generation == stamp else { throw CancellationError() }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 401 && !login && retry, let old = auth {
            if token == old.access_token {
                if let refreshing {
                    try await refreshing.value
                } else {
                    let task = Task<Void, Error> {
                        let raw = try await self.call("auth/v1/token?grant_type=refresh_token",
                                                      json: ["refresh_token":old.refresh_token], login:true)
                        var fresh = try JSONDecoder().decode(Session.self, from:raw)
                        guard stamp == self.generation, fresh.user.id == old.user.id,
                              !fresh.access_token.isEmpty, !fresh.refresh_token.isEmpty else { throw CancellationError() }
                        fresh.erasure = self.auth?.erasure
                        fresh.linkingEmail = self.auth?.linkingEmail
                        fresh.removalAccepted = self.auth?.removalAccepted
                        try Vault.save(fresh)
                        self.auth = fresh
                        self.sessionExpired = false
                    }
                    refreshing = task
                    defer { if stamp == generation { refreshing = nil } }
                    try await task.value
                }
                guard stamp == generation else { throw CancellationError() }
            }
            return try await call(path, method: method, json: json, bytes: bytes, type: type, retry:false)
        }
        guard (200...299).contains(status) else {
            let body = (try? JSONSerialization.jsonObject(with: data)) as? [String:Any]
            if path.hasPrefix("auth/v1/recover?") || (path == "auth/v1/user" && method == "PUT") {
                if status == 429 { throw ServiceError("Too many attempts. Wait a minute and try again.") }
                switch body?["error_code"] as? String {
                case "weak_password": throw ServiceError("Use a longer password with letters, numbers and symbols.")
                case "same_password": throw ServiceError("Choose a password you haven’t used for this account.")
                case "email_exists", "user_already_exists":
                    throw ServiceError("That email can’t be linked. Use a different one. Your accounts won’t be merged.")
                default: break
                }
                if path.hasPrefix("auth/v1/recover?") {
                    throw ServiceError("Email delivery is unavailable. Try again later or contact Sisi support.")
                }
                throw ServiceError("Couldn’t save your changes. Check the details and try again.")
            }
            if body?["message"] as? String == "media_quota" {
                throw MediaLimitError()
            }
            if (status == 413 || status == 422) && path.contains("walk-media") {
                throw ServiceError("Use a JPEG up to 8 MB or an MP4 up to 20 seconds and 25 MB.")
            }
            if status == 408 || status == 429 && !login || (500...599).contains(status) {
                throw TemporaryFailure()
            }
            if body?["message"] as? String == "empty_text" {
                throw ServiceError("Enter text before saving.")
            }
            if body?["message"] as? String == "slow_down" {
                throw ServiceError("Please wait before sending more. Keep this page open and try again later.")
            }
            if body?["message"] as? String == "expired_upload" {
                throw ServiceError("This upload expired. Reopen the card in My book and submit it again.")
            }
            let signingInNow = path == "auth/v1/signup" || path == "auth/v1/token?grant_type=password"
            if signingInNow && status == 429 {
                throw ServiceError("Too many attempts. Wait a little before trying again.")
            }
            let code = (body?["error_code"] as? String) ?? (body?["code"] as? String)
            if code == "user_banned" {
                if !signingInNow, auth != nil { sessionExpired = true }
                throw ServiceError("Access to this account is restricted. Contact Sisi support for help.")
            }
            if body?["message"] as? String == "sign_in_required", !login, auth != nil {
                sessionExpired = true
                throw ServiceError("This account is no longer available. Contact support in Me if you need help.")
            }
            if signingInNow, let code {
                switch code {
                case "anonymous_provider_disabled", "email_provider_disabled", "signup_disabled":
                    throw LoginIssue.changed
                case "invalid_credentials", "invalid_grant":
                    throw ServiceError("Check your email and password and try again.")
                case "email_exists", "user_already_exists":
                    throw ServiceError("Can’t create an account with this email. Try signing in instead.")
                case "weak_password":
                    throw ServiceError("Choose a longer password with a mix of letters, numbers and symbols.")
                case "email_address_invalid", "validation_failed":
                    throw ServiceError("Check your email address and password and try again.")
                case "email_not_confirmed":
                    throw ServiceError("Confirm your email before signing in.")
                case "over_email_send_rate_limit":
                    throw ServiceError("Please wait before requesting another email.")
                default: break
                }
            }
            if login, let code {
                switch code {
                case "refresh_token_not_found", "refresh_token_already_used", "session_not_found", "session_expired":
                    if path == "auth/v1/token?grant_type=refresh_token", let current = auth,
                       json?["refresh_token"] as? String == current.refresh_token {
                        sessionExpired = true
                    }
                    throw ServiceError("This session has expired. You can still open your book. Contact support before signing out.")
                case "over_request_rate_limit":
                    throw ServiceError("Too many attempts. Wait a little before trying again.")
                default: break
                }
            }
            if body?["message"] as? String == "unavailable" {
                if path == "rest/v1/rpc/sisi_thread" || (path == "rest/v1/rpc/color_wall" && json?["action"] as? String == "person") {
                    throw MemberUnavailable()
                }
                throw ServiceError("This content is no longer available. Refresh to see the latest changes.")
            }
            if body?["message"] as? String == "mutual_required" {
                throw ServiceError("Messages require both people to follow each other and neither to be blocked. Your draft is here.")
            }
            if body?["message"] as? String == "filtered" {
                throw ServiceError("Please remove links or offensive language and try again.")
            }
            if login || status == 401 {
                throw ServiceError("Couldn’t verify your session. Check your connection and try again.")
            }
            throw ServiceError("The service didn’t confirm this request. Refresh or try again.")
        }
        if path == "rest/v1/rpc/sisi_coins", token == auth?.access_token {
            sessionExpired = false
        }
        return data
    }

    func loginOptions() async throws -> LoginOptions {
        async let preference = loginPreference()
        let data = try await call("auth/v1/settings", method: "GET", login: true)
        let decoder = JSONDecoder()
        decoder.userInfo[LoginOptions.preferenceKey] = try await preference
        do { return try decoder.decode(LoginOptions.self, from: data) }
        catch let error as LoginIssue { throw error }
        catch { throw LoginIssue.unavailable }
    }

    private func loginPreference() async throws -> String {
        struct Preference: Decodable { let preferred: String }
        let data = try await call("rest/v1/sisi_entry?select=preferred&limit=1", method: "GET", login: true)
        let rows = try JSONDecoder().decode([Preference].self, from: data)
        guard let method = rows.first?.preferred, method == "email" || method == "one_tap" else {
            throw LoginIssue.unavailable
        }
        return method
    }

    func requestReset(_ address: String) async throws {
        guard stored == nil, !signingIn else { throw CancellationError() }
        guard let pages = SitePage.base?.absoluteString.addingPercentEncoding(withAllowedCharacters: .alphanumerics) else {
            throw ServiceError("Password help is unavailable. Contact Sisi support.")
        }
        _ = try await call("auth/v1/recover?redirect_to=" + pages, json: ["email": address], login: true)
    }

    func changePassword(owner: UUID, password: String) async throws {
        guard owner == user, !isDeviceAccount, !signingIn else { throw CancellationError() }
        guard !sessionExpired else { throw ServiceError("Sign in again to change your password.") }
        signingIn = true
        defer { signingIn = false }
        let result = try await call("auth/v1/user", method: "PUT", json: ["password": password])
        let identity = try JSONDecoder().decode(Session.Identity.self, from: result)
        guard identity.id == owner, owner == user else { throw CancellationError() }
    }

    func linkEmail(owner: UUID, address: String, password: String) async throws {
        guard owner == user, isDeviceAccount, !signingIn else { throw CancellationError() }
        guard !sessionExpired else { throw ServiceError("This session has expired. Contact Sisi support before signing out.") }
        signingIn = true
        defer { signingIn = false }
        let options = try await loginOptions()
        guard options.emailAvailable else { throw ServiceError("Email sign-in is unavailable. Stay signed in and try later.") }
        let data = try await call("auth/v1/user", method: "GET")
        var identity = try JSONDecoder().decode(Session.Identity.self, from: data)
        guard var saved = auth, owner == user, identity.id == owner else { throw CancellationError() }
        if identity.is_anonymous == true {
            saved.linkingEmail = address
            try Vault.save(saved)
            auth = saved
            let result = try await call("auth/v1/user", method: "PUT", json: ["email": address])
            identity = try JSONDecoder().decode(Session.Identity.self, from: result)
            guard identity.id == owner, owner == user else { throw CancellationError() }
            if identity.is_anonymous == true || identity.email?.lowercased() != address.lowercased() {
                throw LoginIssue.confirmationRequired
            }
        }
        guard identity.email?.lowercased() == address.lowercased(), auth?.linkingEmail?.lowercased() == address.lowercased() else {
            throw ServiceError("Use the email you linked to this account. If you can’t access it, contact Sisi support.")
        }
        let updated = try await call("auth/v1/user", method: "PUT", json: ["password": password])
        let profile = try JSONDecoder().decode(Session.Identity.self, from: updated)
        guard var final = auth, owner == user, profile.id == owner, profile.is_anonymous != true,
              profile.email?.lowercased() == address.lowercased() else { throw CancellationError() }
        final.user = profile
        final.linkingEmail = nil
        try Vault.save(final)
        auth = final
    }

    struct ReportUpdate: Decodable {
        let kind, reason, created: String
        let resolved: String?
    }

    func reportUpdates() async throws -> [ReportUpdate] {
        let data = try await call("rest/v1/rpc/sisi_report_updates", json: [:])
        return try JSONDecoder().decode([ReportUpdate].self, from: data)
    }

    func restoreSessionIfNeeded() throws -> Bool {
        guard stored == nil, !signingIn, let saved = try Vault.read() else { return false }
        switch saved {
        case .session(let session): activate(session)
        case .deletion: stored = saved
        }
        return true
    }

    func signIn(_ request: SignInRequest) async throws {
        guard !signingIn, stored == nil else { throw CancellationError() }
        signingIn = true
        defer { signingIn = false }
        guard try Vault.read() == nil else {
            throw ServiceError("A saved session is available. Reopen Sisi to continue.")
        }
        let credentials: Session
        switch request {
        case .oneTap:
            guard Date().timeIntervalSince(lastSignupAttempt ?? .distantPast) >= 5 else {
                throw ServiceError("Wait a few seconds before signing in again.")
            }
            let current = try await loginOptions()
            guard current.mode == .oneTap else { throw LoginIssue.changed }
            lastSignupAttempt = Date()
            let data = try await call("auth/v1/signup", json: ["data": [String: String]()], login: true)
            credentials = try Session.newAnonymous(from: data)
        case let .email(address, password, register):
            let path = register ? "auth/v1/signup" : "auth/v1/token?grant_type=password"
            let data = try await call(path, json: ["email": address, "password": password], login: true)
            credentials = try Session.emailSession(from: data, address: address, registering: register)
        }
        try Vault.save(credentials)
        activate(credentials)
    }

    private func activate(_ credentials: Session) {
        auth = credentials
        sessionExpired = false
        generation = UUID()
        ColorBook.shared.open(user)
        flushReports()
    }

    func leave(deleting: Bool, expiredSession: Bool = false) async throws {
        guard !signingIn else { throw ServiceError("Wait for your account changes to finish.") }
        guard var saved = auth else { return }
        if deleting {
            _ = try await call("auth/v1/user", method:"GET")
            guard let renewed = auth, renewed.user.id == saved.user.id, !CityWallet.shared.settling else {
                throw ServiceError("Please retry after your account finishes syncing.")
            }
            saved = renewed
            saved.erasure = saved.erasure ?? UUID()
            try Vault.save(saved)
            auth = saved
        } else {
            guard !deletingAccount, expiredSession == sessionExpired else { throw CancellationError() }
            if !expiredSession {
                _ = try await call("auth/v1/logout?scope=local")
            }
            try Vault.save(nil)
            auth = nil
            sessionExpired = false
            ColorBook.shared.open(nil)
        }
        generation = UUID()
        roomWrite?.cancel()
        roomWrite = nil
        refreshing?.cancel()
        refreshing = nil
        quotaUntil.removeAll()
        lastReport.removeAll()
        deferredReports.removeAll()
    }

    func finishRemoval() async throws -> DeletionStatus.State {
        guard !finishingRemoval, deletingAccount else { throw CancellationError() }
        finishingRemoval = true
        defer { finishingRemoval = false }
        let path = "functions/v1/remove-account"
        if let ticket = deletionTicket {
            let data = try await call(path, json: ["status": ticket.deletionReceipt.uuidString], login: true)
            return try JSONDecoder().decode(DeletionStatus.self, from: data).state
        }
        guard let receipt = auth?.erasure, let owner = auth?.user.id else { throw CancellationError() }
        var phase = DeletionStatus.State.accepted
        if auth?.removalAccepted != true {
            let status = try await call(path, json: ["status": receipt.uuidString], login: true)
            var reply = try JSONDecoder().decode(DeletionStatus.self, from: status)
            if reply.state == .unknown {
                let data = try await call(path, json: ["receipt": receipt.uuidString])
                reply = try JSONDecoder().decode(DeletionStatus.self, from: data)
            }
            phase = reply.state
            guard phase != .unknown, var current = auth, current.erasure == receipt else {
                throw ServiceError("Deletion is not confirmed yet. Retry to check again.")
            }
            current.erasure = reply.receipt ?? receipt
            current.removalAccepted = true
            try Vault.save(current)
            auth = current
        }
        guard let code = auth?.erasure else { throw CancellationError() }
        ColorBook.shared.open(owner)
        try ColorBook.shared.eraseAccount()
        let ticket = DeletionTicket(deletionReceipt: code)
        try Vault.saveTicket(ticket)
        stored = .deletion(ticket)
        sessionExpired = false
        generation = UUID()
        return phase
    }

    func dismissDeletionStatus() throws {
        guard deletionSubmitted else { throw CancellationError() }
        try Vault.save(nil)
        stored = nil
        generation = UUID()
    }

    func coinHistory(sandbox: Bool, before: CoinEntry?) async throws -> [CoinEntry] {
        var args: [String: Any] = ["test_mode": sandbox]
        if let before { args["before_at"] = before.created; args["before_ref"] = before.ref }
        let data = try await call("rest/v1/rpc/sisi_history", json: args)
        return try JSONDecoder().decode([CoinEntry].self, from: data)
    }

    func thread(_ peer: UUID, known: [UUID], before: WallLine?) async throws -> ThreadUpdate {
        var args: [String: Any] = ["peer": peer.uuidString, "known": known.map { $0.uuidString }]
        if let before, let created = before.created {
            args["before_at"] = created
            args["before_id"] = before.id.uuidString
        }
        let data = try await call("rest/v1/rpc/sisi_thread", json: args)
        return try JSONDecoder().decode(ThreadUpdate.self, from: data)
    }

    func markRead(_ peer: UUID, ids: [UUID]) async throws {
        let data = try await call("rest/v1/rpc/sisi_thread", json: [
            "peer":peer.uuidString, "seen_ids":ids.map { $0.uuidString }
        ])
        guard try JSONDecoder().decode(Bool.self, from: data) else { throw TemporaryFailure() }
    }

    func coins(_ action: String, _ payload: [String: Any] = [:]) async throws -> CoinSnapshot {
        let data = try await call("rest/v1/rpc/sisi_coins", json: ["action": action, "payload": payload])
        return try JSONDecoder().decode(CoinSnapshot.self, from: data)
    }

    func checkCoinService() async throws {
        let data = try await call("functions/v1/verify-coins", json: ["check": Bundle.main.bundleIdentifier ?? ""])
        guard let reply = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              reply["ready"] as? Bool == true else {
            throw ServiceError("Purchases are unavailable right now.")
        }
    }

    func redeem(_ signedTransaction: String) async throws -> CoinSnapshot {
        let data = try await call("functions/v1/verify-coins", json: ["jws": signedTransaction])
        return try JSONDecoder().decode(CoinSnapshot.self, from: data)
    }

    func watchCoins(for owner: UUID, changed: @MainActor () async -> Void) async throws {
        guard let credentials = auth, owner == user, configured,
              let url = URL(string: "wss://\(host)/realtime/v1/websocket?apikey=\(key)&vsn=1.0.0"),
              url.host == host else { throw CancellationError() }
        let socket = session.webSocketTask(with: url)
        socket.resume()
        defer { socket.cancel(with: .goingAway, reason: nil) }
        let filter = ["schema": "public", "table": "sisi_wallets", "event": "UPDATE",
                      "filter": "owner=eq." + owner.uuidString.lowercased()]
        let payload: [String: Any] = ["config": ["postgres_changes": [filter]],
                                      "access_token": credentials.access_token]
        let join: [String: Any] = ["topic": "realtime:city-coins", "event": "phx_join",
                                   "payload": payload, "ref": "1"]
        let message = try JSONSerialization.data(withJSONObject: join)
        try await socket.send(.string(String(decoding: message, as: UTF8.self)))
        let heartbeat = Task {
            var count = 1
            do {
                while !Task.isCancelled {
                    try await Task.sleep(for: .seconds(20))
                    guard self.auth?.access_token == credentials.access_token else { break }
                    count += 1
                    try await socket.send(.string(#"{"topic":"phoenix","event":"heartbeat","payload":{},"ref":"\#(count)"}"#))
                }
            } catch { }
            socket.cancel(with: .goingAway, reason: nil)
        }
        defer { heartbeat.cancel() }
        try await withTaskCancellationHandler {
            while !Task.isCancelled && user == owner {
                let data: Data
                switch try await socket.receive() {
                case .data(let bytes): data = bytes
                case .string(let text): data = Data(text.utf8)
                @unknown default: return
                }
                guard let reply = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let event = reply["event"] as? String else { continue }
                if event == "phx_error" || event == "phx_close" { return }
                if event == "phx_reply" || event == "system" {
                    let response = reply["payload"] as? [String: Any]
                    if response?["status"] as? String == "error" { return }
                }
                if event == "postgres_changes" || event == "system" || reply["ref"] as? String == "1" {
                    await changed()
                }
            }
        } onCancel: {
            socket.cancel(with: .goingAway, reason: nil)
        }
    }

    func rpc<T: Decodable>(_ command: String, _ args: [String:Any] = [:]) async throws -> T {
        let data = try await call("rest/v1/rpc/color_wall", json:["action":command,"payload":args])
        return try JSONDecoder().decode(T.self, from: data)
    }

    func profile(_ id: UUID) async throws -> Photographer {
        guard user == id else { return try await rpc("person", ["id": id.uuidString]) }
        let data = try await call("rest/v1/rpc/sisi_my_profile", json: [:])
        let person = try JSONDecoder().decode(Photographer.self, from: data)
        guard user == id, person.id == id else { throw CancellationError() }
        return person
    }

    func submitAvatar(_ jpeg: Data, path: String, owner: UUID) async throws {
        guard user == owner else { throw CancellationError() }
        try await upload(jpeg, path: path)
        guard user == owner else { throw CancellationError() }
        do {
            try await apply("portrait", ["path": path])
        } catch {
            guard user == owner, NetworkPolicy.transient(error),
                  let current = try? await profile(owner),
                  current.pendingAvatar == path || current.avatar == path else { throw error }
        }
    }

    func liveDirectory() async throws -> Data {
        try await call("functions/v1/live-directory", method: "GET")
    }

    func roomCounts() async throws -> [String: Int] {
        let data = try await call("rest/v1/rpc/sisi_room_counts", json: [:])
        return try JSONDecoder().decode([String: Int].self, from: data)
    }

    func liveWalk<T: Decodable>(_ action: String, _ payload: [String: String]) async throws -> T {
        let data = try await call("rest/v1/rpc/sisi_party_room", json: ["action": action, "payload": payload])
        return try JSONDecoder().decode(T.self, from: data)
    }

    func social<T: Decodable>(_ action: String, _ args: [String: Any] = [:]) async throws -> T {
        let data = try await call("rest/v1/rpc/sisi_social", json: ["action": action, "payload": args])
        return try JSONDecoder().decode(T.self, from: data)
    }

    private var checkedGuideImport: UUID?

    enum GuideAction: String {
        case browse, following, blocked, profile, follow, unfollow, block, unblock, report, questions, answer
    }

    func guides<T: Decodable>(_ action: GuideAction, owner: UUID, id: String? = nil,
                              question: String? = nil, reason: String? = nil) async throws -> T {
        let book = ColorBook.shared
        guard user == owner, book.owner == owner.uuidString else { throw CancellationError() }
        var payload: [String: Any] = [:]
        if let id { payload["id"] = id }
        if let question { payload["question"] = question }
        if let reason { payload["reason"] = reason }
        if checkedGuideImport != owner, let legacy = try book.legacyGuideRelations() {
            payload["legacy"] = legacy
        }
        try Task.checkCancellation()
        let data = try await call("rest/v1/rpc/sisi_guides", json: ["action": action.rawValue, "payload": payload])
        guard user == owner, book.owner == owner.uuidString else { throw CancellationError() }
        let reply = try JSONDecoder().decode(T.self, from: data)
        if checkedGuideImport != owner {
            if payload["legacy"] != nil { try book.removeLegacyGuideRelations() }
            checkedGuideImport = owner
        }
        return reply
    }

    func savedRooms(setting room: Station? = nil, saved: Bool = false) async throws -> Set<String> {
        let current = generation
        let previous = roomWrite
        if room == nil {
            if let previous, let keys = try? await previous.value, current == generation { return keys }
            guard current == generation else { throw CancellationError() }
            try Task.checkCancellation()
            return try await syncRooms(room: nil, saved: false)
        }
        let version = UUID()
        roomVersion = version
        let write = Task { () throws -> Set<String> in
            _ = try? await previous?.value
            try Task.checkCancellation()
            guard current == self.generation else { throw CancellationError() }
            return try await self.syncRooms(room: room, saved: saved)
        }
        roomWrite = write
        defer { if version == roomVersion { roomWrite = nil } }
        return try await write.value
    }

    private func syncRooms(room: Station?, saved: Bool) async throws -> Set<String> {
        let book = ColorBook.shared
        guard let user, user.uuidString == book.owner else { throw CancellationError() }
        let legacy = (try? book.log().savedRooms) ?? []
        let known = legacy.intersection(Station.allCases.map(\.rawValue))
        var args: [String: Any] = ["import": Array(known)]
        if let room {
            args["room"] = room.rawValue
            args["saved"] = saved
        }
        let keys: [String] = try await social("rooms", args)
        guard self.user == user, book.owner == user.uuidString else { throw CancellationError() }
        if !known.isEmpty {
            _ = try? book.updateLog { $0.savedRooms?.subtract(known) }
        }
        return Set(keys)
    }

    func apply(_ command: String, _ args: [String:Any]) async throws {
        let ok: Bool = try await rpc(command, args)
        guard ok else { throw ServiceError("This change wasn’t saved. Refresh and try again.") }
    }

    func upload(_ data: Data, path: String, video: Bool = false) async throws {
        guard MediaLimits.acceptsUpload(data.count, video:video) else {
            throw ServiceError("Use a photo up to 8 MB or a clip up to 25 MB.")
        }
        let account = user
        if let end = quotaUntil["upload"], end > Date() { throw MediaLimitError() }
        do {
            _ = try await call("functions/v1/walk-media?key=" + path, bytes:data,
                               type: video ? "video/mp4" : "image/jpeg")
        } catch is MediaLimitError {
            if user == account { quotaUntil["upload"] = Self.nextMediaDay }
            throw MediaLimitError()
        } catch {
            guard user == account, !Task.isCancelled,
                  let existing = try? await photo(path), existing == data else { throw error }
        }
    }

    func discardProgramRequests() {
        programLinks.removeAll()
        for (key, transfer) in transfers where transfer.program {
            transfer.task.cancel()
            transfers[key] = nil
        }
    }

    private func downloadPhoto(_ url: URL) async throws -> (Data, HTTPURLResponse) {
        try Task.checkCancellation()
        let request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        let (data, response) = try await session.data(for: request)
        try Task.checkCancellation()
        guard let http = response as? HTTPURLResponse, http.url == url else {
            throw ServiceError("Media unavailable. Please retry.")
        }
        return (data, http)
    }

    private func photoResponse(_ path: String, program: Bool) async throws -> (Data, HTTPURLResponse) {
        if program {
            if let end = quotaUntil["sisi-programs"], end > Date() { throw MediaLimitError() }
            if let grant = programLinks[path], grant.until > .now {
                let result = try await downloadPhoto(grant.url)
                try Task.checkCancellation()
                guard [400, 401, 403].contains(result.1.statusCode) else { return result }
                programLinks[path] = nil
            }
        }
        let start = ContinuousClock.now
        let url = try await stream(path, program: program)
        let result = try await downloadPhoto(url)
        try Task.checkCancellation()
        if program, result.1.statusCode == 200 {
            programLinks = programLinks.filter { $0.value.until > .now }
            programLinks[path] = (url, start.advanced(by: .seconds(45)))
        }
        return result
    }

    func photo(_ path: String, program: Bool = false) async throws -> Data {
        try Task.checkCancellation()
        guard let owner = user else { throw CancellationError() }
        let key = "\(owner):\(program):\(path)"
        if let transfer = transfers[key] { return try await read(transfer, key: key) }
        let transfer = Task {
            try Task.checkCancellation()
            let (data, http) = try await photoResponse(path, program: program)
            try Task.checkCancellation()
            guard owner == user else { throw CancellationError() }
            guard http.statusCode == 200, !data.isEmpty, data.count <= (program ? 2_097_152 : 25_000_000) else {
                throw ServiceError("Media unavailable. Please retry.")
            }
            return data
        }
        let item = Transfer(program: program, task: transfer)
        transfers[key] = item
        defer { if transfers[key]?.id == item.id { transfers[key] = nil } }
        do { return try await read(item, key: key) }
        catch {
            if !Task.isCancelled, !transfer.isCancelled, owner == user, !(error is MediaLimitError) { report("media") }
            throw error
        }
    }

    private func read(_ transfer: Transfer, key: String) async throws -> Data {
        guard transfer.program else { return try await transfer.task.value }
        transfers[key]?.readers += 1
        return try await withTaskCancellationHandler {
            let bytes = try await transfer.task.value
            try Task.checkCancellation()
            return bytes
        } onCancel: {
            Task { @MainActor [weak self] in
                guard let self, self.transfers[key]?.id == transfer.id else { return }
                self.transfers[key]?.readers -= 1
                if self.transfers[key]?.readers == 0 {
                    self.transfers[key] = nil
                    transfer.task.cancel()
                }
            }
        }
    }

    private static var nextMediaDay: Date {
        let day = floor(Date().timeIntervalSince1970 / 86_400)
        return Date(timeIntervalSince1970: (day + 1) * 86_400)
    }

    func stream(_ path: String, program: Bool = false) async throws -> URL {
        struct Link: Decodable { let url: URL }
        let bucket = program ? "sisi-programs" : "walks"
        if let end = quotaUntil[bucket], end > Date() { throw MediaLimitError() }
        let data: Data
        let current = user
        do {
            data = try await call("functions/v1/walk-media", json:["kind":program ? "program" : "walk", "key":path])
        } catch is MediaLimitError {
            if current == user { quotaUntil[bucket] = Self.nextMediaDay }
            throw MediaLimitError()
        }
        let url = try JSONDecoder().decode(Link.self, from:data).url
        guard url.scheme == "https", url.host == host, url.user == nil, url.password == nil,
              url.path == "/storage/v1/object/sign/\(bucket)/\(path)" else {
            throw ServiceError("Media unavailable. Please retry.")
        }
        return url
    }
}

struct MediaLimitError: LocalizedError {
    var errorDescription: String? { "Today’s media limit is reached. Try again after midnight UTC." }
}

struct TemporaryFailure: LocalizedError {
    var errorDescription: String? { "The service is busy. Please try again shortly." }
}

enum NetworkPolicy {
    static func transient(_ error: Error) -> Bool {
        if error is TemporaryFailure { return true }
        guard let error = error as? URLError else { return false }
        return [.timedOut, .cannotConnectToHost, .networkConnectionLost, .notConnectedToInternet,
                .dnsLookupFailed, .cannotFindHost, .dataNotAllowed, .internationalRoamingOff].contains(error.code)
    }

    static func delay(base: Int, failures: Int) -> Int {
        min(90, base * (1 << min(4, max(0, failures))))
    }
}
