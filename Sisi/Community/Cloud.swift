import Foundation
import Security

struct ServiceError: LocalizedError {
    let errorDescription: String?
    init(_ reason: String) { errorDescription = reason }
}

struct Session: Codable {
    struct Identity: Codable { let id: UUID }
    let access_token, refresh_token: String
    let user: Identity
}

private enum Vault {
    static var key: [String:Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: Bundle.main.bundleIdentifier ?? "Sisi",
         kSecAttrAccount as String: "session-\(Bundle.main.infoDictionary?["CloudHost"] as? String ?? "")"]
    }
    static func read() -> Session? {
        var request = key
        request[kSecReturnData as String] = true
        var result: CFTypeRef?
        guard SecItemCopyMatching(request as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return try? JSONDecoder().decode(Session.self, from: data)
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
    private var auth = Vault.read()
    private var refreshing: Task<Session, Error>?
    var user: UUID? { auth?.user.id }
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
                case "user_already_exists", "email_exists":
                    throw ServiceError("If you already have an account, choose Sign in and use your original password.")
                case "invalid_credentials":
                    throw ServiceError("Check your email and password. If you’re new to Sisi, choose Register.")
                case "weak_password":
                    throw ServiceError("Choose a stronger password with at least eight characters.")
                case "email_address_invalid", "validation_failed":
                    throw ServiceError("Check your email address and password and try again.")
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
                throw ServiceError("Sign-in couldn’t be verified. Check your email and password or sign in again.")
            }
            throw ServiceError("The service didn’t confirm this request. Refresh or try again.")
        }
        return data
    }

    func appleProviderEnabled() async throws -> Bool {
        struct Settings: Decodable {
            struct External: Decodable { let apple: Bool? }
            let external: External
        }
        let data = try await call("auth/v1/settings", method: "GET", login: true)
        return try JSONDecoder().decode(Settings.self, from: data).external.apple == true
    }

    func signIn(email: String, password: String, creating: Bool) async throws {
        let email = email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard email.contains("@"), !password.isEmpty else { throw ServiceError("Enter an email address and password.") }
        if creating && password.count < 8 { throw ServiceError("Choose a password with at least eight characters.") }
        let credentials = ["email":email, "password":password]
        let path = creating ? "auth/v1/signup" : "auth/v1/token?grant_type=password"
        let data = try await call(path, json: credentials, login: true)
        try accept(data)
    }

    func apple(_ idToken: String, nonce: String) async throws {
        let data = try await call("auth/v1/token?grant_type=id_token",
            json: ["provider":"apple", "id_token":idToken, "nonce":nonce], login:true)
        try accept(data)
    }

    private func accept(_ data: Data) throws {
        guard let credentials = try? JSONDecoder().decode(Session.self, from:data),
              !credentials.access_token.isEmpty, !credentials.refresh_token.isEmpty else {
            throw ServiceError("The service did not return a valid session. Please sign in again.")
        }
        try Vault.save(credentials)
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
        refreshing?.cancel()
        refreshing = nil
        try Vault.save(nil)
        auth = nil
        ColorBook.shared.open(nil)
    }

    func rpc<T: Decodable>(_ command: String, _ args: [String:Any] = [:]) async throws -> T {
        let data = try await call("rest/v1/rpc/color_wall", json:["action":command,"payload":args])
        return try JSONDecoder().decode(T.self, from: data)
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
