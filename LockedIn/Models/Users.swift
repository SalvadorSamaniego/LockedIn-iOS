import Foundation

/// Preferencia guardada en `users/{uid}.recordatorio`.
struct ReminderSettings: Equatable {
    var activo: Bool
    var hora: Int
    var minuto: Int
    static let `default` = ReminderSettings(activo: false, hora: 20, minuto: 0)
}

/// `users/{uid}`: perfil privado (solo el dueño lo lee).
struct UserProfile: StreakFields, Equatable {
    var nombre: String
    var email: String
    var racha: Int
    var rachaMax: Int
    var ultimoDiaActivo: String
    var puntos: Int
    var ejes: [String: Int]
    var proposito: String
    var bio: String
    var photoURL: String
    var retoDelDia: String
    var comunidades: [String]
    var ejesFoco: [String]
    /// false al registrarse; true al terminar u omitir la bienvenida; nil en cuentas viejas.
    var bienvenidaCompletada: Bool?
    var recordatorio: ReminderSettings?
    var comodinSemana: String
    /// Racha congelada (viaje, enfermedad). Solo en el perfil privado.
    var pausa: StreakPause? = nil
    /// Mes (YYYY-MM) de la última pausa: una por mes.
    var pausaMes: String = ""
    var autoevaluacion: SelfAssessments? = nil
    var enfoque = FocusStats(sesiones: 0, minutos: 0)
    var createdAt: Date? = nil
    /// Hábitos diarios que la persona se puso en cada eje (llave `Axis.key`).
    var habitos: [String: [Habit]] = [:]
    /// Qué hábitos palomeó y en qué día; si no es hoy, todo cuenta como pendiente.
    var habitosHoy = HabitDay(fecha: "", hechos: [:])
    /// Color del avatar elegido en Editar perfil: 1 a 5, o 0 = automático.
    var avatarColor: Int = 0

    func habits(_ axis: Axis) -> [Habit] { habitos[axis.key] ?? [] }

    /// IDs palomeados hoy en el eje (solo de hábitos que siguen existiendo).
    func doneToday(_ axis: Axis) -> Set<String> {
        guard habitosHoy.fecha == dayKey() else { return [] }
        let ids = Set(habits(axis).map(\.id))
        return Set(habitosHoy.hechos[axis.key] ?? []).intersection(ids)
    }

    /// % del eje hoy: hábitos cumplidos / hábitos del eje.
    func pct(_ axis: Axis) -> Int {
        let total = habits(axis).count
        return total == 0 ? 0 : doneToday(axis).count * 100 / total
    }

    /// Puede pausar si no hay una pausa en curso o por venir y no la usó este mes.
    var puedePausar: Bool { pausaMes != monthKey() && (pausa == nil || pausa!.hasta < dayKey()) }
}

/// Hábito diario de un eje (lo escribe la persona).
struct Habit: Equatable, Identifiable {
    let id: String
    let texto: String
    var fields: Fields { ["id": id, "texto": texto] }
}

/// Hábitos palomeados en `fecha` por eje.
struct HabitDay: Equatable {
    let fecha: String
    let hechos: [String: [String]]
}

/// Máximo de hábitos por eje.
let maxHabits = 8

private func mapHabits(_ d: Fields) -> [String: [Habit]] {
    let raw = d.map("habitos")
    return Dictionary(uniqueKeysWithValues: Axis.allCases.map { axis in
        (axis.key, ((raw[axis.key] as? [Any]) ?? []).compactMap { item -> Habit? in
            guard let m = item as? Fields, let id = m["id"] as? String else { return nil }
            return Habit(id: id, texto: m.str("texto"))
        })
    })
}

private func mapHabitDay(_ d: Fields) -> HabitDay {
    let raw = d.map("habitosHoy")
    let hechos = raw.map("hechos")
    return HabitDay(fecha: raw.str("fecha"), hechos: Dictionary(uniqueKeysWithValues: Axis.allCases.map { ($0.key, hechos.strings($0.key)) }))
}

/// "Del 1 al 10, ¿cómo estás en cada área?" — valores por `Axis.key`.
struct SelfAssessment: Equatable {
    let fecha: String
    let valores: [String: Int]
    func value(_ axis: Axis) -> Int { valores[axis.key] ?? 0 }

    init?(_ value: Any?) {
        guard let map = value as? Fields, let raw = map["valores"] as? Fields else { return nil }
        fecha = map.str("fecha")
        valores = raw.compactMapValues { ($0 as? NSNumber)?.intValue }
    }
}

