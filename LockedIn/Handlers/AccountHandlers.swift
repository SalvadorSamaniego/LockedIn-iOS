import Foundation

// MARK: - Acceso

@MainActor
final class LoginHandler: ObservableObject {
    @Published var registering = false
    @Published var name = ""
    @Published var email = ""
    @Published var password = ""
    @Published var confirm = ""
    @Published private(set) var error = ""
    @Published private(set) var submitting = false

    func toggleMode() {
        error = ""
        registering.toggle()
    }

    func submit() {
        error = ""
        let mail = email.trimmingCharacters(in: .whitespaces).lowercased()
        if mail.isEmpty || password.isEmpty || (registering && name.trimmingCharacters(in: .whitespaces).isEmpty) {
            error = "Completa todos los campos para continuar."
            return
        }
        if registering && password != confirm {
            error = "Las contraseñas no coinciden."
            return
        }
        if registering && password.count < 8 {
            error = "La contraseña debe tener al menos 8 caracteres."
            return
        }
        submitting = true
        Task {
            do {
                if registering { try await Session.shared.register(name: name, email: mail, password: password) }
                else { try await Session.shared.login(email: mail, password: password) }
            } catch {
                self.error = authErrorMessage(error)
            }
            submitting = false
        }
    }
}

/// Bienvenida en 3 pasos: propósito, ejes de enfoque y comunidades.
@MainActor
final class WelcomeHandler: ObservableObject {
    static let maxFocus = 3
    static let steps = ["Propósito", "Ejes", "Evaluación", "Comunidades", "Despertar"]
    static let wakeTimes: [(Int, Int)] = [(5, 0), (5, 30), (6, 0), (6, 30), (7, 0), (7, 30), (8, 0), (8, 30), (9, 0), (10, 0)]
    static let ideas = [
        "Ser la mejor versión de mí para mi familia.",
        "Construir una carrera de la que me sienta orgulloso.",
        "Tener la salud y la energía para todo lo que quiero.",
        "Ser libre: no depender de nadie.",
    ]

    @Published private(set) var step = 0
    @Published var proposito: String
    @Published private(set) var focus: [Axis]
    @Published private(set) var picked: [String] = []
    @Published private(set) var saving = false
    @Published var wake: MorningSettings?
    /// "Del 1 al 10, ¿cómo estás en cada área?" (arranca en 5).
    @Published var evaluation: [Axis: Int] = Dictionary(uniqueKeysWithValues: Axis.allCases.map { ($0, 5) })
    private var touched = false

    init() {
        let profile = Session.shared.profile
        proposito = profile?.proposito ?? ""
        focus = (profile?.ejesFoco ?? []).compactMap(Axis.orNil)
    }

    var firstName: String { (Session.shared.profile?.nombre ?? "").split(separator: " ").first.map(String.init) ?? "" }

    var canContinue: Bool {
        switch step {
        case 0: return proposito.trimmingCharacters(in: .whitespaces).count >= 3
        case 1: return !focus.isEmpty
        default: return true
        }
    }

    /// Comunidades de los ejes elegidos primero; luego el resto.
    var suggested: [Community] {
        communities.filter { focus.contains($0.axis) } + communities.filter { !focus.contains($0.axis) }
    }

    func toggleFocus(_ axis: Axis) {
        if let i = focus.firstIndex(of: axis) { focus.remove(at: i) } else if focus.count < Self.maxFocus { focus.append(axis) }
    }

    func toggleCommunity(_ id: String) {
        touched = true
        if let i = picked.firstIndex(of: id) { picked.remove(at: i) } else { picked.append(id) }
    }

    func back() { if step > 0 { step -= 1 } }

    func next() {
        if step == 1 && !touched {
            // Preselecciona una comunidad por cada eje elegido.
            let perAxis = focus.compactMap { axis in communities.first { $0.axis == axis }?.id }
            var seen = Set<String>()
            picked = ((Session.shared.profile?.comunidades ?? []) + perAxis).filter { seen.insert($0).inserted }
        }
        if step < Self.steps.count - 1 { step += 1 } else { finish() }
    }

    func finish(skip: Bool = false) {
        guard !saving, let uid = Session.shared.uid else { return }
        saving = true
        // Sin hora elegida (u Omitir): la frase llega a las 7:00 a. m.
        MorningQuote.save(skip ? .default : (wake ?? .default))
        let answers = skip ? OnboardingAnswers(proposito: "", ejesFoco: [], comunidades: []) : OnboardingAnswers(proposito: proposito, ejesFoco: focus, comunidades: picked, evaluacion: evaluation)
        Task {
            _ = await Reminders.requestPermission()
            await MorningQuote.sync()
            do {
                // La raíz pasa al inicio en cuanto el perfil marca la bienvenida como completada.
                try await Users.completeOnboarding(uid: uid, answers: answers)
            } catch {
                saving = false
                Alerts.show("No se pudo guardar", "Revisa tu conexión e inténtalo de nuevo.")
            }
        }
    }
}

