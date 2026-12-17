import Foundation

/// Una actividad en un eje: avance registrado, check-in de reto, sesión de enfoque o logro publicado.
struct AxisActivity {
    let axis: Axis
    let date: Date
}

/// Puntos ganados en una fecha (de `pointEvents`).
struct PointsEvent {
    let points: Int
    let date: Date
}

/// Área olvidada: un eje sin nada en 3 semanas o más.
struct ForgottenAxis: Equatable {
    let axis: Axis
    let weeks: Int
    let never: Bool

    var message: String {
        never ? "Aún no registras nada de \(axis.label). ¿Probamos un reto de 7 días?"
            : "Llevas \(weeks) semanas sin nada de \(axis.label). ¿Probamos un reto de 7 días?"
    }
}

/// Resumen de una semana (lunes a domingo) comparado con la anterior.
struct WeeklySummary {
    let start: Date
    let perAxis: [Axis: Int]
    let previousPerAxis: [Axis: Int]
    let activeDays: Int
    let points: Int

    var total: Int { perAxis.values.reduce(0, +) }
    var previousTotal: Int { previousPerAxis.values.reduce(0, +) }

    /// Eje con más actividad; en empate, el que más creció contra la semana pasada.
    var star: Axis? {
        Axis.allCases.filter { (perAxis[$0] ?? 0) > 0 }.max { a, b in
            let ca = perAxis[a] ?? 0, cb = perAxis[b] ?? 0
            if ca != cb { return ca < cb }
            return ca - (previousPerAxis[a] ?? 0) < cb - (previousPerAxis[b] ?? 0)
        }
    }

    /// Cambio contra la semana anterior en %, o nil si la anterior estuvo vacía.
    var change: Int? { previousTotal == 0 ? nil : Int(Double(total - previousTotal) * 100 / Double(previousTotal)) }

    var range: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "es_MX")
        f.dateFormat = "d MMM"
        let end = Calendar.current.date(byAdding: .day, value: 6, to: start)!
        return "\(f.string(from: start)) – \(f.string(from: end))"
    }

    var comparison: String {
        if total == 0 { return "Semana en blanco. Esta semana es otra oportunidad." }
        if previousTotal == 0 { return "Tu primera semana con actividad. Buen arranque." }
        if total > previousTotal { return "+\(change ?? 0)% contra la semana pasada (\(previousTotal) → \(total))." }
        if total < previousTotal { return "\(change ?? 0)% contra la semana pasada (\(previousTotal) → \(total))." }
        return "Igual que la semana pasada: \(total) actividades."
    }
}

enum Insights {
    static let forgottenDays = 21

    static func mondayOf(_ date: Date) -> Date {
        let cal = Calendar.current
        let day = cal.startOfDay(for: date)
        let back = (cal.component(.weekday, from: day) + 5) % 7 // 1 = domingo
        return cal.date(byAdding: .day, value: -back, to: day)!
    }

    private static func days(_ from: Date, _ to: Date) -> Int {
        let cal = Calendar.current
        return cal.dateComponents([.day], from: cal.startOfDay(for: from), to: cal.startOfDay(for: to)).day ?? 0
    }

    /// El eje con más tiempo sin actividad, si pasa de 3 semanas. Solo cuenta si la cuenta
    /// (o su primera actividad) tiene al menos 3 semanas, para no regañar a quien acaba de llegar.
    static func forgottenAxis(_ activity: [AxisActivity], createdAt: Date?, today: Date = Date()) -> ForgottenAxis? {
        guard let since = createdAt ?? activity.map(\.date).min(), days(since, today) >= forgottenDays else { return nil }
        var last: [Axis: Date] = [:]
        for item in activity where last[item.axis].map({ item.date > $0 }) ?? true { last[item.axis] = item.date }
        let candidates = Axis.allCases.map { axis -> (Axis, Int, Bool) in
            (axis, days(last[axis] ?? since, today), last[axis] == nil)
        }.filter { $0.1 >= forgottenDays }
        guard let worst = candidates.max(by: { $0.1 < $1.1 }) else { return nil }
        return ForgottenAxis(axis: worst.0, weeks: worst.1 / 7, never: worst.2)
    }

