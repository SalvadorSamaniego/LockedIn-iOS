import Foundation
import UserNotifications

/// Sesión de enfoque en curso. Corriendo: `endAt`; en pausa: `remaining`.
struct FocusSession: Codable, Equatable {
    let id: String
    let axisLabel: String
    let minutes: Int
    var endAt: Date
    var remainingSeconds: Double
    var paused: Bool

    var axis: Axis { Axis.of(axisLabel) }
    var total: Double { Double(minutes * 60) }
    func remaining(_ now: Date = Date()) -> Double { paused ? remainingSeconds : max(0, endAt.timeIntervalSince(now)) }
}

/// Sesión terminada, para celebrar en pantalla.
struct FocusResult: Equatable {
    let axis: Axis
    let minutes: Int
}

/// Cronómetro de enfoque. Se guarda en UserDefaults para sobrevivir si se cierra la app;
/// al terminar avisa con una notificación y da los puntos (una sola vez por sesión).
@MainActor
final class FocusTimer: ObservableObject {
    static let shared = FocusTimer()
    static let durations = [15, 25, 50]
    private static let key = "enfoque.sesion"
    private static let notificationId = "lockedin-enfoque-fin"

    @Published private(set) var session: FocusSession?
    @Published var result: FocusResult?

    private init() {
        if let data = UserDefaults.standard.data(forKey: Self.key) {
            session = try? JSONDecoder().decode(FocusSession.self, from: data)
        }
    }

    private func save(_ next: FocusSession?) {
        session = next
        if let next, let data = try? JSONEncoder().encode(next) {
            UserDefaults.standard.set(data, forKey: Self.key)
        } else {
            UserDefaults.standard.removeObject(forKey: Self.key)
        }
    }

    func start(minutes: Int, axis: Axis) {
        result = nil
        let next = FocusSession(id: UUID().uuidString, axisLabel: axis.label, minutes: minutes,
                                endAt: Date().addingTimeInterval(Double(minutes * 60)), remainingSeconds: 0, paused: false)
        save(next)
        Task {
            _ = await Reminders.requestPermission()
            await schedule(next)
        }
    }

    func pause() {
        guard var s = session, !s.paused else { return }
        s.remainingSeconds = s.remaining()
        s.paused = true
        save(s)
        unschedule()
    }

    func resume() {
        guard var s = session, s.paused else { return }
        s.endAt = Date().addingTimeInterval(s.remainingSeconds)
        s.remainingSeconds = 0
        s.paused = false
        save(s)
        Task { await schedule(s) }
    }

    /// Abandonar: no da puntos.
    func cancel() {
        save(nil)
        unschedule()
    }

    /// Si ya se cumplió el tiempo, cierra la sesión y da la recompensa. Devuelve true si terminó.
    @discardableResult
    func checkDue() -> Bool {
        guard let s = session, !s.paused, s.remaining() <= 0 else { return false }
        save(nil)
        result = FocusResult(axis: s.axis, minutes: s.minutes)
        if let uid = Db.auth?.currentUser?.uid {
            Task { try? await Users.completeFocusSession(uid: uid, axis: s.axis, minutes: s.minutes, sessionId: s.id) }
        }
        return true
    }

    /// Aviso exacto al terminar (iOS lo entrega aunque la app esté cerrada).
    private func schedule(_ s: FocusSession) async {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [Self.notificationId])
        let seconds = s.endAt.timeIntervalSinceNow
        guard seconds > 1 else { return }
        let content = UNMutableNotificationContent()
        content.title = "¡Sesión completa! +10 puntos"
        content.body = "\(s.minutes) minutos de enfoque en \(s.axis.label). Abre Locked In para sumarlo a tu racha."
        content.sound = .default
        try? await center.add(UNNotificationRequest(identifier: Self.notificationId, content: content,
                                                    trigger: UNTimeIntervalNotificationTrigger(timeInterval: seconds, repeats: false)))
    }

    private func unschedule() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [Self.notificationId])
    }
}

/// mm:ss
func formatClock(_ seconds: Double) -> String {
    let total = Int(seconds.rounded(.up))
    return String(format: "%d:%02d", total / 60, total % 60)
}
