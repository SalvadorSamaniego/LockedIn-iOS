import Foundation
import FirebaseFirestore

/*
 Retos: hábitos de N días con un check-in diario.
 - `challenges/{id}`: reto público compartido, con `participantCount`.
 - `challenges/{id}/participants/{uid}`: avance público de cada persona (ranking).
 - `users/{uid}/challenges/{id}`: mi copia privada (también la de los retos privados).
 */

enum ChallengeVisibility: String, CaseIterable, Identifiable {
    case publico = "Público"
    case privado = "Privado"
    var id: String { rawValue }
}

struct ChallengeInfo: Equatable {
    var name: String
    var hashtag: String
    var axis: Axis
    var description: String
    var durationDays: Int

    var fields: Fields {
        ["name": name, "hashtag": hashtag, "axis": axis.label, "description": description, "durationDays": durationDays]
    }
}

struct PublicChallenge: Identifiable {
    let id: String
    let info: ChallengeInfo
    let participantCount: Int
    let creatorName: String
    var template = false
}

struct MyChallenge: Identifiable, Equatable {
    let id: String
    let info: ChallengeInfo
    let checkIns: Int
    let lastCheckIn: String
    let racha: Int
    let progress: Int
    let visibility: ChallengeVisibility
    /// true si existe `challenges/{id}` (ranking compartido).
    let shared: Bool

    var name: String { info.name }
    var hashtag: String { info.hashtag }
    var axis: Axis { info.axis }
    var durationDays: Int { info.durationDays }
    var finished: Bool { checkIns >= durationDays }
    var doneToday: Bool { lastCheckIn == dayKey() }
}

struct Participant: Identifiable {
    var id: String { uid }
    let uid: String
    let nombre: String
    let photoURL: String
    let checkIns: Int
    let lastCheckIn: String
    let racha: Int
}

struct CheckInResult { let day: Int; let completed: Bool; let already: Bool }

private struct JoinOutcome { let creator: String; let info: ChallengeInfo? }

/// Retos sugeridos: se crean en Firestore la primera vez que alguien se une.
let challengeTemplates: [(String, ChallengeInfo)] = [
    ("popular-1", ChallengeInfo(name: "Despierta a las 6", hashtag: "#ModoAM", axis: .fisico, description: "Empieza tu mañana con movimiento y energía.", durationDays: 14)),
    ("popular-2", ChallengeInfo(name: "Una hora sin pantalla", hashtag: "#Enfoque60", axis: .mental, description: "Reserva 60 minutos al día para concentrarte.", durationDays: 7)),
    ("popular-3", ChallengeInfo(name: "Ahorro constante", hashtag: "#Ahorro90", axis: .financiero, description: "Aparta una cantidad fija cada día, aunque sea poca.", durationDays: 30)),
    ("popular-4", ChallengeInfo(name: "10 páginas al día", hashtag: "#Lectura30", axis: .mental, description: "Diez páginas diarias. En un mes, un libro terminado.", durationDays: 30)),
    ("popular-5", ChallengeInfo(name: "Llama a alguien que quieres", hashtag: "#ConectarMejor", axis: .social, description: "Una llamada o mensaje sincero al día.", durationDays: 7)),
]

func makeHashtag(_ name: String) -> String {
    let folded = name.folding(options: .diacriticInsensitive, locale: esMX)
    let compact = folded.unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) && $0.isASCII }
    let tag = String(String.UnicodeScalarView(compact))
    return "#" + (tag.isEmpty ? "Reto" : tag)
}

private func infoFrom(_ d: Fields, duration fallback: Int = 30) -> ChallengeInfo {
    let days = d.int("durationDays", fallback)
    return ChallengeInfo(
        name: d.str("name", "Reto"), hashtag: d.str("hashtag"), axis: Axis.of(d.str("axis", "Mental")),
        description: d.str("description"), durationDays: days > 0 ? days : fallback
    )
}