/// La primera evaluación (al registrarse) y la más reciente, para ver cuánto cambiaste.
struct SelfAssessments: Equatable {
    let inicial: SelfAssessment
    let actual: SelfAssessment

    init?(_ d: Fields) {
        let raw = d.map("autoevaluacion")
        guard let first = SelfAssessment(raw["inicial"]) else { return nil }
        inicial = first
        actual = SelfAssessment(raw["actual"]) ?? first
    }
}

/// Totales de las sesiones de enfoque terminadas.
struct FocusStats: Equatable {
    var sesiones: Int
    var minutos: Int
}

/// `profiles/{uid}`: copia pública del perfil (nunca el email).
struct PublicProfile: StreakFields, Identifiable {
    var id: String { uid }
    let uid: String
    let nombre: String
    let racha: Int
    let rachaMax: Int
    let ultimoDiaActivo: String
    let puntos: Int
    let ejes: [String: Int]
    let bio: String
    let proposito: String
    let photoURL: String
    let comunidades: [String]
    let comodinSemana: String
    var avatarColor: Int = 0

    func pct(_ axis: Axis) -> Int { ejes[axis.key] ?? 0 }
}

/// % por eje del perfil público: solo cuenta si es de hoy (los hábitos se reinician cada día).
private func mapAxes(_ d: Fields) -> [String: Int] {
    let ejes = d.map("ejes")
    let today = dayKey()
    return Dictionary(uniqueKeysWithValues: Axis.allCases.map { axis in
        let entry = ejes.map(axis.key)
        return (axis.key, entry.str("fecha") == today ? entry.int("pct") : 0)
    })
}

func mapUserProfile(_ d: Fields) -> UserProfile {
    let reminder = d["recordatorio"] as? Fields
    return UserProfile(
        nombre: d.str("nombre"),
        email: d.str("email"),
        racha: d.int("racha"),
        rachaMax: d.int("rachaMax"),
        ultimoDiaActivo: d.str("ultimoDiaActivo"),
        puntos: d.int("puntos"),
        ejes: mapAxes(d),
        proposito: d.str("proposito"),
        bio: d.str("bio"),
        photoURL: d.str("photoURL"),
        retoDelDia: d.str("retoDelDia"),
        comunidades: d.strings("comunidades"),
        ejesFoco: d.strings("ejesFoco"),
        bienvenidaCompletada: d["bienvenidaCompletada"] as? Bool,
        recordatorio: reminder.map { ReminderSettings(activo: $0.bool("activo"), hora: $0.int("hora", 20), minuto: $0.int("minuto")) },
        comodinSemana: d.str("comodinSemana"),
        pausa: StreakPause(d["pausa"]),
        pausaMes: d.str("pausaMes"),
        autoevaluacion: SelfAssessments(d),
        enfoque: FocusStats(sesiones: d.map("enfoque").int("sesiones"), minutos: d.map("enfoque").int("minutos")),
        createdAt: d.date("createdAt"),
        habitos: mapHabits(d),
        habitosHoy: mapHabitDay(d),
        avatarColor: d.int("avatarColor")
    )
}

func mapPublicProfile(_ uid: String, _ d: Fields) -> PublicProfile {
    PublicProfile(
        uid: uid, nombre: d.str("nombre"), racha: d.int("racha"), rachaMax: d.int("rachaMax"),
        ultimoDiaActivo: d.str("ultimoDiaActivo"), puntos: d.int("puntos"), ejes: mapAxes(d), bio: d.str("bio"),
        proposito: d.str("proposito"), photoURL: d.str("photoURL"), comunidades: d.strings("comunidades"),
        comodinSemana: d.str("comodinSemana"), avatarColor: d.int("avatarColor")
    )
}

/// Campos copiados a `profiles/{uid}` (deben coincidir con el hasOnly de las reglas).
func publicProfileData(_ p: UserProfile) -> Fields {
    [
        "nombre": p.nombre,
        "racha": p.racha,
        "rachaMax": p.rachaMax,
        "ultimoDiaActivo": p.ultimoDiaActivo,
        "puntos": p.puntos,
        "ejes": Dictionary(uniqueKeysWithValues: Axis.allCases.map { ($0.key, ["pct": p.pct($0), "fecha": dayKey()] as Fields) }),
        "bio": p.bio,
        "proposito": p.proposito,
        "photoURL": p.photoURL,
        "comunidades": p.comunidades,
        "comodinSemana": p.comodinSemana,
        "avatarColor": p.avatarColor,
    ]
}

