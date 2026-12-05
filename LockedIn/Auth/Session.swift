import Foundation
import FirebaseAuth
import FirebaseFirestore

/// Sesión global, como auth/session.go en Avante: escucha Firebase Auth y, con sesión,
/// el perfil, a quién sigo, a quién bloqueé y las notificaciones sin leer.
@MainActor
final class Session: ObservableObject {
    static let shared = Session()

    @Published private(set) var user: User?
    @Published private(set) var profile: UserProfile?
    @Published private(set) var loading = true
    @Published private(set) var following: [String] = []
    /// UIDs que bloqueé: su contenido se oculta en toda la app.
    @Published private(set) var blocked: [String] = []
    @Published private(set) var unreadNotifications = 0

    private var authHandle: AuthStateDidChangeListenerHandle?
    private let listeners = Listeners()
    private var listeningUid: String?
    private var lastPublished: [String: String] = [:]

    var uid: String? { user?.uid }

    /// Nombre y foto con los que actúo (likes, retos, notificaciones).
    var actor: Actor? {
        guard let user else { return nil }
        var name = profile?.nombre ?? ""
        if name.isEmpty { name = user.displayName ?? "" }
        if name.isEmpty { name = user.email?.components(separatedBy: "@").first ?? "Usuario" }
        return Actor(uid: user.uid, name: name, photoURL: profile?.photoURL ?? "")
    }

    func start() {
        guard authHandle == nil else { return }
        authHandle = Db.auth.addStateDidChangeListener { [weak self] _, user in
            Task { @MainActor in self?.onAuthChanged(user) }
        }
    }

    private func onAuthChanged(_ user: User?) {
        if let user, user.uid == listeningUid {
            self.user = user
            return
        }
        listeners.removeAll()
        listeningUid = user?.uid
        lastPublished = [:]
        self.user = user
        profile = nil
        following = []
        blocked = []
        unreadNotifications = 0
        loading = user != nil
        guard let uid = user?.uid else { return }

        listeners.watch(Db.user(uid)) { [weak self] snap, error in
            guard let self else { return }
            if error != nil {
                self.loading = false
                return
            }
            let profile = snap.flatMap { $0.exists ? $0.data().map(mapUserProfile) : nil }
            self.profile = profile
            self.loading = false
            // Mantiene al día la copia pública del perfil; solo escribe si algo cambió.
            if let profile {
                let serialized = publicProfileData(profile).mapValues { "\($0)" }
                if serialized != self.lastPublished {
                    self.lastPublished = serialized
                    Task { try? await Users.publishPublicProfile(uid: uid, profile: profile) }
                }
            }
        }
        listeners.watch(Db.userCol(uid, "following")) { [weak self] snap, _ in
            self?.following = snap?.documents.map(\.documentID) ?? []
        }
        listeners.watch(Db.userCol(uid, "blocked")) { [weak self] snap, _ in
            self?.blocked = snap?.documents.map(\.documentID) ?? []
        }
        listeners.watch(Db.userCol(uid, "notifications").whereField("read", isEqualTo: false)) { [weak self] snap, _ in
            self?.unreadNotifications = snap?.count ?? 0
        }
    }

    func login(email: String, password: String) async throws {
        try await Db.auth.signIn(withEmail: email.trimmingCharacters(in: .whitespaces).lowercased(), password: password)
    }

    func register(name: String, email: String, password: String) async throws {
        let result = try await Db.auth.createUser(withEmail: email.trimmingCharacters(in: .whitespaces).lowercased(), password: password)
        let user = result.user
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            let change = user.createProfileChangeRequest()
            change.displayName = clean
            try await change.commitChanges()
            try await Users.createProfile(uid: user.uid, nombre: clean, email: user.email)
        } catch {
            try? await user.delete()
            throw error
        }
    }

    func logout() {
        try? Db.auth.signOut()
    }
}

/// Mensaje en español para errores de acceso (mismos textos que la versión Expo).
func authErrorMessage(_ error: Error) -> String {
    if FirebaseErrors.isPermissionDenied(error) { return "No se pudo guardar tu perfil. Revisa las reglas de Firestore." }
    switch FirebaseErrors.authCode(error) {
    case 17007: return "Ese email ya tiene una cuenta."
    case 17004, 17009: return "Email o contraseña incorrectos."
    case 17008: return "Escribe un email válido."
    case 17005: return "Esta cuenta está desactivada."
    case 17011: return "No encontramos una cuenta con ese email."
    case 17026: return "La contraseña debe tener al menos 6 caracteres."
    case 17010: return "Demasiados intentos. Espera un momento."
    case 17020: return "Revisa tu conexión e inténtalo de nuevo."
    default: return "No se pudo completar el acceso. Inténtalo de nuevo."
    }
}

func isWrongPassword(_ error: Error) -> Bool {
    [17004, 17009].contains(FirebaseErrors.authCode(error) ?? 0)
}
