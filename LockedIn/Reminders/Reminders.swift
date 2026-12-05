import Foundation
import Combine
import UserNotifications
import FirebaseFirestore

/// Aviso diario en el teléfono (antes expo-notifications con trigger DAILY).
enum Reminders {
    private static let id = "lockedin-recordatorio-diario"

    struct Content: Equatable { let title: String; let body: String }

    /// Texto según la racha y los retos pendientes al momento de programarlo.
    static func content(racha: Int, pending: [String]) -> Content {
        let challenge = pending.first
        if racha >= 2 {
            return Content(
                title: "No rompas tu racha de \(racha) días 🔥",
                body: challenge.map { "Te falta tu check-in de \($0). Dos minutos y listo." } ?? "Registra un avance hoy y sigue sumando."
            )
        }
        return Content(
            title: "Tu yo de mañana te lo va a agradecer",
            body: challenge.map { "¿Ya hiciste tu check-in de \($0)?" } ?? "Un avance pequeño hoy. Abre Locked In y regístralo."
        )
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
    static func sync(settings: ReminderSettings?, content: Content) async {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [id])
        guard let settings, settings.activo else { return }
        let status = await center.notificationSettings().authorizationStatus
        guard status == .authorized || status == .provisional else { return }

        let body = UNMutableNotificationContent()
        body.title = content.title
        body.body = content.body
        body.sound = .default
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
        let content = Reminders.content(racha: effectiveStreak(profile), pending: pending)
        let key = "\(String(describing: settings))|\(content.title)|\(content.body)"
        guard key != lastKey else { return }
        lastKey = key
        Task { await Reminders.sync(settings: settings, content: content) }
    }
}
