import Foundation

let esMX = Locale(identifier: "es_MX")

/// Los 6 ejes alrededor del Propósito. `label` es el valor guardado en Firestore y `key` la llave en `ejes`.
enum Axis: String, CaseIterable, Identifiable, Hashable {
    case fisico, mental, social, profesional, financiero, espiritual

    var id: String { rawValue }
    var key: String { rawValue }

    var label: String {
        switch self {
        case .fisico: return "Físico"
        case .mental: return "Mental"
        case .social: return "Social"
        case .profesional: return "Profesional"
        case .financiero: return "Financiero"
        case .espiritual: return "Espiritual"
        }
    }

    /// Ícono SF Symbols del eje.
    var symbol: String {
        switch self {
        case .fisico: return "figure.run"
        case .mental: return "brain.head.profile"
        case .social: return "person.2"
        case .profesional: return "briefcase"
        case .financiero: return "wallet.pass"
        case .espiritual: return "sparkle"
        }
    }

    /// Color del eje en el rediseño (anillos, barras y etiquetas).
    var hex: UInt32 {
        switch self {
        case .fisico, .social: return 0x9AAE52
        case .mental, .profesional, .financiero: return 0x7F95C6
        case .espiritual: return 0xB9C889
        }
    }

    var sub: String {
        switch self {
        case .fisico: return "En movimiento"
        case .mental: return "Más enfoque"
        case .social: return "Con mi gente"
        case .profesional: return "Construyendo"
        case .financiero: return "Mejores hábitos"
        case .espiritual: return "Más presente"
        }
    }

    var desc: String {
        switch self {
        case .fisico: return "Tu cuerpo es tu herramienta. Sin energía física no hay disciplina ni logros."
        case .mental: return "Controla tu mente antes de que ella te controle. Aquí vive la procrastinación."
        case .social: return "Las relaciones que cultivas dicen exactamente quién eres."
        case .profesional: return "Vuélvete muy bueno en algo. El progreso se mide contra tu propio ayer."
        case .financiero: return "No se trata de ser rico. Se trata de no depender de nadie."
        case .espiritual: return "Sin esto, el éxito en todo lo demás sabe vacío."
        }
    }

    /// Igual que `axisMeta`: si el nombre no existe, regresa Mental.
    static func of(_ label: String?) -> Axis { allCases.first { $0.label == label } ?? .mental }
    static func orNil(_ label: String?) -> Axis? { allCases.first { $0.label == label } }
}

struct Level { let name: String; let points: Int }

let levels = [
    Level(name: "Principiante", points: 0),
    Level(name: "Comprometido", points: 100),
    Level(name: "Constante", points: 500),
    Level(name: "Elite", points: 1500),
    Level(name: "Locked In", points: 3000),
]

func levelFor(_ points: Int) -> Level { levels.last { points >= $0.points } ?? levels[0] }

let defaultPurpose = "Construirme para construir algo grande."

struct Quote { let text: String; let author: String; let source: String }

/// Frases de pensadores clásicos (dominio público).
let quotes = [
    Quote(text: "No es que tengamos poco tiempo, sino que perdemos mucho.", author: "Séneca", source: "De la brevedad de la vida, I"),
    Quote(text: "Mientras aplazamos, la vida pasa.", author: "Séneca", source: "Cartas a Lucilio, 1"),
    Quote(text: "Deja de discutir cómo debe ser un hombre bueno. Sé uno.", author: "Marco Aurelio", source: "Meditaciones, X.16"),
    Quote(text: "Lo que se interpone en el camino se convierte en el camino.", author: "Marco Aurelio", source: "Meditaciones, V.20"),
    Quote(text: "Un viaje de mil millas comienza con un solo paso.", author: "Lao Tse", source: "Tao Te Ching, 64"),
    Quote(text: "Quien tiene un porqué para vivir puede soportar casi cualquier cómo.", author: "Nietzsche", source: "El ocaso de los ídolos, Máximas 12"),
    Quote(text: "Nada grande se logró jamás sin entusiasmo.", author: "Emerson", source: "Círculos"),
    Quote(text: "La vida es breve; el arte, largo.", author: "Hipócrates", source: "Aforismos, I.1"),
    Quote(text: "Una vida sin examen no merece ser vivida.", author: "Sócrates", source: "Platón, Apología 38a"),
    Quote(text: "Nos hacemos valientes haciendo actos valientes.", author: "Aristóteles", source: "Ética a Nicómaco, II.1"),
    Quote(text: "El hombre superior exige de sí mismo; el hombre vulgar exige de los demás.", author: "Confucio", source: "Analectas, XV"),
]

