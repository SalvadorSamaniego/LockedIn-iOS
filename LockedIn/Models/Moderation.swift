import Foundation
import FirebaseAuth
import FirebaseFirestore

enum ReportType: String { case post, comment, user }

let reportReasons = [
    "Spam o publicidad",
    "Acoso o lenguaje de odio",
    "Contenido sexual o violento",
    "Autolesión o peligro",
    "Información falsa",
    "Suplantación de identidad",
    "Otro",
]

struct Target: Identifiable, Hashable {
    var id: String { uid }
    let uid: String
    let nombre: String
}

enum Moderation {
    /// Guarda un reporte en `reports/`. Se revisa desde la consola de Firebase.
    static func report(reporterUid: String, type: ReportType, targetUid: String, reason: String, preview: String = "", postId: String = "", commentId: String = "") async throws {
        _ = try await Db.reports().addDocument(data: [
            "type": type.rawValue,
            "targetUid": targetUid,
            "postId": postId,
            "commentId": commentId,
            "reason": String(reason.prefix(60)),
            "preview": String(preview.prefix(300)),
            "reporterUid": reporterUid,
            "status": "pendiente",
            "createdAt": FieldValue.serverTimestamp(),
        ])
    }

    /// Bloquear: corta el seguimiento en ambos sentidos que me corresponden y guarda el bloqueo.
    static func block(myUid: String, target: Target) async throws {
        let batch = Db.firestore.batch()
        batch.setData(["uid": target.uid, "nombre": String(target.nombre.prefix(60)), "createdAt": FieldValue.serverTimestamp()],
                      forDocument: Db.userCol(myUid, "blocked").document(target.uid))
        batch.deleteDocument(Db.userCol(myUid, "following").document(target.uid))
        batch.deleteDocument(Db.userCol(target.uid, "followers").document(myUid))
        // Deja de seguirme: así ya no ve mis publicaciones para amigos.
        batch.deleteDocument(Db.userCol(myUid, "followers").document(target.uid))
        try await batch.commit()
    }

    static func unblock(myUid: String, targetUid: String) async throws {
        try await Db.userCol(myUid, "blocked").document(targetUid).delete()
    }

    /// Borra una publicación mía y su foto, si tiene.
    static func deleteMyPost(myUid: String, postId: String, hasImage: Bool) async throws {
        try await Db.posts().document(postId).delete()
        if hasImage { await PhotoStorage.deletePostImage(uid: myUid, postId: postId) }
    }
}

enum Account {
    private static func deleteInBatches(_ docs: [DocumentSnapshot]) async throws {
        for start in stride(from: 0, to: docs.count, by: 400) {
            let batch = Db.firestore.batch()
            docs[start..<min(start + 400, docs.count)].forEach { batch.deleteDocument($0.reference) }
            try await batch.commit()
        }
    }

    /// Elimina la cuenta y sus datos. Pide la contraseña porque Firebase exige un inicio de sesión reciente.
    static func delete(password: String) async throws {
        guard let user = Db.auth.currentUser, let email = user.email else { throw AppError("No hay sesión iniciada.") }
        _ = try await user.reauthenticate(with: EmailAuthProvider.credential(withEmail: email, password: password))
        let uid = user.uid

        // 1. Salir de los retos compartidos.
        for doc in try await Db.userCol(uid, "challenges").getDocuments().documents {
            let mine = mapMyChallenge(doc.documentID, doc.data())
            try? await Challenges.leave(uid: uid, id: mine.id, shared: mine.shared)
        }
        // 2. Mis publicaciones y sus fotos.
        for post in try await Db.posts().whereField("authorUid", isEqualTo: uid).getDocuments().documents {
            try await Moderation.deleteMyPost(myUid: uid, postId: post.documentID, hasImage: !(post.get("imageUrl") as? String ?? "").isEmpty)
        }
        // 3. A quién sigo (y mi lugar en sus seguidores) y quién me sigue.
        for f in try await Db.userCol(uid, "following").getDocuments().documents {
            let batch = Db.firestore.batch()
            batch.deleteDocument(f.reference)
            batch.deleteDocument(Db.userCol(f.documentID, "followers").document(uid))
            try await batch.commit()
        }
        try await deleteInBatches(try await Db.userCol(uid, "followers").getDocuments().documents)
        // 4. Perfil público y privado, y las subcolecciones.
        try await Db.profiles().document(uid).delete()
        try await Db.user(uid).delete()
        for name in ["goals", "challenges", "notifications", "blocked", "axisEntries", "pointEvents"] {
            try await deleteInBatches(try await Db.userCol(uid, name).getDocuments().documents)
        }
        // 5. Por último, el usuario de Firebase Auth (cierra la sesión).
        try await user.delete()
    }
}
