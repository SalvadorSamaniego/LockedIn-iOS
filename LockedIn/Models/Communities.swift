import Foundation
import FirebaseFirestore

struct Community: Identifiable, Hashable {
    let id: String
    let name: String
    let hashtag: String
    let axis: Axis
    let description: String
}

/// Catálogo fijo de comunidades. La membresía vive en `users/{uid}.comunidades`.
let communities = [
    Community(id: "run", name: "Kilómetros que cuentan", hashtag: "#5Ken30", axis: .fisico, description: "Un paso, un kilómetro, una versión más fuerte."),
    Community(id: "morning", name: "Mañanas en movimiento", hashtag: "#ModoAM", axis: .fisico, description: "Empieza el día con intención y energía."),
    Community(id: "reading", name: "Lectores en movimiento", hashtag: "#Lectura30", axis: .mental, description: "Ideas compartidas, hábitos que se quedan."),
    Community(id: "focus", name: "Una hora de enfoque", hashtag: "#Enfoque60", axis: .mental, description: "60 minutos al día para avanzar sin distracciones."),
    Community(id: "community", name: "Vínculos intencionales", hashtag: "#ConectarMejor", axis: .social, description: "Presencia y conversaciones que fortalecen."),
    Community(id: "makers", name: "Profesionales que construyen", hashtag: "#ModoConstruir", axis: .profesional, description: "Comparte progreso real con gente que también hace."),
    Community(id: "savings", name: "Ahorro constante", hashtag: "#Ahorro90", axis: .financiero, description: "Pequeños hábitos para una vida con más opciones."),
    Community(id: "meditation", name: "Pausa consciente", hashtag: "#MeditaciónDiaria", axis: .espiritual, description: "Un espacio para volver al centro cada día."),
]

func communityById(_ id: String?) -> Community? { communities.first { $0.id == id } }

func membersLabel(_ count: Int?) -> String {
    guard let count else { return "…" }
    return "\(formatCount(count)) \(count == 1 ? "miembro" : "miembros")"
}

enum Communities {
    /// Miembros reales: perfiles públicos que incluyen la comunidad.
    static func memberCounts() async throws -> [String: Int] {
        var out: [String: Int] = [:]
        for c in communities {
            let snap = try await Db.profiles().whereField("comunidades", arrayContains: c.id).count.getAggregation(source: .server)
            out[c.id] = snap.count.intValue
        }
        return out
    }
}