// MARK: - Perfil

struct ProfileItem: Identifiable {
    let id: String
    let axis: Axis?
    let symbol: String
    let label: String
    let text: String
    let meta: String
}

enum ProfileTab: String, CaseIterable { case logros = "Logros", retos = "Retos", metas = "Metas" }

/// Mi perfil: estadísticas, insignias, calendario de actividad y edición.
@MainActor
final class ProfileHandler: ObservableObject {
    @Published private(set) var posts: [ProfileItem] = []
    /// Mis publicaciones completas para la cuadrícula del perfil (la más reciente primero).
    @Published private(set) var gridPosts: [FeedPost] = []
    @Published private(set) var goals: [ProfileItem] = []
    @Published private(set) var goalsDone = 0
    @Published private(set) var challenges: [ProfileItem] = []
    @Published private(set) var challengesDone = 0
    @Published private(set) var followers = 0
    @Published var tab: ProfileTab = .retos
    @Published private var postDays: [Int: Int] = [:]
    @Published private var axisDays: [Int: Int] = [:]
    private let listeners = Listeners()

    @Published private(set) var editing = false
    @Published private(set) var saving = false
    @Published var nombre = ""
    @Published var bio = ""
    @Published var proposito = ""
    /// 0 = automático; 1 a 5 = color elegido (ver avatarPalette).
    @Published var avatarColor = 0

    var activity: [Int: Int] { postDays.merging(axisDays, uniquingKeysWith: +) }

    init() {
        guard let uid = Session.shared.uid else { return }
        listeners.watch(Posts.byAuthor(uid)) { [weak self] snap, _ in
            let docs = snap?.documents ?? []
            self?.postDays = Self.dayCounts(docs)
            self?.gridPosts = docs.map(postFrom).sorted { $0.createdAt > $1.createdAt }
            self?.posts = docs.map { ($0.documentID, $0.data(with: .estimate)) }
                .sorted { ($0.1.date("createdAt") ?? Date()) > ($1.1.date("createdAt") ?? Date()) }
                .map { id, d in
                    let axis = Axis.of(d.str("eje"))
                    return ProfileItem(id: id, axis: axis, symbol: axis.symbol, label: d.str("eje"), text: d.str("text"), meta: "\(d.int("likes"))")
                }
        }
        listeners.watch(Goals.mine(uid)) { [weak self] snap, _ in
            let list = snap?.documents.map { mapGoal($0.documentID, $0.data(with: .estimate)) } ?? []
            self?.goalsDone = list.filter { !$0.steps.isEmpty && $0.completed }.count
            self?.goals = list.map { ProfileItem(id: $0.id, axis: $0.axis, symbol: $0.axis.symbol, label: $0.axis.label, text: $0.name, meta: "\($0.doneSteps)/\($0.steps.count)") }
        }
        listeners.watch(Challenges.mine(uid)) { [weak self] snap, _ in
            let docs = snap?.documents ?? []
            var done = 0
            self?.challenges = docs.map { doc in
                let d = doc.data(with: .estimate)
                let progress = d.int("progress")
                if progress >= 100 { done += 1 }
                let tag = d.str("hashtag")
                return ProfileItem(id: doc.documentID, axis: nil, symbol: "bolt.fill", label: progress >= 100 ? "Reto completado" : "Reto activo",
                                   text: (tag.isEmpty ? "" : "\(tag) · ") + d.str("name"), meta: "\(progress)%")
            }
            self?.challengesDone = done
        }
        listeners.watch(Db.userCol(uid, "followers")) { [weak self] snap, _ in self?.followers = snap?.count ?? 0 }
        listeners.watch(Db.userCol(uid, "axisEntries")) { [weak self] snap, _ in self?.axisDays = Self.dayCounts(snap?.documents ?? []) }
    }

    /// Cuántas actividades hubo cada día del mes actual.
    private static func dayCounts(_ docs: [QueryDocumentSnapshot]) -> [Int: Int] {
        let cal = Calendar.current
        let now = Date()
        var out: [Int: Int] = [:]
        for doc in docs {
            guard let date = doc.data(with: .estimate).date("createdAt"), cal.isDate(date, equalTo: now, toGranularity: .month) else { continue }
            out[cal.component(.day, from: date), default: 0] += 1
        }
        return out
    }

    var items: [ProfileItem] {
        switch tab {
        case .logros: return posts
        case .retos: return challenges
        case .metas: return goals
        }
    }

    func startEditing() {
        let s = Session.shared
        nombre = s.profile?.nombre.isEmpty == false ? s.profile!.nombre : (s.user?.displayName ?? "")
        bio = s.profile?.bio ?? ""
        proposito = s.profile?.proposito ?? ""
        avatarColor = s.profile?.avatarColor ?? 0
        editing = true
    }

