import Foundation
import FirebaseFirestore

private let milestones: Set<Int> = [7, 14, 21, 30, 60, 90]

func challengeAchievement(_ c: MyChallenge, day: Int, name: String?) -> Achievement {
    let completed = day >= c.durationDays
    return Achievement(
        kicker: completed ? "Reto completado" : "Día \(day) de \(c.durationDays)",
        big: "\(day)",
        bigLabel: day == 1 ? "día cumplido" : (completed ? "días, sin fallar" : "días cumplidos"),
        title: c.name,
        hashtag: c.hashtag,
        name: name ?? ""
    )
}

/// Check-in compartido por la tarjeta y el detalle del reto (antes useCheckIn).
@MainActor
class CheckInHandler: ObservableObject {
    @Published private(set) var busyId: String?
    @Published var achievement: Achievement?
    let listeners = Listeners()

    func checkIn(_ c: MyChallenge) {
        let session = Session.shared
        guard let uid = session.uid, busyId == nil else { return }
        busyId = c.id
        Task {
            defer { busyId = nil }
            do {
                let result = try await Challenges.checkIn(uid: uid, id: c.id)
                if result.already { return }
                // El check-in también cuenta como avance en el eje (racha global y puntos).
                try? await Users.recordAxisProgress(uid: uid, axis: c.axis, description: "Reto \(c.hashtag.isEmpty ? c.name : c.hashtag): día \(result.day)")
                let actor = session.actor
                if c.shared, let actor { Task { await Challenges.notifyPassed(actor: actor, challenge: c, day: result.day) } }
                if result.completed { try? await Users.awardPoints(uid: uid, rewardId: "challenge-complete-\(c.id)", points: 20, reason: "completar-reto") }
                if result.completed || milestones.contains(result.day) {
                    achievement = challengeAchievement(c, day: result.day, name: actor?.name)
                }
            } catch {
                Alerts.show("No se pudo registrar", "Revisa tu conexión e inténtalo de nuevo.")
            }
        }
    }
}

enum RetosMode { case all, active, popular }

/// Mis retos, retos populares y creación de retos.
@MainActor
final class ChallengesHandler: CheckInHandler {
    @Published private(set) var myChallenges: [MyChallenge] = []
    @Published private(set) var loadedMine = false
    @Published private(set) var publicChallenges: [PublicChallenge] = []
    @Published private(set) var joiningId: String?

    // Formulario "Crear reto"
    @Published var formOpen = false
    @Published var name = ""
    @Published var axis: Axis?
    @Published var duration = 30
    @Published var description = ""
    @Published var privacy: ChallengeVisibility = .publico
    @Published private(set) var creating = false

    override init() {
        super.init()
        if let uid = Session.shared.uid {
            listeners.watch(Challenges.mine(uid)) { [weak self] snap, _ in
                self?.myChallenges = snap?.documents.map { mapMyChallenge($0.documentID, $0.data(with: .estimate)) } ?? []
                self?.loadedMine = true
            }
        }
        listeners.watch(Challenges.popular()) { [weak self] snap, _ in
            self?.publicChallenges = snap?.documents.map { mapPublicChallenge($0.documentID, $0.data(with: .estimate)) } ?? []
        }
    }

    /// Pendientes de hoy primero; los terminados al final.
    var mine: [MyChallenge] {
        myChallenges.sorted { rank($0) < rank($1) }
    }

    private func rank(_ c: MyChallenge) -> Int { c.finished ? 2 : (c.doneToday ? 1 : 0) }

    var pendingToday: Int { myChallenges.filter { !$0.doneToday && !$0.finished }.count }

    /// Retos públicos reales + plantillas que nadie ha empezado todavía.
    var popular: [PublicChallenge] {
        publicChallenges + challengeTemplates
            .filter { template in !publicChallenges.contains { $0.id == template.0 } }
            .map { PublicChallenge(id: $0.0, info: $0.1, participantCount: 0, creatorName: "Locked In", template: true) }
    }

