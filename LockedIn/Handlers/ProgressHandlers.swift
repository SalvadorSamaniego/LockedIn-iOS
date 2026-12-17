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

/// Mis 6 ejes: la checklist de hábitos diarios de cada eje. El % del eje es lo palomeado hoy.
@MainActor
final class AxesHandler: ObservableObject {
    @Published var selected: Axis?
    @Published var newHabit = ""
    @Published var editing = false
    /// Hábito que se está guardando (para mostrar el indicador en su fila).
    @Published private(set) var busy: String?

    func open(_ axis: Axis) {
        newHabit = ""
        editing = false
        selected = axis
    }

    func toggle(_ habit: Habit, done: Bool) {
        guard let axis = selected, let uid = Session.shared.uid, busy == nil else { return }
        busy = habit.id
        Task {
            do { try await Users.toggleHabit(uid: uid, axis: axis, habit: habit, done: done) } catch {
                Alerts.show("No se pudo guardar", error.localizedDescription)
            }
            busy = nil
        }
    }

    func add(_ text: String? = nil) {
        guard let axis = selected, let uid = Session.shared.uid else { return }
        let current = Session.shared.profile?.habits(axis) ?? []
        busy = "nuevo"
        Task {
            do {
                try await Users.addHabit(uid: uid, axis: axis, text: text ?? newHabit, current: current)
                newHabit = ""
            } catch {
                Alerts.show("No se pudo agregar", error.localizedDescription)
            }
            busy = nil
        }
    }

    func remove(_ habit: Habit) {
        guard let axis = selected, let uid = Session.shared.uid else { return }
        let current = Session.shared.profile?.habits(axis) ?? []
        Alerts.confirm("Quitar hábito", "¿Quitar \"\(habit.texto)\" de \(axis.label)?", "Quitar") {
            Task {
                do { try await Users.removeHabit(uid: uid, axis: axis, id: habit.id, current: current) } catch {
                    Alerts.show("No se pudo quitar", error.localizedDescription)
                }
            }
        }
    }
}

/// Ideas para arrancar cuando un eje todavía no tiene hábitos.
let habitIdeas: [Axis: [String]] = [
    .fisico: ["Caminar 30 minutos", "Tomar 2 litros de agua", "Dormir 7 horas"],
    .mental: ["Leer 20 minutos", "25 minutos sin celular", "Meditar 5 minutos"],
    .social: ["Llamar a alguien que quiero", "Comer sin celular con mi gente", "Escribirle a un amigo"],
    .profesional: ["1 hora de trabajo profundo", "Aprender algo nuevo", "Cerrar mi pendiente más importante"],
    .financiero: ["Registrar mis gastos", "Ahorrar algo hoy", "Cero compras impulsivas"],
    .espiritual: ["Agradecer 3 cosas", "10 minutos de silencio", "Escribir en mi diario"],
]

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