    func cancel() { editing = false }

    func save() {
        guard let uid = Session.shared.uid else { return }
        saving = true
        Task {
            do {
                try await Users.updateProfileInfo(uid: uid, nombre: nombre, bio: bio, proposito: proposito, avatarColor: avatarColor)
                editing = false
                Alerts.toast("Perfil actualizado")
            } catch {
                Alerts.show("No se pudo guardar", error.localizedDescription)
            }
            saving = false
        }
    }
}

// MARK: - Notificaciones y ajustes

@MainActor
final class NotificationsHandler: ObservableObject {
    @Published private(set) var items: [AppNotification] = []
    @Published private(set) var loading = true
    @Published private(set) var error = ""
    private let listeners = Listeners()

    init() {
        guard let uid = Session.shared.uid else { return }
        listeners.watch(Db.userCol(uid, "notifications").order(by: "createdAt", descending: true).limit(to: 50)) { [weak self] snap, error in
            guard let self else { return }
            if error != nil { self.error = "No se pudieron cargar tus notificaciones." }
            else { self.items = snap?.documents.map { Notifications.map($0.documentID, $0.data(with: .estimate)) } ?? []; self.error = "" }
            self.loading = false
        }
    }

    func markRead(_ ids: [String]) {
        guard let uid = Session.shared.uid else { return }
        Task {
            do { try await Notifications.markRead(uid, ids) } catch { Alerts.show("No se pudo actualizar", "Inténtalo de nuevo.") }
        }
    }
}

@MainActor
final class SettingsHandler: ObservableObject {
    @Published private(set) var saving = false
    @Published private(set) var blocked: [Target] = []
    @Published var deleteOpen = false
    @Published var password = ""
    @Published private(set) var deleting = false
    @Published private(set) var deleteError = ""
    private let listeners = Listeners()

    static let hours = [7, 8, 9, 12, 18, 20, 21, 22]

    @Published private(set) var morning = MorningQuote.load()

    /// Activar la frase de la mañana pide permiso primero; si se niega, no se activa.
    func saveMorning(_ next: MorningSettings) {
        Task {
            if next.activo, !(await Reminders.requestPermission()) {
                Alerts.show("Permiso necesario", "Activa las notificaciones de Locked In en Ajustes del iPhone para recibir la frase del día.")
                return
            }
            morning = next
            MorningQuote.save(next)
        }
    }

    static func label(_ hour: Int) -> String {
        "\(hour % 12 == 0 ? 12 : hour % 12):00 \(hour < 12 ? "a. m." : "p. m.")"
    }

    init() {
        guard let uid = Session.shared.uid else { return }
        listeners.watch(Db.userCol(uid, "blocked")) { [weak self] snap, _ in
            self?.blocked = snap?.documents.map { Target(uid: $0.documentID, nombre: $0.data().str("nombre", "Usuario")) } ?? []
        }
    }

    /// Activar pide permiso de notificaciones primero; si se niega, no se guarda.
    func save(_ next: ReminderSettings) {
        guard let uid = Session.shared.uid, !saving else { return }
        saving = true
        Task {
            if next.activo, !(await Reminders.requestPermission()) {
                Alerts.show("Permiso necesario", "Activa las notificaciones de Locked In en Ajustes del iPhone para recibir el recordatorio.")
                saving = false
                return
            }
            do { try await Users.updateReminder(uid: uid, settings: next) } catch {
                Alerts.show("No se pudo guardar", "Revisa tu conexión e inténtalo de nuevo.")
            }
            saving = false
        }
    }

    func unblock(_ uid: String) {
        guard let me = Session.shared.uid else { return }
        Task { try? await Moderation.unblock(myUid: me, targetUid: uid) }
    }

    func logout() {
        Alerts.confirm("Cerrar sesión", "¿Seguro que quieres salir de tu cuenta?", "Cerrar sesión") { Session.shared.logout() }
    }

    func closeDelete() {
        deleteOpen = false
        password = ""
        deleteError = ""
    }

    func deleteAccount() {
        guard !password.isEmpty, !deleting else { return }
        Alerts.confirm("Eliminar cuenta", "Se borrarán tu perfil, tus logros, retos, metas y seguidores. No se puede deshacer.", "Eliminar para siempre") { [weak self] in
            guard let self else { return }
            self.deleting = true
            self.deleteError = ""
            Task {
                do {
                    try await Account.delete(password: self.password)
                } catch {
                    self.deleteError = isWrongPassword(error) ? "La contraseña no es correcta."
                        : FirebaseErrors.authCode(error) == 17010 ? "Demasiados intentos. Espera unos minutos."
                        : "No se pudo eliminar la cuenta. Revisa tu conexión e inténtalo de nuevo."
                    self.deleting = false
                }
            }
        }
    }
}
