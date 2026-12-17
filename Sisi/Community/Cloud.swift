import Foundation
import Security

struct ServiceError: LocalizedError {
    let errorDescription: String?
    init(_ reason: String) { errorDescription = reason }
}

struct Session: Codable {
    struct Identity: Codable {
        let id: UUID
        // Sessions stored before device sign-in was introduced only contain an ID.
        let is_anonymous: Bool?
    }
    let access_token, refresh_token: String
    let user: Identity
}

private enum Vault {
    static var key: [String:Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: Bundle.main.bundleIdentifier ?? "Sisi",
         kSecAttrAccount as String: "session-\(Bundle.main.infoDictionary?["CloudHost"] as? String ?? "")"]
    }
    static func read() throws -> Session? {
        var request = key
        request[kSecReturnData as String] = true
        var result: CFTypeRef?
        let status = SecItemCopyMatching(request as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = result as? Data,
              let session = try? JSONDecoder().decode(Session.self, from: data),
              !session.access_token.isEmpty, !session.refresh_token.isEmpty else {
            throw ServiceError("Couldn’t open your account. Please unlock and try again.")
        }
        return session
    }
    static func save(_ session: Session?) throws {
        if let session {
            let attrs: [String:Any] = [kSecValueData as String: try JSONEncoder().encode(session),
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
    private var auth = try? Vault.read()
    private var signingIn = false
    private var roomWrite: Task<Set<String>, Error>?
    private var roomVersion = UUID()
    private var refreshing: Task<Session, Error>?
    var user: UUID? { auth?.user.id }
    var isDeviceAccount: Bool { auth?.user.is_anonymous == true }
    var configured: Bool { host.hasSuffix(".supabase.co") && !key.isEmpty && !key.contains("$(") }
    static let offline = "City wall is unavailable. You can still collect colors and keep your private book."
    private var generation = UUID()

    private func call(_ path: String, method: String = "POST", json: [String:Any]? = nil,
                      bytes: Data? = nil, type: String = "application/json", login: Bool = false,
                      retry: Bool = true) async throws -> Data {
        guard configured, let url = URL(string: "https://\(host)/\(path)"), url.host == host else {
            throw ServiceError(Self.offline)
        }
        let stamp = generation
        let token = auth?.access_token
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 40)
        req.httpMethod = method
        req.setValue(key, forHTTPHeaderField: "apikey")
        req.setValue(type, forHTTPHeaderField: "Content-Type")
        if !login {
            guard let token else { throw ServiceError("Sign in to use City wall.") }
            req.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        }
        if let json { req.httpBody = try JSONSerialization.data(withJSONObject: json) }
        else { req.httpBody = bytes }
        let (data, response) = try await session.data(for: req)
        guard generation == stamp else { throw CancellationError() }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 401 && !login && retry, let old = auth {
            if token == old.access_token {
                let task = refreshing ?? Task { () throws -> Session in
                    let raw = try await self.call("auth/v1/token?grant_type=refresh_token", json: ["refresh_token":old.refresh_token], login:true)
                    return try JSONDecoder().decode(Session.self, from: raw)
                }
                refreshing = task
                defer { refreshing = nil }
                let fresh = try await task.value
                guard stamp == generation, fresh.user.id == old.user.id else { throw CancellationError() }
                try Vault.save(fresh)
                auth = fresh
            }
            return try await call(path, method: method, json: json, bytes: bytes, type: type, retry:false)
        }
        guard (200...299).contains(status) else {
            let body = (try? JSONSerialization.jsonObject(with: data)) as? [String:Any]
            if body?["message"] as? String == "slow_down" {
                throw ServiceError("Please wait before sending more. Keep this page open and try again later.")
            }
            if body?["message"] as? String == "expired_upload" {
                throw ServiceError("This upload expired. Reopen the card in My book and submit it again.")
            }
            if login, let code = (body?["error_code"] as? String) ?? (body?["code"] as? String) {
                switch code {
                case "anonymous_provider_disabled", "signup_disabled":
                    throw ServiceError("Sign-in is unavailable right now. Please try again later.")
                case "refresh_token_not_found", "refresh_token_already_used", "session_not_found", "session_expired":
                    throw ServiceError("This session has expired. You can still open your book. Contact support before signing out.")
                case "over_request_rate_limit":
                    throw ServiceError("Too many attempts. Wait a little before trying again.")
                default: break
                }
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
        return data
    }

    func signInAnonymously() async throws {
        guard !signingIn, auth == nil else { throw CancellationError() }
        signingIn = true
        defer { signingIn = false }
        // A cold launch while locked must never replace an existing identity.
        let credentials: Session
        if let saved = try Vault.read() {
            credentials = saved
        } else {
            let data = try await call("auth/v1/signup", json: ["data": [String: String]()], login: true)
            guard let created = try? JSONDecoder().decode(Session.self, from: data),
                  created.user.is_anonymous == true,
                  !created.access_token.isEmpty, !created.refresh_token.isEmpty else {
                throw ServiceError("Couldn’t start a session. Please try again.")
            }
            try Vault.save(created)
            credentials = created
        }
        auth = credentials
        generation = UUID()
        ColorBook.shared.open(credentials.user.id)
    }

    func leave(deleting: Bool) async throws {
        if deleting {
            _ = try await call("functions/v1/remove-account", json: [:])
            try ColorBook.shared.eraseAccount()
        } else {
            _ = try? await call("auth/v1/logout?scope=local")
        }
        generation = UUID()
        roomWrite?.cancel()
        roomWrite = nil
        refreshing?.cancel()
        refreshing = nil
        try Vault.save(nil)
        auth = nil
        ColorBook.shared.open(nil)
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

    // Postgres Changes only invalidates the view. The authenticated RPC always
    // supplies the balance and unlocked cards together, including after a gap.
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

    func social<T: Decodable>(_ action: String, _ args: [String: Any] = [:]) async throws -> T {
        let data = try await call("rest/v1/rpc/sisi_social", json: ["action": action, "payload": args])
        return try JSONDecoder().decode(T.self, from: data)
    }

    // Old saves may arrive more than once. The server only imports missing keys,
    // including when an older client still has a room the user already removed.
    func savedRooms(setting room: Station? = nil, saved: Bool = false) async throws -> Set<String> {
        let current = generation
        let previous = roomWrite
        if room == nil {
            if let previous, let keys = try? await previous.value, current == generation { return keys }
            guard current == generation else { throw CancellationError() }
            try Task.checkCancellation()
            return try await syncRooms(room: nil, saved: false)
        }
        // Going back to Saved before a write completes must not show the previous state.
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
        let account = user
        do {
            _ = try await call("storage/v1/object/walks/" + path, bytes:data,
                               type: video ? "video/mp4" : "image/jpeg")
        } catch {
            // A dropped response may hide a completed immutable upload. Never overwrite an object.
            guard user == account, !Task.isCancelled,
                  let existing = try? await photo(path), existing == data else { throw error }
        }
    }

    func photo(_ path: String) async throws -> Data {
        try await call("storage/v1/object/authenticated/walks/" + path, method: "GET")
    }

    func stream(_ path: String) async throws -> URL {
        struct Signed: Decodable { let signedURL: String }
        let data = try await call("storage/v1/object/sign/walks/" + path, json:["expiresIn":90])
        let signed = try JSONDecoder().decode(Signed.self, from:data)
        guard signed.signedURL.hasPrefix("/object/sign/walks/"),
              let url = URL(string:"https://\(host)/storage/v1\(signed.signedURL)") else {
            throw ServiceError("Video unavailable. Please retry.")
        }
        return url
    }
}
