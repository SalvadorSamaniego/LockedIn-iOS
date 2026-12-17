import Foundation
import FirebaseFirestore

/// Banderas locales por cuenta: avisos descartados, resumen visto, insignias ya celebradas.
enum LocalFlags {
    private static func key(_ uid: String, _ name: String) -> String { "banderas.\(uid).\(name)" }
    static func get(_ uid: String, _ name: String) -> String { UserDefaults.standard.string(forKey: key(uid, name)) ?? "" }
    static func set(_ uid: String, _ name: String, _ value: String) { UserDefaults.standard.set(value, forKey: key(uid, name)) }
}

/// Actividad del usuario por eje (avances, check-ins, sesiones de enfoque y logros publicados)
/// para el aviso de área olvidada y el resumen semanal.
@MainActor
final class InsightsHandler: ObservableObject {
    @Published private var entries: [AxisActivity] = []
    @Published private var posts: [AxisActivity] = []
    @Published private var points: [PointsEvent] = []
    @Published private(set) var loaded = false
    @Published private(set) var creatingChallenge = false
    /// Cambia al descartar un aviso o ver el resumen, para recalcular la vista.
    @Published private var flagsVersion = 0
    private let listeners = Listeners()
    private var uid: String?

    var activity: [AxisActivity] { entries + posts }

    func start(uid: String?) {
        guard let uid, uid != self.uid else { return }
        self.uid = uid
        listeners.removeAll()
        listeners.watch(Db.userCol(uid, "axisEntries")) { [weak self] snap, _ in
            self?.entries = (snap?.documents ?? []).compactMap { doc in
                let d = doc.fields
                guard let axis = Axis.orNil(d.str("eje")) else { return nil }
                return AxisActivity(axis: axis, date: d.date("createdAt") ?? Date())
            }
            self?.loaded = true
        }
        listeners.watch(Posts.byAuthor(uid)) { [weak self] snap, _ in
            self?.posts = (snap?.documents ?? []).compactMap { doc in
                let d = doc.fields
                guard let axis = Axis.orNil(d.str("eje")) else { return nil }
                return AxisActivity(axis: axis, date: d.date("createdAt") ?? Date())
            }
        }
        listeners.watch(Db.userCol(uid, "pointEvents")) { [weak self] snap, _ in
            self?.points = (snap?.documents ?? []).map { doc in
                let d = doc.fields
                return PointsEvent(points: d.int("puntos"), date: d.date("createdAt") ?? Date())
            }
        }
    }

    // MARK: Área olvidada

    /// El aviso se oculta 7 días al tocar "Ahora no".
    func forgotten(_ profile: UserProfile?) -> ForgottenAxis? {
        _ = flagsVersion
        guard let uid, loaded else { return nil }
        let hiddenUntil = LocalFlags.get(uid, "olvidada")
        if !hiddenUntil.isEmpty && hiddenUntil >= dayKey() { return nil }
        return Insights.forgottenAxis(activity, createdAt: profile?.createdAt)
    }

    func dismissForgotten() {
        guard let uid else { return }
        LocalFlags.set(uid, "olvidada", dayKey(Calendar.current.date(byAdding: .day, value: 7, to: Date())!))
        flagsVersion += 1
    }

    /// Crea un reto privado de 7 días en el eje olvidado.
    func startForgottenChallenge(_ forgotten: ForgottenAxis, onCreated: @escaping () -> Void) {
        guard let actor = Session.shared.actor else { return }
        let name = "7 días de \(forgotten.axis.label)"
        let detail = dailyChallenges[forgotten.axis]?.detail ?? ""
        creatingChallenge = true
        Task {
            do {
                _ = try await Challenges.create(
                    actor: actor,
                    info: ChallengeInfo(name: name, hashtag: makeHashtag(name), axis: forgotten.axis, description: detail, durationDays: 7),
                    visibility: .privado
                )
                dismissForgotten()
                onCreated()
            } catch {
                Alerts.show("No se pudo crear el reto", error.localizedDescription)
            }
            creatingChallenge = false
        }
    }

    // MARK: Resumen semanal

    var lastWeek: WeeklySummary { Insights.weekly(activity, points: points) }

    /// La tarjeta del resumen aparece en Inicio hasta que se abre (una vez por semana).
    var summaryPending: Bool {
        _ = flagsVersion
        guard let uid, loaded, LocalFlags.get(uid, "resumen") != weekKey() else { return false }
        let week = lastWeek
        return week.total > 0 || week.previousTotal > 0
    }

    func markSummarySeen() {
        guard let uid else { return }
        LocalFlags.set(uid, "resumen", weekKey())
        flagsVersion += 1
    }
}

/// Insignias nuevas que todavía no se celebraron. La primera vez solo registra las ya ganadas.
enum BadgeCelebrations {
    static func newlyEarned(uid: String, earned: Set<Badge>) -> [Badge] {
        let stored = LocalFlags.get(uid, "insignias")
        let seen = Set(stored.split(separator: "|").map(String.init).filter { !$0.isEmpty && $0 != "-" })
        let now = Set(earned.map(\.rawValue))
        if now != seen { LocalFlags.set(uid, "insignias", seen.union(now).sorted().joined(separator: "|").isEmpty ? "-" : seen.union(now).sorted().joined(separator: "|")) }
        if stored.isEmpty { return [] }
        return Badge.allCases.filter { earned.contains($0) && !seen.contains($0.rawValue) }
    }
}
