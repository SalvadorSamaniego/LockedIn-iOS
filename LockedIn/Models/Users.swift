import Foundation
import FirebaseAuth
import FirebaseFirestore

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

    func pct(_ axis: Axis) -> Int { ejes[axis.key] ?? 0 }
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

    func pct(_ axis: Axis) -> Int { ejes[axis.key] ?? 0 }
}

private func mapAxes(_ d: Fields) -> [String: Int] {
    let ejes = d.map("ejes")
    return Dictionary(uniqueKeysWithValues: Axis.allCases.map { ($0.key, ejes.map($0.key).int("pct")) })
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
        comodinSemana: d.str("comodinSemana")
    )
}

func mapPublicProfile(_ uid: String, _ d: Fields) -> PublicProfile {
    PublicProfile(
        uid: uid, nombre: d.str("nombre"), racha: d.int("racha"), rachaMax: d.int("rachaMax"),
        ultimoDiaActivo: d.str("ultimoDiaActivo"), puntos: d.int("puntos"), ejes: mapAxes(d), bio: d.str("bio"),
        proposito: d.str("proposito"), photoURL: d.str("photoURL"), comunidades: d.strings("comunidades"),
        comodinSemana: d.str("comodinSemana")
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
        "ejes": Dictionary(uniqueKeysWithValues: Axis.allCases.map { ($0.key, ["pct": p.pct($0)]) }),
        "bio": p.bio,
        "proposito": p.proposito,
        "photoURL": p.photoURL,
        "comunidades": p.comunidades,
        "comodinSemana": p.comodinSemana,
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

    /// +5% en el eje (máx. 100), racha del día y +5 puntos si subió. Devuelve el nuevo %.
    @discardableResult
    static func recordAxisProgress(uid: String, axis: Axis, description: String, dailyChallenge: Bool = false) async throws -> Int {
        let userRef = Db.user(uid)
        let entryRef = Db.userCol(uid, "axisEntries").document()
        let rewardRef = Db.userCol(uid, "pointEvents").document("axis-\(entryRef.documentID)")
        return try await Db.transaction { tx -> Int in
            let snap = try tx.getDocument(userRef)
            let reward = try tx.getDocument(rewardRef)
            guard snap.exists, let data = snap.data() else { throw AppError("No encontramos el perfil de usuario.") }
            let current = data.map("ejes").map(axis.key).int("pct")
            let next = min(current + 5, 100)
            let earns = next > current && !reward.exists

            var update: Fields = ["ejes.\(axis.key).pct": next]
            nextStreak(StreakData(data)).forEach { update[$0.key] = $0.value }
            if dailyChallenge { update["retoDelDia"] = dayKey() }
            if earns { update["puntos"] = data.int("puntos") + 5 }
            tx.updateData(update, forDocument: userRef)
            if earns {
                tx.setData(["puntos": 5, "motivo": "registrar-avance", "createdAt": FieldValue.serverTimestamp()], forDocument: rewardRef)
            }
            tx.setData([
                "eje": axis.label,
                "descripcion": description.trimmingCharacters(in: .whitespacesAndNewlines),
                "incremento": next - current,
                "createdAt": FieldValue.serverTimestamp(),
            ], forDocument: entryRef)
            return next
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

    static func updateProfileInfo(uid: String, nombre: String?, bio: String?, proposito: String?) async throws {
        var clean: Fields = [:]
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
        try await Db.user(uid).updateData(fields)
    }

    static func updateReminder(uid: String, settings: ReminderSettings) async throws {
        try await Db.user(uid).setData([
            "recordatorio": ["activo": settings.activo, "hora": settings.hora % 24, "minuto": settings.minuto % 60],
        ], merge: true)
    }
}
