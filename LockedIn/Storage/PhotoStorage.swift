import UIKit
import FirebaseStorage

/// Fotos de logros en Firebase Storage, bajo `posts/{uid}/{postId}.jpg` (ver storage.rules).
enum PhotoStorage {
    private static func path(_ uid: String, _ postId: String) -> String { "posts/\(uid)/\(postId).jpg" }

    static func uploadPostImage(uid: String, postId: String, jpeg: Data) async throws -> String {
        let ref = Db.storage.reference().child(path(uid, postId))
        let meta = StorageMetadata()
        meta.contentType = "image/jpeg"
        _ = try await ref.putDataAsync(jpeg, metadata: meta)
        return try await ref.downloadURL().absoluteString
    }

    static func deletePostImage(uid: String, postId: String) async {
        try? await Db.storage.reference().child(path(uid, postId)).delete()
    }

    /// Reduce la foto a 1600 px como máximo y la comprime a JPEG 70
    /// (redibujar con UIGraphicsImageRenderer también corrige la orientación de la cámara).
    static func compress(_ data: Data, maxSide: CGFloat = 1600) throws -> Data {
        guard let image = UIImage(data: data) else { throw AppError("No se pudo leer la imagen.") }
        let scale = min(1, maxSide / max(image.size.width, image.size.height))
        let size = CGSize(width: (image.size.width * scale).rounded(), height: (image.size.height * scale).rounded())
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        let resized = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
        guard let jpeg = resized.jpegData(compressionQuality: 0.7) else { throw AppError("No se pudo comprimir la imagen.") }
        return jpeg
    }
}
