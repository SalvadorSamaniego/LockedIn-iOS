import Foundation

/*
 * Cuentas en Appwrite (correo y contraseña) con la misma forma que FirebaseAuth.
 * El usuario de la última sesión se guarda en el teléfono para abrir la app al instante;
 * en segundo plano se confirma con Appwrite que la sesión siga viva.
 * Los errores usan el dominio y los códigos de FirebaseAuth, así authErrorMessage() no cambia.
 */

enum AuthErrorCodes {
    static let domain = "FIRAuthErrorDomain"
    static let emailInUse = 17007
    static let wrongPassword = 17009
    static let invalidEmail = 17008
    static let userDisabled = 17005
    static let userNotFound = 17011
    static let weakPassword = 17026
    static let tooManyRequests = 17010
    static let network = 17020
    static let unknown = 17999
}

private func authError(_ code: Int, _ message: String) -> NSError {
    NSError(domain: AuthErrorCodes.domain, code: code, userInfo: [NSLocalizedDescriptionKey: message])
}

/// Errores de Appwrite → los mismos códigos que FirebaseAuth.
private func authCall<T>(_ body: () async throws -> T) async throws -> T {
    do {
        return try await body()
    } catch is NetworkError {
        throw authError(AuthErrorCodes.network, "Sin conexión")
    } catch let e as AppwriteError {
        if e.code == 429 { throw authError(AuthErrorCodes.tooManyRequests, "Demasiados intentos") }
        let message = e.message.lowercased()
        let code: Int
        switch e.type {
        case "user_invalid_credentials", "user_password_mismatch": code = AuthErrorCodes.wrongPassword
        case "user_already_exists", "user_email_already_exists": code = AuthErrorCodes.emailInUse
        case "user_blocked": code = AuthErrorCodes.userDisabled
        case "user_not_found": code = AuthErrorCodes.userNotFound
        default:
            if message.contains("email") { code = AuthErrorCodes.invalidEmail }
            else if message.contains("password") { code = AuthErrorCodes.weakPassword }
            else { code = AuthErrorCodes.unknown }
        }
        throw authError(code, e.message)
    }
}

struct AuthCredential {
    let email: String
    let password: String
}

enum EmailAuthProvider {
    static func credential(withEmail email: String, password: String) -> AuthCredential {
        AuthCredential(email: email, password: password)
    }
}

final class AuthDataResult {
    let user: User
    init(user: User) { self.user = user }
}

final class AuthStateDidChangeListenerHandle {
    fileprivate let id = UUID()
}

final class UserProfileChangeRequest {
    var displayName: String?
    private let user: User

    fileprivate init(_ user: User) {
        self.user = user
        displayName = user.displayName
    }

    func commitChanges() async throws {
        let name = displayName ?? ""
        try await authCall { try await Http.patch("/account/name", ["name": name]) }
        user.displayName = displayName
        Auth.auth().remember(user)
    }
}

final class User {
    let uid: String
    let email: String?
    fileprivate(set) var displayName: String?

    fileprivate init(uid: String, email: String?, displayName: String?) {
        self.uid = uid
        self.email = email
        self.displayName = displayName
    }

    func createProfileChangeRequest() -> UserProfileChangeRequest { UserProfileChangeRequest(self) }

    /// Confirma la contraseña: Appwrite la valida al "cambiarla" por la misma.
    @discardableResult
    func reauthenticate(with credential: AuthCredential) async throws -> AuthDataResult {
        try await authCall {
            try await Http.patch("/account/password", ["password": credential.password, "oldPassword": credential.password])
        }
        return AuthDataResult(user: self)
    }

    /// Desactiva la cuenta (desde la app no se puede borrar del todo) y cierra la sesión.
    func delete() async throws {
        try await authCall { try await Http.patch("/account/status", [:]) }
        Auth.auth().clearSession()
    }
}

final class Auth {
    private static let instance = Auth()
    static func auth() -> Auth { instance }

    private let defaults = UserDefaults.standard
    private let lock = NSLock()
    private var listeners: [UUID: (Auth, User?) -> Void] = [:]
    private var user: User?

    var currentUser: User? {
        lock.lock()
        defer { lock.unlock() }
        return user
    }