/// Usuarios nuevos (false) y cuentas viejas sin propósito ven la bienvenida.
func needsOnboarding(_ p: UserProfile?) -> Bool {
    guard let p, p.bienvenidaCompletada != true else { return false }
    return p.bienvenidaCompletada == false || p.proposito.trimmingCharacters(in: .whitespaces).isEmpty
}

struct OnboardingAnswers {
    var proposito: String
    var ejesFoco: [Axis]
    var comunidades: [String]
    /// Autoevaluación del 1 al 10; vacía si la omitió.
    var evaluacion: [Axis: Int] = [:]
}

private func assessmentData(_ values: [Axis: Int]) -> Fields {
    [
        "fecha": dayKey(),
        "valores": Dictionary(uniqueKeysWithValues: Axis.allCases.map { ($0.key, min(max(values[$0] ?? 5, 1), 10)) }),
    ]
}

/// Escrituras sobre el perfil propio (antes vivían en AuthContext).
enum Users {
    static func createProfile(uid: String, nombre: String, email: String?) async throws {
        try await Db.user(uid).setData([
            "nombre": nombre,
            "email": email ?? NSNull(),
            "racha": 0,
            "rachaMax": 0,
            "puntos": 0,
            "ejes": Dictionary(uniqueKeysWithValues: Axis.allCases.map { ($0.key, ["pct": 0]) }),
            "proposito": "",
            "bio": "",
            "bienvenidaCompletada": false,
            "createdAt": FieldValue.serverTimestamp(),
        ])
    }

    static func publishPublicProfile(uid: String, profile: UserProfile) async throws {
        try await Db.profiles().document(uid).setData(publicProfileData(profile))
    }

    /// Registra actividad en un eje (reto del día, check-in de reto, sesión de enfoque): racha del día,
    /// +5 puntos y una entrada en el historial. El % del eje ya no cambia: sale de los hábitos de hoy.
    static func recordAxisProgress(uid: String, axis: Axis, description: String, dailyChallenge: Bool = false) async throws {
        let userRef = Db.user(uid)
        let entryRef = Db.userCol(uid, "axisEntries").document()
        let rewardRef = Db.userCol(uid, "pointEvents").document("axis-\(entryRef.documentID)")
        _ = try await Db.transaction { tx -> Bool in
            let snap = try tx.getDocument(userRef)
            guard snap.exists, let data = snap.data() else { throw AppError("No encontramos el perfil de usuario.") }
            var update: Fields = [:]
            nextStreak(StreakData(data)).forEach { update[$0.key] = $0.value }
            if dailyChallenge { update["retoDelDia"] = dayKey() }
            update["puntos"] = data.int("puntos") + 5
            tx.updateData(update, forDocument: userRef)
            tx.setData(["puntos": 5, "motivo": "registrar-avance", "createdAt": FieldValue.serverTimestamp()], forDocument: rewardRef)
            tx.setData([
                "eje": axis.label,
                "descripcion": description.trimmingCharacters(in: .whitespacesAndNewlines),
                "incremento": 0,
                "createdAt": FieldValue.serverTimestamp(),
            ], forDocument: entryRef)
            return true
        }
    }

    /// Puntos con id fijo: si la recompensa ya existe, no se vuelve a dar.
    @discardableResult
    static func awardPoints(uid: String, rewardId: String, points: Int, reason: String) async throws -> Int {
        let userRef = Db.user(uid)
        let rewardRef = Db.userCol(uid, "pointEvents").document(rewardId)
        return try await Db.transaction { tx -> Int in
            let user = try tx.getDocument(userRef)
            let reward = try tx.getDocument(rewardRef)
            guard user.exists, let data = user.data() else { throw AppError("No encontramos el perfil de usuario.") }
            let current = data.int("puntos")
            if reward.exists { return current }
            tx.updateData(["puntos": current + points], forDocument: userRef)
            tx.setData(["puntos": points, "motivo": reason, "createdAt": FieldValue.serverTimestamp()], forDocument: rewardRef)
            return current + points
        }
    }

    /// Usado al publicar: +10 puntos y racha en la misma transacción del post.
    static func postRewardUpdate(_ data: Fields) -> Fields {
        var out = nextStreak(StreakData(data))
        out["puntos"] = data.int("puntos") + 10
        return out
    }

