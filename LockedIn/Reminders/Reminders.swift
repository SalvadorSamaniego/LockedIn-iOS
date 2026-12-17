import Foundation
import Combine
import UserNotifications
import FirebaseFirestore

/// Aviso diario en el teléfono (antes expo-notifications con trigger DAILY).
enum Reminders {
    private static let id = "lockedin-recordatorio-diario"

    static let category = "RETO_DIA"
    static let doneAction = "RETO_HECHO"

    struct Content: Equatable { let title: String; let body: String }

    /// Reto del día al programar el aviso: el botón "Hecho" lo cumple sin abrir la app.
    struct Daily: Equatable { let axis: Axis; let title: String }

    /// Texto según la racha, el reto del día y los retos pendientes al momento de programarlo.
    static func content(racha: Int, pending: [String], dailyTitle: String) -> Content {
        let extra = pending.first.map { " Y no olvides tu check-in de \($0)." } ?? ""
        return Content(
            title: racha >= 2 ? "No rompas tu racha de \(racha) días 🔥" : "Tu yo de mañana te lo va a agradecer",
            body: "Reto del día: \(dailyTitle). Si ya lo hiciste, márcalo aquí mismo.\(extra)"
        )
    }

    /// Botón "Hecho ✓" en el aviso (se registra al arrancar la app).
    static func registerActions() {
        let done = UNNotificationAction(identifier: doneAction, title: "Hecho ✓", options: [])
        let category = UNNotificationCategory(identifier: Self.category, actions: [done], intentIdentifiers: [], options: [])
        UNUserNotificationCenter.current().setNotificationCategories([category])
    }

    /// Cumple el reto del día desde el botón y avisa con una confirmación.
    static func completeFromNotification(userInfo: [AnyHashable: Any]) async {
        let axis = Axis.of(userInfo["eje"] as? String)
        let title: String
        let body: String
        if let uid = Db.auth.currentUser?.uid {
            do {
                let data = try await Db.user(uid).getDocument().fields
                if data.str("retoDelDia") != dayKey() {
                    let reto = userInfo["reto"] as? String ?? axis.label
                    try await Users.recordAxisProgress(uid: uid, axis: axis, description: "Reto del día: \(reto)", dailyChallenge: true)
                }
                let racha = try await Db.user(uid).getDocument().fields.int("racha")
                title = "Reto del día cumplido ✓"
                body = "+5 puntos en \(axis.label). Racha de \(racha) \(racha == 1 ? "día" : "días") 🔥"
            } catch {
                title = "No se pudo registrar"
                body = "Abre Locked In y márcalo desde Inicio."
            }
        } else {
            title = "Inicia sesión en Locked In"
            body = "Abre la app para registrar tu reto del día."
        }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "lockedin-reto-hecho", content: content, trigger: nil))
    }

    /// Pide permiso (solo al activarlo en Ajustes). Devuelve si se concedió.
    static func requestPermission() async -> Bool {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral: return true
        case .denied: return false
        default: return (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        }
    }

    /// Programa (o cancela) el aviso diario. Nunca pide permiso: si no lo hay, no programa nada.
    static func sync(settings: ReminderSettings?, content: Content, daily: Daily) async {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [id])
        guard let settings, settings.activo else { return }
        let status = await center.notificationSettings().authorizationStatus
        guard status == .authorized || status == .provisional else { return }

        let body = UNMutableNotificationContent()
        body.title = content.title
        body.body = content.body
        body.sound = .default
        body.categoryIdentifier = category
        body.userInfo = ["eje": daily.axis.label, "reto": daily.title]
        var when = DateComponents()
        when.hour = settings.hora
        when.minute = settings.minuto
        let request = UNNotificationRequest(identifier: id, content: body, trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: true))
        try? await center.add(request)
    }
}

/// Mantiene el aviso con la racha y los retos pendientes de hoy (antes el componente ReminderSync).
@MainActor
final class ReminderSync: ObservableObject {
    private let listeners = Listeners()
    private var pending: [String] = []
    private var bag = Set<AnyCancellable>()
    private var lastKey = ""

    func start(uid: String) {
        listeners.removeAll()
        listeners.watch(Challenges.mine(uid)) { [weak self] snap, _ in
            guard let self else { return }
            self.pending = (snap?.documents ?? [])
                .map { mapMyChallenge($0.documentID, $0.data()) }
                .filter { !$0.doneToday && !$0.finished }
                .map { $0.hashtag.isEmpty ? $0.name : $0.hashtag }
            self.refresh()
        }
        bag = []
        Session.shared.$profile.sink { [weak self] _ in
            DispatchQueue.main.async { self?.refresh() }
        }.store(in: &bag)
    }

    func stop() {
        listeners.removeAll()
        bag = []
    }

    private func refresh() {
        let profile = Session.shared.profile
        let settings = profile?.recordatorio
        let axis = dailyAxisFor(profile)
        let daily = Reminders.Daily(axis: axis, title: dailyChallenges[axis]?.title ?? axis.label)
        let content = Reminders.content(racha: effectiveStreak(profile), pending: pending, dailyTitle: daily.title)
        let key = "\(String(describing: settings))|\(content.title)|\(content.body)|\(axis.label)"
        guard key != lastKey else { return }
        lastKey = key
        Task { await Reminders.sync(settings: settings, content: content, daily: daily) }
    }
}