/// Normaliza `users/{uid}/challenges`, incluidos los retos viejos (progreso en %, sin check-ins).
func mapMyChallenge(_ id: String, _ d: Fields) -> MyChallenge {
    let rawDuration = d.int("durationDays")
    let daysLeft = d.int("daysLeft")
    let duration = rawDuration > 0 ? rawDuration : (daysLeft > 0 ? daysLeft : 30)
    let checkIns = d["checkIns"] != nil ? d.int("checkIns") : Int((Double(d.int("progress")) / 100 * Double(duration)).rounded())
    var info = infoFrom(d)
    info.durationDays = duration
    return MyChallenge(
        id: id, info: info, checkIns: checkIns, lastCheckIn: d.str("lastCheckIn"), racha: d.int("racha"),
        progress: min(100, Int((Double(checkIns) / Double(duration) * 100).rounded())),
        visibility: d.str("visibility") == "Privado" ? .privado : .publico,
        shared: d.bool("shared")
    )
}

func mapPublicChallenge(_ id: String, _ d: Fields) -> PublicChallenge {
    PublicChallenge(id: id, info: infoFrom(d), participantCount: d.int("participantCount"), creatorName: d.str("creatorName"))
}

func mapParticipant(_ id: String, _ d: Fields) -> Participant {
    Participant(uid: id, nombre: d.str("nombre"), photoURL: d.str("photoURL"), checkIns: d.int("checkIns"), lastCheckIn: d.str("lastCheckIn"), racha: d.int("racha"))
}

func participantsLabel(_ n: Int) -> String {
    n == 0 ? "Sé el primero" : "\(formatCount(n)) \(n == 1 ? "participante" : "participantes")"
}

enum Challenges {
    private static func challengeRef(_ id: String) -> DocumentReference { Db.challenges().document(id) }
    private static func participantRef(_ id: String, _ uid: String) -> DocumentReference { challengeRef(id).collection("participants").document(uid) }
    static func myRef(_ uid: String, _ id: String) -> DocumentReference { Db.userCol(uid, "challenges").document(id) }

    static func mine(_ uid: String) -> Query { Db.userCol(uid, "challenges") }
    static func popular() -> Query { Db.challenges().order(by: "participantCount", descending: true).limit(to: 20) }
    static func doc(_ id: String) -> DocumentReference { challengeRef(id) }
    static func ranking(_ id: String) -> Query { challengeRef(id).collection("participants").order(by: "checkIns", descending: true).limit(to: 50) }

    private static func newParticipant(_ actor: Actor) -> Fields {
        ["uid": actor.uid, "nombre": String(actor.name.prefix(60)), "photoURL": actor.photoURL, "checkIns": 0, "lastCheckIn": "", "racha": 0, "joinedAt": FieldValue.serverTimestamp()]
    }

    private static func newMine(_ info: ChallengeInfo, _ visibility: ChallengeVisibility) -> Fields {
        info.fields.merging([
            "checkIns": 0, "lastCheckIn": "", "racha": 0, "progress": 0, "visibility": visibility.rawValue,
            "shared": visibility == .publico, "createdAt": FieldValue.serverTimestamp(),
        ]) { $1 }
    }

    private static func creatorFields(_ actor: Actor) -> Fields {
        ["creatorUid": actor.uid, "creatorName": String(actor.name.prefix(60)), "participantCount": 1, "createdAt": FieldValue.serverTimestamp()]
    }

    /// Me une a un reto público. Si es una plantilla que nadie ha usado, la crea.
    static func join(actor: Actor, id: String) async throws {
        let template = challengeTemplates.first { $0.0 == id }?.1
        let joined: JoinOutcome = try await Db.transaction { tx in
            let challenge = try tx.getDocument(challengeRef(id))
            let participant = try tx.getDocument(participantRef(id, actor.uid))
            if participant.exists { return JoinOutcome(creator: "", info: nil) }
            let info: ChallengeInfo
            var creator = actor.uid
            if challenge.exists, let data = challenge.data() {
                info = infoFrom(data)
                creator = data.str("creatorUid")
                tx.updateData(["participantCount": data.int("participantCount") + 1], forDocument: challengeRef(id))
            } else if let template {
                info = template
                tx.setData(info.fields.merging(creatorFields(actor)) { $1 }, forDocument: challengeRef(id))
            } else {
                throw AppError("Este reto ya no existe.")
            }
            tx.setData(newParticipant(actor), forDocument: participantRef(id, actor.uid))
            tx.setData(newMine(info, .publico), forDocument: myRef(actor.uid, id))
            return JoinOutcome(creator: creator, info: info)
        }
        // Aviso a quien creó el reto. Si falla, unirse ya funcionó.
        let creator = joined.creator
        if let info = joined.info, !creator.isEmpty, creator != actor.uid {
            try? await Notifications.ref(creator, NotificationIds.challengeJoin(id, actor.uid))
                .setData(Notifications.build(.challengeJoin, actor, challengeId: id, preview: "\(info.hashtag) · \(info.name)"))
        }
    }