    static func updateProfileInfo(uid: String, nombre: String?, bio: String?, proposito: String?, avatarColor: Int? = nil) async throws {
        var clean: Fields = [:]
        if let avatarColor { clean["avatarColor"] = min(max(avatarColor, 0), 5) }
        if let nombre { clean["nombre"] = String(nombre.trimmingCharacters(in: .whitespacesAndNewlines).prefix(40)) }
        if let bio { clean["bio"] = String(bio.trimmingCharacters(in: .whitespacesAndNewlines).prefix(160)) }
        if let proposito { clean["proposito"] = String(proposito.trimmingCharacters(in: .whitespacesAndNewlines).prefix(120)) }
        if (clean["nombre"] as? String) == "" { throw AppError("Tu nombre no puede estar vacío.") }
        try await Db.user(uid).updateData(clean)
        if let name = clean["nombre"] as? String, let user = Db.auth.currentUser {
            let change = user.createProfileChangeRequest()
            change.displayName = name
            try? await change.commitChanges()
        }
    }

    /// Seguir / dejar de seguir. Devuelve true si ahora lo sigo.
    @discardableResult
    static func toggleFollow(actor: Actor, targetUid: String, isFollowing: Bool) async throws -> Bool {
        guard targetUid != actor.uid else { return false }
        let following = Db.userCol(actor.uid, "following").document(targetUid)
        let follower = Db.userCol(targetUid, "followers").document(actor.uid)
        let notification = Notifications.ref(targetUid, NotificationIds.follow(actor.uid))
        let batch = Db.firestore.batch()
        if isFollowing {
            batch.deleteDocument(following)
            batch.deleteDocument(follower)
            batch.deleteDocument(notification)
        } else {
            batch.setData(["uid": targetUid, "createdAt": FieldValue.serverTimestamp()], forDocument: following)
            batch.setData(["uid": actor.uid, "createdAt": FieldValue.serverTimestamp()], forDocument: follower)
            batch.setData(Notifications.build(.follow, actor), forDocument: notification)
        }
        try await batch.commit()
        return !isFollowing
    }

    static func toggleCommunity(uid: String, communityId: String, isMember: Bool) async throws {
        try await Db.user(uid).updateData([
            "comunidades": isMember ? FieldValue.arrayRemove([communityId]) : FieldValue.arrayUnion([communityId]),
        ])
    }

    static func completeOnboarding(uid: String, answers: OnboardingAnswers) async throws {
        var fields: Fields = [
            "bienvenidaCompletada": true,
            "ejesFoco": answers.ejesFoco.prefix(3).map(\.label),
        ]
        let purpose = String(answers.proposito.trimmingCharacters(in: .whitespacesAndNewlines).prefix(120))
        if !purpose.isEmpty { fields["proposito"] = purpose }
        if !answers.comunidades.isEmpty { fields["comunidades"] = FieldValue.arrayUnion(answers.comunidades) }
        if !answers.evaluacion.isEmpty {
            let assessment = assessmentData(answers.evaluacion)
            fields["autoevaluacion"] = ["inicial": assessment, "actual": assessment]
        }
        try await Db.user(uid).updateData(fields)
    }

    /// Guarda una autoevaluación. La primera también es la inicial; las siguientes solo cambian la "actual".
    static func saveSelfAssessment(uid: String, values: [Axis: Int], profile: UserProfile?) async throws {
        let assessment = assessmentData(values)
        var fields: Fields = ["autoevaluacion.actual": assessment]
        if profile?.autoevaluacion == nil { fields["autoevaluacion.inicial"] = assessment }
        try await Db.user(uid).updateData(fields)
    }

    // MARK: Hábitos diarios