    /// Sin retos propios, la pestaña Retos también muestra los populares.
    func showPopular(_ mode: RetosMode) -> Bool { mode != .active || (loadedMine && myChallenges.isEmpty) }

    func join(_ c: PublicChallenge) {
        guard let actor = Session.shared.actor, joiningId == nil else { return }
        joiningId = c.id
        Task {
            do { try await Challenges.join(actor: actor, id: c.id) } catch { Alerts.show("No se pudo unir", "Revisa tu conexión e inténtalo de nuevo.") }
            joiningId = nil
        }
    }

    func create(onCreatedPublic: @escaping (String) -> Void) {
        guard !name.trimmingCharacters(in: .whitespaces).isEmpty, let axis else {
            Alerts.show("Completa tu reto", "Añade un nombre y selecciona un eje.")
            return
        }
        guard let actor = Session.shared.actor else {
            Alerts.show("Sesión requerida", "Inicia sesión para crear un reto.")
            return
        }
        creating = true
        let visibility = privacy
        let info = ChallengeInfo(name: name.trimmingCharacters(in: .whitespaces), hashtag: makeHashtag(name), axis: axis,
                                 description: description.trimmingCharacters(in: .whitespacesAndNewlines), durationDays: duration)
        Task {
            do {
                let id = try await Challenges.create(actor: actor, info: info, visibility: visibility)
                name = ""; description = ""; self.axis = nil; duration = 30; privacy = .publico
                formOpen = false
                if visibility == .publico { onCreatedPublic(id) }
            } catch {
                Alerts.show("No se pudo crear", "Revisa tu conexión e inténtalo de nuevo.")
            }
            creating = false
        }
    }
}

/// Detalle de un reto público con ranking.
@MainActor
final class ChallengeDetailHandler: CheckInHandler {
    let id: String
    @Published private(set) var challenge: PublicChallenge?
    @Published private(set) var missing = false
    @Published private(set) var mine: MyChallenge?
    @Published private(set) var participants: [Participant] = []
    @Published private(set) var joining = false

    init(id: String) {
        self.id = id
        super.init()
        listeners.watch(Challenges.doc(id)) { [weak self] snap, error in
            guard let self else { return }
            if let snap, snap.exists { self.challenge = mapPublicChallenge(snap.documentID, snap.fields); self.missing = false } else { self.missing = true }
            if error != nil { self.missing = true }
        }
        if let uid = Session.shared.uid {
            listeners.watch(Challenges.myRef(uid, id)) { [weak self] snap, _ in
                self?.mine = (snap?.exists == true) ? snap.map { mapMyChallenge($0.documentID, $0.fields) } : nil
            }
        }
        listeners.watch(Challenges.ranking(id)) { [weak self] snap, _ in
            self?.participants = snap?.documents.map { mapParticipant($0.documentID, $0.data(with: .estimate)) } ?? []
        }
    }

    var doneToday: Int { participants.filter { $0.lastCheckIn == dayKey() }.count }

    func join() {
        guard let actor = Session.shared.actor, !joining else { return }
        joining = true
        Task {
            do { try await Challenges.join(actor: actor, id: id) } catch { Alerts.show("No se pudo unir", "Revisa tu conexión e inténtalo de nuevo.") }
            joining = false
        }
    }

    func leave(onLeft: @escaping () -> Void) {
        guard let uid = Session.shared.uid, let current = mine else { return }
        Alerts.confirm("Salir del reto", "Perderás tu avance y tu lugar en el ranking.", "Salir") { [weak self] in
            guard let self else { return }
            Task {
                do {
                    try await Challenges.leave(uid: uid, id: self.id, shared: current.shared)
                    onLeft()
                } catch {
                    Alerts.show("No se pudo salir", "Inténtalo de nuevo.")
                }
            }
        }
    }
}
