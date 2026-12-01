import Foundation
import FirebaseFirestore

/// Base de los handlers que muestran publicaciones: likes con toggle optimista (antes useLikedPosts).
@MainActor
class PostsHandler: ObservableObject {
    @Published var liked: Set<String> = []
    let listeners = Listeners()
    private var lastKey = ""

    func refreshLikes(_ posts: [FeedPost]) {
        guard let uid = Session.shared.uid else { return }
        let key = posts.map(\.id).joined(separator: ",")
        guard key != lastKey, !key.isEmpty else { return }
        lastKey = key
        Task {
            let ids = await Posts.likedIds(uid: uid, postIds: posts.map(\.id))
            self.liked = ids
        }
    }

    func toggleLike(_ post: FeedPost) {
        guard let actor = Session.shared.actor else { return }
        let was = liked.contains(post.id)
        if was { liked.remove(post.id) } else { liked.insert(post.id) }
        Task {
            do {
                try await Posts.toggleLike(postId: post.id, actor: actor)
            } catch {
                if was { self.liked.insert(post.id) } else { self.liked.remove(post.id) }
                Alerts.show("No se pudo actualizar el like", "Inténtalo de nuevo.")
            }
        }
    }
}

/// Seguir / dejar de seguir con aviso si falla.
@MainActor
func toggleFollow(_ targetUid: String, done: (() -> Void)? = nil) {
    let session = Session.shared
    guard let actor = session.actor else { return }
    let isFollowing = session.following.contains(targetUid)
    Task {
        do {
            try await Users.toggleFollow(actor: actor, targetUid: targetUid, isFollowing: isFollowing)
        } catch {
            Alerts.show("No se pudo seguir", "Inténtalo de nuevo.")
        }
        done?()
    }
}

/// Menús "⋯" para publicaciones, comentarios y perfiles: reportar, bloquear y borrar lo mío (antes useModeration).
@MainActor
final class ModerationController: ObservableObject {
    @Published var menu: SheetMenu?

    private func notify(_ title: String, _ message: String) {
        Alerts.show(title, message)
    }

    private func askReason(_ type: ReportType, _ target: Target, preview: String = "", postId: String = "", commentId: String = "") {
        menu = SheetMenu(
            title: "¿Por qué lo reportas?",
            message: "Tu reporte es anónimo para la otra persona.",
            options: reportReasons.map { reason in
                SheetMenu.Option(label: reason) { [weak self] in
                    guard let uid = Session.shared.uid else { return }
                    Task {
                        do {
                            try await Moderation.report(reporterUid: uid, type: type, targetUid: target.uid, reason: reason, preview: preview, postId: postId, commentId: commentId)
                            self?.notify("Gracias por avisarnos", "Revisaremos el reporte. Si no quieres ver más a \(target.nombre), también puedes bloquearle.")
                        } catch {
                            self?.notify("No se pudo enviar", "Revisa tu conexión e inténtalo de nuevo.")
                        }
                    }
                }
            }
        )
    }

    private func confirmBlock(_ target: Target) {
        Alerts.confirm(
            "Bloquear a \(target.nombre)",
            "No verás su contenido, dejarán de seguirse y no podrá comentarte, seguirte ni enviarte avisos.",
            "Bloquear"
        ) { [weak self] in
            guard let uid = Session.shared.uid else { return }
            Task {
                do {
                    try await Moderation.block(myUid: uid, target: target)
                    self?.notify("Bloqueo hecho", "\(target.nombre) ya no aparecerá en tu Locked In. Puedes desbloquearle en Ajustes.")
                } catch {
                    self?.notify("No se pudo bloquear", "Revisa tu conexión e inténtalo de nuevo.")
                }
            }
        }
    }

    func unblock(_ target: Target) {
        guard let uid = Session.shared.uid else { return }
        Task {
            do { try await Moderation.unblock(myUid: uid, targetUid: target.uid) } catch { notify("No se pudo desbloquear", "Inténtalo de nuevo.") }
        }
    }

    func openPostMenu(_ post: FeedPost, onDeleted: (() -> Void)? = nil) {
        guard let uid = Session.shared.uid else { return }
        if post.authorUid == uid {
            menu = SheetMenu(title: "Tu publicación", options: [
                SheetMenu.Option(label: "Eliminar publicación", destructive: true) {
                    Alerts.confirm("Eliminar publicación", "Se borrará para siempre, con sus likes y comentarios.", "Eliminar") {
                        Task {
                            do {
                                try await Moderation.deleteMyPost(myUid: uid, postId: post.id, hasImage: !post.imageUrl.isEmpty)
                                onDeleted?()
                            } catch {
                                Alerts.show("No se pudo eliminar", "Revisa tu conexión e inténtalo de nuevo.")
                            }
                        }
                    }
                },
            ])
            return
        }
        let target = Target(uid: post.authorUid, nombre: post.user)
        menu = SheetMenu(title: "Publicación de \(post.user)", options: [
            SheetMenu.Option(label: "Reportar publicación", destructive: true) { [weak self] in self?.askReason(.post, target, preview: post.text, postId: post.id) },
            SheetMenu.Option(label: "Bloquear a \(post.user)", destructive: true) { [weak self] in self?.confirmBlock(target) },
        ])
    }

    func openCommentMenu(_ comment: Comment, postId: String, onDelete: @escaping () -> Void) {
        guard let uid = Session.shared.uid else { return }
        if comment.authorUid == uid {
            menu = SheetMenu(title: "Tu comentario", options: [
                SheetMenu.Option(label: "Eliminar comentario", destructive: true) {
                    Alerts.confirm("Eliminar comentario", "¿Seguro que quieres eliminarlo?", "Eliminar", onDelete)
                },
            ])
            return
        }
        let target = Target(uid: comment.authorUid, nombre: comment.authorName)
        menu = SheetMenu(title: "Comentario de \(comment.authorName)", options: [
            SheetMenu.Option(label: "Reportar comentario", destructive: true) { [weak self] in
                self?.askReason(.comment, target, preview: comment.text, postId: postId, commentId: comment.id)
            },
            SheetMenu.Option(label: "Bloquear a \(comment.authorName)", destructive: true) { [weak self] in self?.confirmBlock(target) },
        ])
    }

    func openUserMenu(_ target: Target) {
        let session = Session.shared
        guard let uid = session.uid, target.uid != uid else { return }
        let isBlocked = session.blocked.contains(target.uid)
        menu = SheetMenu(title: target.nombre, options: [
            SheetMenu.Option(label: "Reportar perfil", destructive: true) { [weak self] in self?.askReason(.user, target) },
            isBlocked
                ? SheetMenu.Option(label: "Desbloquear a \(target.nombre)") { [weak self] in self?.unblock(target) }
                : SheetMenu.Option(label: "Bloquear a \(target.nombre)", destructive: true) { [weak self] in self?.confirmBlock(target) },
        ])
    }
}