    static func addHabit(uid: String, axis: Axis, text: String, current: [Habit]) async throws {
        let clean = String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(60))
        guard !clean.isEmpty else { throw AppError("Escribe el hábito.") }
        guard current.count < maxHabits else { throw AppError("Puedes tener hasta \(maxHabits) hábitos por eje.") }
        let next = current + [Habit(id: String(UUID().uuidString.prefix(8)).lowercased(), texto: clean)]
        try await Db.user(uid).updateData(["habitos.\(axis.key)": next.map(\.fields)])
    }

    static func removeHabit(uid: String, axis: Axis, id: String, current: [Habit]) async throws {
        try await Db.user(uid).updateData(["habitos.\(axis.key)": current.filter { $0.id != id }.map(\.fields)])
    }

    /// Palomea (o despalomea) un hábito de hoy y guarda el % del eje. Palomear cuenta como actividad:
    /// suma a la racha, queda en el historial del eje y da +5 puntos una sola vez por hábito y día.
    static func toggleHabit(uid: String, axis: Axis, habit: Habit, done: Bool) async throws {
        let userRef = Db.user(uid)
        let today = dayKey()
        let entryRef = Db.userCol(uid, "axisEntries").document()
        let rewardRef = Db.userCol(uid, "pointEvents").document("habit-\(today)-\(habit.id)")
        _ = try await Db.transaction { tx -> Bool in
            let snap = try tx.getDocument(userRef)
            let reward = try tx.getDocument(rewardRef)
            guard snap.exists, let data = snap.data() else { throw AppError("No encontramos el perfil de usuario.") }
            let profile = mapUserProfile(data)
            let day = profile.habitosHoy.fecha == today ? profile.habitosHoy : HabitDay(fecha: today, hechos: [:])
            let ids = Set(profile.habits(axis).map(\.id))
            let before = Set(day.hechos[axis.key] ?? []).intersection(ids)
            let after = done ? before.union([habit.id]) : before.subtracting([habit.id])
            var hechos: [String: [String]] = [:]
            for a in Axis.allCases { hechos[a.key] = a == axis ? Array(after) : (day.hechos[a.key] ?? []) }
            let pct = ids.isEmpty ? 0 : after.count * 100 / ids.count
            var update: Fields = [
                "habitosHoy": ["fecha": today, "hechos": hechos] as Fields,
                "ejes.\(axis.key)": ["pct": pct, "fecha": today] as Fields,
            ]
            let newlyDone = done && !before.contains(habit.id)
            let firstTime = newlyDone && !reward.exists
            if newlyDone { nextStreak(StreakData(data)).forEach { update[$0.key] = $0.value } }
            if firstTime { update["puntos"] = data.int("puntos") + 5 }
            tx.updateData(update, forDocument: userRef)
            if firstTime {
                tx.setData(["puntos": 5, "motivo": "habito", "createdAt": FieldValue.serverTimestamp()], forDocument: rewardRef)
                tx.setData(["eje": axis.label, "descripcion": "Hábito: \(habit.texto)", "incremento": 0, "createdAt": FieldValue.serverTimestamp()], forDocument: entryRef)
            }
            return true
        }
    }

    /// Congela la racha `days` días. Empieza hoy, o mañana si hoy ya registró algo.
    static func pauseStreak(uid: String, profile: UserProfile, days: Int) async throws {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let start = profile.ultimoDiaActivo == dayKey() ? cal.date(byAdding: .day, value: 1, to: today)! : today
        let end = cal.date(byAdding: .day, value: min(max(days, 1), maxPauseDays) - 1, to: start)!
        try await Db.user(uid).updateData([
            "pausa": ["desde": dayKey(start), "hasta": dayKey(end)],
            "pausaMes": monthKey(),
        ])
    }

    /// Termina la pausa hoy: si aún no empezaba, se borra (la del mes ya cuenta como usada).
    static func resumeStreak(uid: String, pausa: StreakPause) async throws {
        let value: Any = pausa.desde >= dayKey() ? FieldValue.delete() : ["desde": pausa.desde, "hasta": yesterdayKey()]
        try await Db.user(uid).updateData(["pausa": value])
    }

    /// Sesión de enfoque terminada: racha, +10 puntos en total (5 del registro + 5 de la sesión) y totales.
    static func completeFocusSession(uid: String, axis: Axis, minutes: Int, sessionId: String) async throws {
        try await recordAxisProgress(uid: uid, axis: axis, description: "Sesión de enfoque · \(minutes) min")
        try await awardPoints(uid: uid, rewardId: "focus-\(sessionId)", points: 5, reason: "sesion-enfoque")
        try await Db.user(uid).updateData([
            "enfoque.sesiones": FieldValue.increment(Int64(1)),
            "enfoque.minutos": FieldValue.increment(Int64(minutes)),
        ])
    }

    static func updateReminder(uid: String, settings: ReminderSettings) async throws {
        try await Db.user(uid).setData([
            "recordatorio": ["activo": settings.activo, "hora": settings.hora % 24, "minuto": settings.minuto % 60],
        ], merge: true)
    }
}
