import Foundation
import UserNotifications

/// Hora en que despierta la persona: ahí le llega la frase del día.
struct MorningSettings: Codable, Equatable {
    var activo: Bool
    var hora: Int
    var minuto: Int

    static let `default` = MorningSettings(activo: true, hora: 7, minuto: 0)

    var label: String {
        let h = hora % 12 == 0 ? 12 : hora % 12
        return "\(h):\(String(format: "%02d", minuto)) \(hora < 12 ? "a. m." : "p. m.")"
    }
}

/// Notificación de la mañana: "Tu frase de hoy · {Eje}" con la frase de ese día.
/// iOS no permite cambiar el texto de una notificación repetitiva, así que se programan
/// los próximos 14 días uno por uno y se reprograman cada vez que se abre la app.
enum MorningQuote {
    private static let key = "frase_manana"
    private static let prefix = "lockedin-frase-"
    private static let days = 14

    static func load() -> MorningSettings {
        guard let data = UserDefaults.standard.data(forKey: key),
              let value = try? JSONDecoder().decode(MorningSettings.self, from: data) else { return .default }
        return value
    }

    static func save(_ settings: MorningSettings) {
        if let data = try? JSONEncoder().encode(settings) { UserDefaults.standard.set(data, forKey: key) }
        Task { await sync() }
    }

    /// Nunca pide permiso: si no lo hay, no programa nada.
    static func sync() async {
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(prefix) }
        center.removePendingNotificationRequests(withIdentifiers: pending)

        let settings = load()
        guard settings.activo else { return }
        let status = await center.notificationSettings().authorizationStatus
        guard status == .authorized || status == .provisional else { return }

        let cal = Calendar.current
        let now = Date()
        let today = cal.startOfDay(for: now)
        for offset in 0..<days {
            guard let day = cal.date(byAdding: .day, value: offset, to: today),
                  let fire = cal.date(bySettingHour: settings.hora, minute: settings.minuto, second: 0, of: day),
                  fire > now else { continue }
            let quote = DailyQuotes.forDate(day)
            let content = UNMutableNotificationContent()
            content.title = "Tu frase de hoy · \(quote.category.label)"
            content.body = quote.author.isEmpty ? quote.text : "\(quote.text) — \(quote.author)"
            content.sound = .default
            let when = cal.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
            let id = prefix + DateFormatter.dayKey.string(from: day)
            try? await center.add(UNNotificationRequest(identifier: id, content: content, trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: false)))
        }
    }
}

private extension DateFormatter {
    static let dayKey: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()
}