    private init() {
        if let uid = defaults.string(forKey: "lockedin-auth-uid") {
            user = User(uid: uid, email: defaults.string(forKey: "lockedin-auth-email"), displayName: defaults.string(forKey: "lockedin-auth-name"))
            // Confirma en segundo plano que la sesión guardada siga viva.
            Task {
                do {
                    let account = try await Http.get("/account")
                    self.setCurrent(self.userFrom(account))
                } catch let e as AppwriteError where e.code == 401 {
                    self.clearSession()
                } catch {
                    // Sin internet: se queda con la sesión guardada.
                }
            }
        }
    }

    func addStateDidChangeListener(_ listener: @escaping (Auth, User?) -> Void) -> AuthStateDidChangeListenerHandle {
        let handle = AuthStateDidChangeListenerHandle()
        lock.lock()
        listeners[handle.id] = listener
        lock.unlock()
        DispatchQueue.main.async { listener(self, self.currentUser) }
        return handle
    }

    func removeStateDidChangeListener(_ handle: AuthStateDidChangeListenerHandle) {
        lock.lock()
        listeners[handle.id] = nil
        lock.unlock()
    }

    @discardableResult
    func signIn(withEmail email: String, password: String) async throws -> AuthDataResult {
        let user: User = try await authCall {
            do {
                try await Http.post("/account/sessions/email", ["email": email, "password": password])
            } catch let e as AppwriteError where e.type == "user_session_already_exists" {
                // Ya había una sesión abierta en este teléfono: se cierra y se vuelve a intentar.
                _ = try? await Http.delete("/account/sessions/current")
                Http.clearCookies()
                try await Http.post("/account/sessions/email", ["email": email, "password": password])
            }
            let account = try await Http.get("/account")
            return userFrom(account)
        }
        setCurrent(user)
        RealtimeSocket.shared.restart()
        Hub.shared.refreshAll()
        return AuthDataResult(user: user)
    }

    func createUser(withEmail email: String, password: String) async throws -> AuthDataResult {
        guard password.count >= 8 else { throw authError(AuthErrorCodes.weakPassword, "La contraseña es muy corta.") }
        let user: User = try await authCall {
            // Appwrite solo deja crear cuentas sin sesión abierta.
            _ = try? await Http.delete("/account/sessions/current")
            Http.clearCookies()
            let userId = String(UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased().prefix(20))
            try await Http.post("/account", ["userId": userId, "email": email, "password": password])
            try await Http.post("/account/sessions/email", ["email": email, "password": password])
            let account = try await Http.get("/account")
            return userFrom(account)
        }
        setCurrent(user)
        RealtimeSocket.shared.restart()
        Hub.shared.refreshAll()
        return AuthDataResult(user: user)
    }

    func signOut() throws {
        Task {
            _ = try? await Http.delete("/account/sessions/current")
            Http.clearCookies()
            RealtimeSocket.shared.restart()
        }
        setCurrent(nil)
    }

    fileprivate func clearSession() {
        Http.clearCookies()
        setCurrent(nil)
        RealtimeSocket.shared.restart()
    }

    fileprivate func remember(_ user: User) {
        defaults.set(user.uid, forKey: "lockedin-auth-uid")
        defaults.set(user.email, forKey: "lockedin-auth-email")
        defaults.set(user.displayName, forKey: "lockedin-auth-name")
    }

    private func setCurrent(_ newUser: User?) {
        lock.lock()
        let changed = newUser?.uid != user?.uid || newUser?.displayName != user?.displayName
        user = newUser
        let list = Array(listeners.values)
        lock.unlock()
        if let newUser {
            remember(newUser)
        } else {
            ["lockedin-auth-uid", "lockedin-auth-email", "lockedin-auth-name"].forEach { defaults.removeObject(forKey: $0) }
        }
        if changed {
            DispatchQueue.main.async { list.forEach { $0(self, newUser) } }
        }
    }

    private func userFrom(_ account: Fields) -> User {
        let email = account["email"] as? String ?? ""
        let name = account["name"] as? String ?? ""
        return User(uid: account["$id"] as? String ?? "", email: email.isEmpty ? nil : email, displayName: name.isEmpty ? nil : name)
    }
}
