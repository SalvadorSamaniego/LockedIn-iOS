import Foundation
import FirebaseFirestore

enum GoalTab: String, CaseIterable { case activas = "Activas", completadas = "Completadas", privadas = "Privadas" }

/// Metas con pasos intermedios.
@MainActor
final class GoalsHandler: ObservableObject {
    @Published private(set) var goals: [Goal] = []
    @Published var tab: GoalTab = .activas
    @Published private(set) var confetti = false
    private let listeners = Listeners()

    // Formulario "Nueva meta"
    @Published var formOpen = false
    @Published var name = ""
    @Published var axis: Axis?
    @Published var deadline = dateInputValue(dateAfter(days: 30))
    @Published var stepsInput = ""
    @Published var visibility: GoalVisibility = .publica

    init() {
        if let uid = Session.shared.uid {
            listeners.watch(Goals.mine(uid)) { [weak self] snap, _ in
                self?.goals = snap?.documents.map { mapGoal($0.documentID, $0.data(with: .estimate)) } ?? []
            }
        }
    }

    var visibleGoals: [Goal] {
        goals.filter { g in
            switch tab {
            case .completadas: return g.completed
            case .privadas: return g.visibility == .privada
            case .activas: return !g.completed && g.visibility == .publica
            }
        }
    }

    func toggleStep(goalId: String, stepId: String) {
        guard let uid = Session.shared.uid, let index = goals.firstIndex(where: { $0.id == goalId }),
              let stepIndex = goals[index].steps.firstIndex(where: { $0.id == stepId }) else { return }
        let completing = !goals[index].steps[stepIndex].done
        goals[index].steps[stepIndex].done.toggle()
        let steps = goals[index].steps
        Task {
            do { try await Goals.saveSteps(uid: uid, goalId: goalId, steps: steps) } catch {
                Alerts.show("No se pudo guardar", "Revisa tu conexión e inténtalo de nuevo.")
            }
        }
        guard completing else { return }
        confetti = true
        Task {
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            confetti = false
        }
        Task {
            do { try await Users.awardPoints(uid: uid, rewardId: "goal-step-\(goalId)-\(stepId)", points: 5, reason: "completar-paso-meta") } catch {
                Alerts.show("Avance guardado", "El paso se marcó, pero no pudimos sincronizar tus puntos.")
            }
        }
    }

    func closeForm() {
        formOpen = false
        name = ""; axis = nil; deadline = dateInputValue(dateAfter(days: 30)); stepsInput = ""; visibility = .publica
    }

    func create() {
        let date = parseFutureDate(deadline)
        let steps = stepsInput.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        guard !name.trimmingCharacters(in: .whitespaces).isEmpty, let axis, let date, !steps.isEmpty else {
            Alerts.show("Completa tu meta", "Añade un nombre, eje, fecha futura válida y al menos un paso.")
            return
        }
        guard let uid = Session.shared.uid else {
            Alerts.show("Sesión requerida", "Inicia sesión para crear una meta.")
            return
        }
        let chosen = visibility
        Task {
            do {
                try await Goals.create(uid: uid, name: name, axis: axis, deadline: date, visibility: chosen, steps: steps)
                tab = chosen == .privada ? .privadas : .activas
                closeForm()
            } catch {
                Alerts.show("No se pudo crear", "Revisa tu conexión e inténtalo de nuevo.")
            }
        }
    }
}

/// Mis 6 ejes: registrar un avance en un eje.
@MainActor
final class AxesHandler: ObservableObject {
    @Published var selected: Axis?
    @Published var description = ""
    @Published private(set) var saving = false

    func open(_ axis: Axis) {
        description = ""
        selected = axis
    }

    func save() {
        guard let axis = selected, !description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            Alerts.show("Describe tu avance", "Escribe qué hiciste para registrar el progreso.")
            return
        }
        guard let uid = Session.shared.uid else { return }
        saving = true
        Task {
            do {
                let next = try await Users.recordAxisProgress(uid: uid, axis: axis, description: description)
                description = ""
                selected = nil
                Alerts.show("Avance registrado", "\(axis.label) ahora está en \(next)%.")
            } catch {
                Alerts.show("No se pudo guardar", error.localizedDescription)
            }
            saving = false
        }
    }
}

/// Publicar un logro (texto, eje, visibilidad, comunidad y foto opcional).
@MainActor
final class PublishHandler: ObservableObject {
    @Published var eje: Axis?
    @Published var texto = ""
    @Published var visibility: Visibility = .publico
    @Published var photo: Data?
    @Published var crearReto: Bool
    @Published var comunidad: String
    @Published private(set) var publishing = false

    init(request: PublishRequest) {
        eje = Axis.orNil(request.eje)
        crearReto = request.reto
        comunidad = communityById(request.comunidad)?.id ?? ""
    }

    var ready: Bool { !texto.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && eje != nil }

    func publish(onDone: @escaping () -> Void) {
        guard ready, let eje else {
            Alerts.show("Completa tu logro", "Escribe qué lograste y selecciona uno de los seis ejes.")
            return
        }
        guard let user = Session.shared.user else {
            Alerts.show("Sesión requerida", "Inicia sesión para publicar un logro.")
            return
        }
        publishing = true
        Task {
            do {
                let image = try photo.map { try PhotoStorage.compress($0) }
                try await Posts.publish(user: user, post: NewPost(
                    text: texto, eje: eje, visibility: visibility, retoIncluido: crearReto, image: image,
                    comunidad: visibility == .publico ? comunidad : ""
                ))
                Alerts.show("Logro publicado", "Tu avance ya está en el feed.")
                onDone()
            } catch {
                Alerts.show("No se pudo publicar", (error as? AppError)?.message ?? "Revisa tu conexión e inténtalo de nuevo.")
            }
            publishing = false
        }
    }
}
