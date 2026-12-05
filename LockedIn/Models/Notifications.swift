import Foundation
import FirebaseFirestore

/// Quien hace la acción que genera la notificación.
struct Actor {
    let uid: String
    let name: String
    let photoURL: String
}

enum NotificationType: String {
    case like, comment, follow
    case challengeJoin = "challenge_join"
    case challengePass = "challenge_pass"

    var symbol: String {
        switch self {
        case .like: return "heart.fill"
        case .comment: return "bubble.left.fill"
        case .follow: return "person.fill"
        case .challengeJoin: return "trophy.fill"
        case .challengePass: return "bolt.fill"
        }
    }

    var tint: UInt32 {
        switch self {
        case .like: return 0xFF3B4E
        case .comment: return 0x3B5BDB
        case .follow: return 0x6B7A38
        case .challengeJoin: return 0x6C4BB8
        case .challengePass: return 0xB7791F
        }
    }
}

struct AppNotification: Identifiable {
    let id: String
    let type: NotificationType
    let fromUid: String
    let fromName: String
    let fromPhotoURL: String
    let postId: String
    let challengeId: String
    let preview: String
    let createdAt: Date
    let read: Bool

    var message: String {
        switch type {
        case .like: return "le dio like a tu logro"
        case .comment: return "comentó tu logro"
        case .challengeJoin: return "se unió a tu reto"
        case .challengePass: return "te pasó en el ranking"
        case .follow: return "empezó a seguirte"
        }
    }

    var detail: String {
        switch type {
        case .comment: return "“\(preview)”"
        case .like, .challengeJoin: return preview
        case .challengePass: return "\(preview). Haz tu check-in para alcanzarlo."
        case .follow: return "Toca para ver su perfil."
        }
    }
}

/// IDs fijos: si alguien quita el like o deja de seguir, sabemos qué notificación borrar.
enum NotificationIds {
    static func like(_ postId: String, _ fromUid: String) -> String { "like-\(postId)-\(fromUid)" }
    static func comment(_ commentId: String) -> String { "comment-\(commentId)" }
    static func follow(_ fromUid: String) -> String { "follow-\(fromUid)" }
    static func challengeJoin(_ challengeId: String, _ fromUid: String) -> String { "cjoin-\(challengeId)-\(fromUid)" }
    static func challengePass(_ challengeId: String, _ fromUid: String) -> String { "cpass-\(challengeId)-\(fromUid)" }
}

enum Notifications {
    static func ref(_ toUid: String, _ id: String) -> DocumentReference {
        Db.userCol(toUid, "notifications").document(id)
    }

    static func build(_ type: NotificationType, _ actor: Actor, postId: String = "", challengeId: String = "", preview: String = "") -> Fields {
        [
            "type": type.rawValue,
            "fromUid": actor.uid,
            "fromName": String(actor.name.prefix(60)),
            "fromPhotoURL": actor.photoURL,
            "postId": postId,
            "challengeId": challengeId,
            "preview": String(preview.trimmingCharacters(in: .whitespacesAndNewlines).prefix(120)),
            "createdAt": FieldValue.serverTimestamp(),
            "read": false,
        ]
    }

    static func map(_ id: String, _ d: Fields) -> AppNotification {
        AppNotification(
            id: id,
            type: NotificationType(rawValue: d.str("type")) ?? .follow,
            fromUid: d.str("fromUid"),
            fromName: d.str("fromName", "Alguien"),
            fromPhotoURL: d.str("fromPhotoURL"),
            postId: d.str("postId"),
            challengeId: d.str("challengeId"),
            preview: d.str("preview"),
            createdAt: d.date("createdAt") ?? Date(),
            read: d.bool("read")
        )
    }

    static func markRead(_ uid: String, _ ids: [String]) async throws {
        guard !ids.isEmpty else { return }
        let batch = Db.firestore.batch()
        ids.forEach { batch.updateData(["read": true], forDocument: ref(uid, $0)) }
        try await batch.commit()
    }
}
