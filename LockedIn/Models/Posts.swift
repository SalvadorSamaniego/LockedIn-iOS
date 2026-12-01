import Foundation
import FirebaseAuth
import FirebaseFirestore

enum Visibility: String, CaseIterable, Identifiable {
    case publico = "Público"
    case amigos = "Amigos"
    case soloYo = "Solo yo"

    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .publico: return "globe"
        case .amigos: return "person.2"
        case .soloYo: return "lock"
        }
    }
    var sub: String {
        switch self {
        case .publico: return "Toda la comunidad"
        case .amigos: return "Solo quienes me siguen"
        case .soloYo: return "Privado"
        }
    }
}

struct FeedPost: Identifiable, Equatable {
    let id: String
    let user: String
    let photoURL: String
    let eje: String
    let authorUid: String
    let createdAt: Date
    let stat: String
    let text: String
    let imageUrl: String
    let likes: Int
    let comments: Int
    /// ID de comunidad, o "" si no se publicó en una.
    let comunidad: String

    var axis: Axis { Axis.of(eje) }
}

func mapPost(_ id: String, _ d: Fields) -> FeedPost {
    FeedPost(
        id: id,
        user: d.str("authorName", "Usuario"),
        photoURL: d.str("authorPhotoURL"),
        eje: d.str("eje", "Mental"),
        authorUid: d.str("authorUid"),
        createdAt: d.date("createdAt") ?? Date(),
        stat: d.str("stat") == "Con imagen" ? "" : d.str("stat"),
        text: d.str("text"),
        imageUrl: d.str("imageUrl"),
        likes: d.int("likes"),
        comments: d.int("comments"),
        comunidad: d.str("comunidad")
    )
}

func postFrom(_ doc: DocumentSnapshot) -> FeedPost { mapPost(doc.documentID, doc.fields) }

struct Comment: Identifiable {
    let id: String
    let text: String
    let authorUid: String
    let authorName: String
    let authorPhotoURL: String
    let createdAt: Date
}

func commentFrom(_ doc: DocumentSnapshot) -> Comment {
    let d = doc.fields
    return Comment(
        id: doc.documentID, text: d.str("text"), authorUid: d.str("authorUid"),
        authorName: d.str("authorName", "Usuario"), authorPhotoURL: d.str("authorPhotoURL"),
        createdAt: d.date("createdAt") ?? Date()
    )
}

struct NewPost {
    var text: String
    var eje: Axis
    var visibility: Visibility
    var stat: String = ""
    var retoIncluido = false
    /// JPEG ya comprimido.
    var image: Data?
    var comunidad: String = ""
}

enum Posts {
    // Cada consulta debe coincidir con firestore.rules: las reglas no filtran, rechazan la consulta completa.
    static func publicQuery() -> Query { Db.posts().whereField("visibility", isEqualTo: Visibility.publico.rawValue) }
    static func byAuthor(_ uid: String) -> Query { Db.posts().whereField("authorUid", isEqualTo: uid) }
    static func byAuthor(_ uid: String, _ visibility: Visibility) -> Query {
        byAuthor(uid).whereField("visibility", isEqualTo: visibility.rawValue)
    }
    static func byCommunity(_ id: String) -> Query {
        Db.posts().whereField("comunidad", isEqualTo: id).whereField("visibility", isEqualTo: Visibility.publico.rawValue)
    }
    static func comments(_ postId: String) -> Query {
        Db.posts().document(postId).collection("comments").order(by: "createdAt")
    }

    @discardableResult
    static func publish(user: User, post: NewPost) async throws -> String {
        let postRef = Db.posts().document()
        let userRef = Db.user(user.uid)
        let rewardRef = Db.userCol(user.uid, "pointEvents").document("post-\(postRef.documentID)")

        var imageUrl = ""
        if let image = post.image {
            do {
                imageUrl = try await PhotoStorage.uploadPostImage(uid: user.uid, postId: postRef.documentID, jpeg: image)
            } catch {
                throw AppError("La foto no se pudo subir. Puedes quitarla y publicar solo el texto, o revisar que Firebase Storage esté activo.")
            }
        }

        let _: Bool = try await Db.transaction { tx in
            let snap = try tx.getDocument(userRef)
            guard snap.exists, let data = snap.data() else { throw AppError("No encontramos el perfil de usuario.") }
            var name = data.str("nombre")
            if name.isEmpty { name = user.displayName ?? "" }
            if name.isEmpty { name = user.email?.components(separatedBy: "@").first ?? "" }
            if name.isEmpty { name = "Usuario" }
            tx.setData([
                "text": post.text.trimmingCharacters(in: .whitespacesAndNewlines),
                "eje": post.eje.label,
                "authorUid": user.uid,
                "authorName": name,
                "authorEmail": user.email ?? NSNull(),
                "authorPhotoURL": data.str("photoURL"),
                "createdAt": FieldValue.serverTimestamp(),
                "likes": 0,
                "comments": 0,
                "visibility": post.visibility.rawValue,
                "stat": post.stat,
                "imageUrl": imageUrl,
                "retoIncluido": post.retoIncluido,
                "comunidad": post.visibility == .publico ? post.comunidad : "",
            ], forDocument: postRef)
            tx.updateData(Users.postRewardUpdate(data), forDocument: userRef)
            tx.setData([
                "puntos": 10, "motivo": "publicar-logro", "postId": postRef.documentID, "createdAt": FieldValue.serverTimestamp(),
            ], forDocument: rewardRef)
            return true
        }
        return postRef.documentID
    }