func quoteOfTheDay() -> Quote {
    let day = Calendar.current.ordinality(of: .day, in: .year, for: Date()) ?? 1
    return quotes[day % quotes.count]
}

func timeAgo(_ date: Date) -> String {
    let s = max(0, Int(Date().timeIntervalSince(date)))
    if s < 60 { return "ahora" }
    let m = s / 60
    if m < 60 { return "hace \(m) min" }
    let h = m / 60
    if h < 24 { return "hace \(h) h" }
    let d = h / 24
    if d < 7 { return "hace \(d) d" }
    let f = DateFormatter()
    f.locale = esMX
    f.dateFormat = "d MMM"
    return f.string(from: date)
}

func formatCount(_ n: Int) -> String {
    let f = NumberFormatter()
    f.locale = esMX
    f.numberStyle = .decimal
    return f.string(from: NSNumber(value: n)) ?? "\(n)"
}

/// Minúsculas y sin acentos, para que "jose" encuentre a "José".
func normalizeSearch(_ text: String) -> String {
    text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: esMX).trimmingCharacters(in: .whitespaces)
}

// MARK: - Rachas

private var dayFormatter: DateFormatter = {
    let f = DateFormatter()
    f.calendar = Calendar(identifier: .gregorian)
    f.locale = Locale(identifier: "en_US_POSIX")
    f.dateFormat = "yyyy-MM-dd"
    return f
}()

/// Fecha local YYYY-MM-DD (la racha se cuenta por día del usuario, no UTC).
func dayKey(_ date: Date = Date()) -> String { dayFormatter.string(from: date) }

func daysAgoKey(_ n: Int) -> String { dayKey(Calendar.current.date(byAdding: .day, value: -n, to: Date())!) }

func yesterdayKey() -> String { daysAgoKey(1) }

/// Semana actual identificada por su lunes. Un comodín de racha por semana.
func weekKey(_ date: Date = Date()) -> String {
    var cal = Calendar(identifier: .gregorian)
    cal.firstWeekday = 2
    let weekday = cal.component(.weekday, from: date) // 1 = domingo
    let back = (weekday + 5) % 7
    return dayKey(cal.date(byAdding: .day, value: -back, to: date)!)
}

protocol StreakFields {
    var racha: Int { get }
    var ultimoDiaActivo: String { get }
    var comodinSemana: String { get }
}

struct StreakData: StreakFields {
    var racha: Int
    var rachaMax: Int
    var ultimoDiaActivo: String
    var comodinSemana: String

    init(_ data: Fields) {
        racha = data.int("racha")
        rachaMax = data.int("rachaMax")
        ultimoDiaActivo = data.str("ultimoDiaActivo")
        comodinSemana = data.str("comodinSemana")
    }
}

func comodinDisponible(_ p: StreakFields?) -> Bool { p?.comodinSemana != weekKey() }

/// La racha se salva con el comodín: faltó exactamente ayer y queda comodín esta semana.
func rachaEnRiesgo(_ p: StreakFields?) -> Bool {
    (p?.racha ?? 0) > 0 && p?.ultimoDiaActivo == daysAgoKey(2) && comodinDisponible(p)
}

/// Racha visible: si el último día activo fue antes de ayer, la racha ya se rompió.
func effectiveStreak(_ p: StreakFields?) -> Int {
    guard let p, !p.ultimoDiaActivo.isEmpty else { return 0 }
    if p.ultimoDiaActivo == dayKey() || p.ultimoDiaActivo == yesterdayKey() || rachaEnRiesgo(p) { return p.racha }
    return 0
}

/// Racha después de una actividad hoy. Si faltó solo ayer, gasta el comodín de la semana.
func nextStreak(_ d: StreakData) -> Fields {
    let today = dayKey()
    var comodin: String?
    let racha: Int
    if d.ultimoDiaActivo == today {
        racha = max(d.racha, 1)
    } else if d.ultimoDiaActivo == yesterdayKey() {
        racha = d.racha + 1
    } else if rachaEnRiesgo(d) {
        comodin = weekKey()
        racha = d.racha + 1
    } else {
        racha = 1
    }
    var out: Fields = ["racha": racha, "rachaMax": max(d.rachaMax, racha), "ultimoDiaActivo": today]
    if let comodin { out["comodinSemana"] = comodin }
    return out
}
