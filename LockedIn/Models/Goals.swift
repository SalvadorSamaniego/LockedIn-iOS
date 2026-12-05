import Foundation
import FirebaseFirestore

enum GoalVisibility: String, CaseIterable, Identifiable {
    case publica = "Pública"
    case privada = "Privada"
    var id: String { rawValue }
}

struct GoalStep: Identifiable, Equatable {
    let id: String
    let label: String
    var done: Bool
}

struct Goal: Identifiable, Equatable {
    let id: String
    let name: String
    let axis: Axis
    /// DD/MM/AAAA, como lo guarda la versión Expo.
    let deadline: String
    let visibility: GoalVisibility
    var steps: [GoalStep]

    var doneSteps: Int { steps.filter(\.done).count }
    var progress: Int { Int((Double(doneSteps) / Double(max(steps.count, 1)) * 100).rounded()) }
    var completed: Bool { steps.allSatisfy(\.done) }
}

private let inputFormatter: DateFormatter = {
    let f = DateFormatter()
    f.locale = Locale(identifier: "en_US_POSIX")
    f.dateFormat = "dd/MM/yyyy"
    f.isLenient = false
    return f
}()

func dateInputValue(_ date: Date) -> String { inputFormatter.string(from: date) }

func dateAfter(days: Int) -> Date { Calendar.current.date(byAdding: .day, value: days, to: Date())! }

func deadlineLabel(_ value: String) -> String {
    guard let date = inputFormatter.date(from: value) else { return value }
    let f = DateFormatter()
    f.locale = esMX
    f.dateFormat = "d MMM yyyy"
    return f.string(from: date)
}

/// Fecha DD/MM/AAAA válida y de hoy en adelante; si no, nil.
func parseFutureDate(_ value: String) -> Date? {
    let trimmed = value.trimmingCharacters(in: .whitespaces)
    guard let date = inputFormatter.date(from: trimmed), dateInputValue(date) == trimmed else { return nil }
    return date < Calendar.current.startOfDay(for: Date()) ? nil : date
}

func mapGoal(_ id: String, _ d: Fields) -> Goal {
    let steps = (d["steps"] as? [Fields] ?? []).map { GoalStep(id: $0.str("id"), label: $0.str("label"), done: $0.bool("done")) }
    return Goal(
        id: id, name: d.str("name"), axis: Axis.of(d.str("axis")), deadline: d.str("deadline"),
        visibility: d.str("visibility") == "Privada" ? .privada : .publica, steps: steps
    )
}

enum Goals {
    static func mine(_ uid: String) -> Query { Db.userCol(uid, "goals") }

    static func create(uid: String, name: String, axis: Axis, deadline: Date, visibility: GoalVisibility, steps: [String]) async throws {
        let now = Int(Date().timeIntervalSince1970 * 1000)
        _ = try await Db.userCol(uid, "goals").addDocument(data: [
            "name": name.trimmingCharacters(in: .whitespacesAndNewlines),
            "axis": axis.label,
            "deadline": dateInputValue(deadline),
            "visibility": visibility.rawValue,
            "steps": steps.enumerated().map { ["id": "step-\(now)-\($0.offset)", "label": $0.element, "done": false] },
            "createdAt": FieldValue.serverTimestamp(),
        ])
    }

    static func saveSteps(uid: String, goalId: String, steps: [GoalStep]) async throws {
        try await Db.userCol(uid, "goals").document(goalId).updateData([
            "steps": steps.map { ["id": $0.id, "label": $0.label, "done": $0.done] },
        ])
    }
}