    /// Like / quitar like con su notificación. Devuelve true si quedó con like.
    @discardableResult
    static func toggleLike(postId: String, actor: Actor) async throws -> Bool {
        let postRef = Db.posts().document(postId)
        let likeRef = postRef.collection("likes").document(actor.uid)
        return try await Db.transaction { tx -> Bool in
            let post = try tx.getDocument(postRef)
            let like = try tx.getDocument(likeRef)
            guard post.exists, let data = post.data() else { throw AppError("La publicación ya no existe.") }
            let count = data.int("likes")
            let author = data.str("authorUid")
            let notify = !author.isEmpty && author != actor.uid
            if like.exists {
                tx.deleteDocument(likeRef)
                tx.updateData(["likes": max(0, count - 1)], forDocument: postRef)
                if notify { tx.deleteDocument(Notifications.ref(author, NotificationIds.like(postId, actor.uid))) }
                return false
            }
            tx.setData(["uid": actor.uid, "createdAt": FieldValue.serverTimestamp()], forDocument: likeRef)
            tx.updateData(["likes": count + 1], forDocument: postRef)
            if notify {
                tx.setData(
                    Notifications.build(.like, actor, postId: postId, preview: data.str("text")),
                    forDocument: Notifications.ref(author, NotificationIds.like(postId, actor.uid))
                )
            }
            return true
        }
    }

    /// Qué posts de la lista tienen mi like.
    static func likedIds(uid: String, postIds: [String]) async -> Set<String> {
        await withTaskGroup(of: String?.self) { group in
            for id in postIds {
                group.addTask {
                    let snap = try? await Db.posts().document(id).collection("likes").document(uid).getDocument()
                    return snap?.exists == true ? id : nil
                }
            }
            var out = Set<String>()
            for await id in group { if let id { out.insert(id) } }
            return out
        }
    }

    static func addComment(postId: String, actor: Actor, text: String) async throws {
        let body = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty else { throw AppError("Escribe un comentario.") }
        let postRef = Db.posts().document(postId)
        let commentRef = postRef.collection("comments").document()
        let post = try await postRef.getDocument()
        guard post.exists else { throw AppError("La publicación ya no existe.") }
        let author = post.get("authorUid") as? String ?? ""
        let batch = Db.firestore.batch()
        batch.setData([
            "text": String(body.prefix(500)),
            "authorUid": actor.uid,
            "authorName": actor.name,
            "authorPhotoURL": actor.photoURL,
            "createdAt": FieldValue.serverTimestamp(),
        ], forDocument: commentRef)
        batch.updateData(["comments": FieldValue.increment(Int64(1))], forDocument: postRef)
        if !author.isEmpty && author != actor.uid {
            batch.setData(
                Notifications.build(.comment, actor, postId: postId, preview: body),
                forDocument: Notifications.ref(author, NotificationIds.comment(commentRef.documentID))
            )
        }
        try await batch.commit()
    }

    static func deleteComment(postId: String, commentId: String, myUid: String) async throws {
        let postRef = Db.posts().document(postId)
        let author = try await postRef.getDocument().get("authorUid") as? String ?? ""
        let batch = Db.firestore.batch()
        batch.deleteDocument(postRef.collection("comments").document(commentId))
        batch.updateData(["comments": FieldValue.increment(Int64(-1))], forDocument: postRef)
        if !author.isEmpty && author != myUid {
            batch.deleteDocument(Notifications.ref(author, NotificationIds.comment(commentId)))
        }
        try await batch.commit()
    }
}
