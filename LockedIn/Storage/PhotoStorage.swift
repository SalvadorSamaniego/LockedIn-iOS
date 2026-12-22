import UIKit

/// Fotos de logros en Appwrite Storage (bucket `fotos`). El archivo se llama como el post.
enum PhotoStorage {
    private static func filePath(_ postId: String) -> String { "/storage/buckets/\(AppwriteConfig.bucket)/files/\(encodePath(postId))" }

    static func uploadPostImage(uid: String, postId: String, jpeg: Data) async throws -> String {
        try await Http.upload(
            bucket: AppwriteConfig.bucket, fileId: postId, name: "\(postId).jpg", data: jpeg, mime: "image/jpeg",
            permissions: [Perm.read(Perm.any), Perm.update(Perm.user(uid)), Perm.delete(Perm.user(uid))]
        )
        return "\(AppwriteConfig.endpoint)\(filePath(postId))/view?project=\(AppwriteConfig.project)"
    }

    static func deletePostImage(uid: String, postId: String) async {
        _ = try? await Http.delete(filePath(postId))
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