    /// Resumen de la semana que empieza en `start` (por defecto, la semana pasada).
    static func weekly(_ activity: [AxisActivity], points: [PointsEvent], start: Date? = nil) -> WeeklySummary {
        let cal = Calendar.current
        let begin = start ?? cal.date(byAdding: .day, value: -7, to: mondayOf(Date()))!
        let end = cal.date(byAdding: .day, value: 7, to: begin)!
        let prevStart = cal.date(byAdding: .day, value: -7, to: begin)!
        let week = activity.filter { $0.date >= begin && $0.date < end }
        let prev = activity.filter { $0.date >= prevStart && $0.date < begin }
        var perAxis: [Axis: Int] = [:]
        var previous: [Axis: Int] = [:]
        for axis in Axis.allCases {
            perAxis[axis] = week.filter { $0.axis == axis }.count
            previous[axis] = prev.filter { $0.axis == axis }.count
        }
        return WeeklySummary(
            start: begin,
            perAxis: perAxis,
            previousPerAxis: previous,
            activeDays: Set(week.map { dayKey($0.date) }).count,
            points: points.filter { $0.date >= begin && $0.date < end }.reduce(0) { $0 + $1.points }
        )
    }
}

// MARK: - Insignias

/// Datos con los que se calculan las insignias.
struct BadgeStats {
    let rachaMax: Int
    let posts: Int
    let goalsDone: Int
    let challengesDone: Int
    let focusSessions: Int
    let assessed: Bool
}

enum Badge: String, CaseIterable, Identifiable {
    case primerLogro, primerReto, racha7, racha21, racha30, racha100, primeraMeta, retos10, enfoque, enfoque10, autoconocimiento
    var id: String { rawValue }

    var title: String {
        switch self {
        case .primerLogro: return "Primer logro"
        case .primerReto: return "Primer reto"
        case .racha7: return "7 días"
        case .racha21: return "21 días"
        case .racha30: return "30 días"
        case .racha100: return "100 días"
        case .primeraMeta: return "Primera meta"
        case .retos10: return "10 retos"
        case .enfoque: return "Enfocado"
        case .enfoque10: return "10 sesiones"
        case .autoconocimiento: return "Me conozco"
        }
    }

    var detail: String {
        switch self {
        case .primerLogro: return "Publica tu primer logro."
        case .primerReto: return "Termina tu primer reto."
        case .racha7: return "Llega a 7 días de racha."
        case .racha21: return "Llega a 21 días de racha: ya es hábito."
        case .racha30: return "Llega a 30 días de racha."
        case .racha100: return "Llega a 100 días de racha."
        case .primeraMeta: return "Cumple todos los pasos de una meta."
        case .retos10: return "Termina 10 retos."
        case .enfoque: return "Termina tu primera sesión de enfoque."
        case .enfoque10: return "Termina 10 sesiones de enfoque."
        case .autoconocimiento: return "Haz tu autoevaluación de los 6 ejes."
        }
    }

    var symbol: String {
        switch self {
        case .primerLogro: return "medal"
        case .primerReto: return "bolt"
        case .racha7: return "flame"
        case .racha21: return "figure.martial.arts"
        case .racha30: return "rosette"
        case .racha100: return "trophy"
        case .primeraMeta: return "scope"
        case .retos10: return "bolt.fill"
        case .enfoque: return "timer"
        case .enfoque10: return "figure.mind.and.body"
        case .autoconocimiento: return "brain.head.profile"
        }
    }

    /// Avance hacia la insignia (0 a 1).
    func progress(_ s: BadgeStats) -> Double {
        func ratio(_ value: Int, _ goal: Int) -> Double { min(Double(value) / Double(goal), 1) }
        switch self {
        case .primerLogro: return ratio(s.posts, 1)
        case .primerReto: return ratio(s.challengesDone, 1)
        case .racha7: return ratio(s.rachaMax, 7)
        case .racha21: return ratio(s.rachaMax, 21)
        case .racha30: return ratio(s.rachaMax, 30)
        case .racha100: return ratio(s.rachaMax, 100)
        case .primeraMeta: return ratio(s.goalsDone, 1)
        case .retos10: return ratio(s.challengesDone, 10)
        case .enfoque: return ratio(s.focusSessions, 1)
        case .enfoque10: return ratio(s.focusSessions, 10)
        case .autoconocimiento: return s.assessed ? 1 : 0
        }
    }

    func earned(_ s: BadgeStats) -> Bool { progress(s) >= 1 }
}