    /// Avisa a quienes iban empatados conmigo y ahora quedan un día atrás.
    static func notifyPassed(actor: Actor, challenge: MyChallenge, day: Int) async {
        guard day >= 2 else { return }
        guard let snap = try? await challengeRef(challenge.id).collection("participants")
            .whereField("checkIns", isEqualTo: day - 1).limit(to: 6).getDocuments() else { return }
        let batch = Db.firestore.batch()
        var count = 0
        for doc in snap.documents where doc.documentID != actor.uid {
            batch.setData(
                Notifications.build(.challengePass, actor, challengeId: challenge.id, preview: "\(challenge.hashtag.isEmpty ? challenge.name : challenge.hashtag) · va en el día \(day)"),
                forDocument: Notifications.ref(doc.documentID, NotificationIds.challengePass(challenge.id, actor.uid))
            )
            count += 1
        }
        if count > 0 { try? await batch.commit() }
    }

    /// Crea un reto. Los públicos se comparten con ranking; los privados solo viven en mi perfil.
    static func create(actor: Actor, info: ChallengeInfo, visibility: ChallengeVisibility) async throws -> String {
        if visibility == .privado {
            let ref = Db.userCol(actor.uid, "challenges").document()
            try await ref.setData(newMine(info, .privado))
            return ref.documentID
        }
        let ref = Db.challenges().document()
        let batch = Db.firestore.batch()
        batch.setData(info.fields.merging(creatorFields(actor)) { $1 }, forDocument: ref)
        batch.setData(newParticipant(actor), forDocument: participantRef(ref.documentID, actor.uid))
        batch.setData(newMine(info, .publico), forDocument: myRef(actor.uid, ref.documentID))
        try await batch.commit()
        return ref.documentID
    }

    /// Check-in de hoy. Devuelve el día alcanzado y si con él se completó el reto.
    static func checkIn(uid: String, id: String) async throws -> CheckInResult {
        let today = dayKey()
        return try await Db.transaction { tx -> CheckInResult in
            let mineSnap = try tx.getDocument(myRef(uid, id))
            guard mineSnap.exists, let data = mineSnap.data() else { throw AppError("No estás en este reto.") }
            let mine = mapMyChallenge(id, data)
            var participant: DocumentSnapshot?
            if mine.shared { participant = try tx.getDocument(participantRef(id, uid)) }
            if mine.lastCheckIn == today || mine.checkIns >= mine.durationDays {
                return CheckInResult(day: mine.checkIns, completed: false, already: true)
            }
            let checkIns = mine.checkIns + 1
            let racha = mine.lastCheckIn == yesterdayKey() ? mine.racha + 1 : 1
            let progress = min(100, Int((Double(checkIns) / Double(mine.durationDays) * 100).rounded()))
            tx.updateData(["checkIns": checkIns, "lastCheckIn": today, "racha": racha, "progress": progress], forDocument: myRef(uid, id))
            if participant?.exists == true {
                tx.updateData(["checkIns": checkIns, "lastCheckIn": today, "racha": racha], forDocument: participantRef(id, uid))
            }
            return CheckInResult(day: checkIns, completed: checkIns >= mine.durationDays, already: false)
        }
    }

    /// Salir de un reto: borra mi copia y, si es compartido, mi lugar en el ranking.
    static func leave(uid: String, id: String, shared: Bool) async throws {
        let _: Bool = try await Db.transaction { tx in
            if shared {
                let challenge = try tx.getDocument(challengeRef(id))
                let participant = try tx.getDocument(participantRef(id, uid))
                if challenge.exists, participant.exists {
                    let count = challenge.data()?.int("participantCount", 1) ?? 1
                    tx.updateData(["participantCount": max(0, count - 1)], forDocument: challengeRef(id))
                    tx.deleteDocument(participantRef(id, uid))
                }
            }
            tx.deleteDocument(myRef(uid, id))
            return true
        }
    }
}
