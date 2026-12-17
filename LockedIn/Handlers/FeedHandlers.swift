import Foundation
import FirebaseFirestore

enum FeedMode: String, CaseIterable { case inicio = "Inicio", siguiendo = "Siguiendo", descubrir = "Descubrir" }

struct DailyChallenge { let title: String; let detail: String }

/// El reto del día sale del eje más bajo entre los que la persona eligió enfocar.
func dailyAxisFor(_ profile: UserProfile?) -> Axis {
    let focus = Axis.allCases.filter { profile?.ejesFoco.contains($0.label) == true }
    let pool = focus.isEmpty ? Axis.allCases : focus
    return pool.min { (profile?.pct($0) ?? 0) < (profile?.pct($1) ?? 0) } ?? .mental
}

let dailyChallenges: [Axis: DailyChallenge] = [
    .fisico: DailyChallenge(title: "Activa tu cuerpo", detail: "Haz 20 minutos de movimiento hoy."),
    .mental: DailyChallenge(title: "Entrena tu enfoque", detail: "Reserva 25 minutos sin distracciones."),
    .social: DailyChallenge(title: "Conecta con alguien", detail: "Ten una conversación presente y sin prisa."),
    .profesional: DailyChallenge(title: "Da un paso profesional", detail: "Avanza 30 minutos en una tarea importante."),
    .financiero: DailyChallenge(title: "Cuida tu futuro", detail: "Registra un gasto o aparta un ahorro."),
    .espiritual: DailyChallenge(title: "Haz espacio para ti", detail: "Tómate 10 minutos para respirar y reflexionar."),
]

/// Inicio: feed combinado, reto del día y anillos de los 6 ejes.
@MainActor
final class HomeHandler: PostsHandler {
    @Published var mode: FeedMode = .inicio
    @Published private(set) var loading = true
    @Published private(set) var error = ""
    @Published private(set) var savingDaily = false
    @Published private var publicPosts: [FeedPost] = []
    @Published private var minePosts: [FeedPost] = []
    @Published private var friendPosts: [String: [FeedPost]] = [:]
    private let friendListeners = Listeners()
    private var watchedFriends: [String] = []

    var posts: [FeedPost] {
        var byId: [String: FeedPost] = [:]
        (publicPosts + minePosts + friendPosts.values.flatMap { $0 }).forEach { byId[$0.id] = $0 }
        return byId.values.sorted { $0.createdAt > $1.createdAt }
    }

    /// El feed junta posts públicos, mis posts (cualquier visibilidad) y los "Amigos" de quienes sigo.
    /// Cada consulta debe coincidir con firestore.rules: las reglas rechazan la consulta completa.
    func start() {
        guard let uid = Session.shared.uid, watchedFriends.isEmpty, publicPosts.isEmpty else { return }
        listeners.watch(Posts.publicQuery()) { [weak self] snap, error in
            guard let self else { return }
            if error != nil {
                self.error = "No se pudo cargar el feed. Revisa la conexión y las reglas de Firestore."
            } else {
                self.publicPosts = snap?.documents.map(postFrom) ?? []
                self.error = ""
            }
            self.loading = false
            self.refreshLikes(self.posts)
        }
        listeners.watch(Posts.byAuthor(uid)) { [weak self] snap, _ in
            self?.minePosts = snap?.documents.map(postFrom) ?? []
            if let self { self.refreshLikes(self.posts) }
        }
        updateFriends(Session.shared.following)
    }

    func updateFriends(_ following: [String]) {
        guard following != watchedFriends else { return }
        watchedFriends = following
        friendListeners.removeAll()
        friendPosts = [:]
        for friend in following {
            friendListeners.watch(Posts.byAuthor(friend, .amigos)) { [weak self] snap, _ in
                self?.friendPosts[friend] = snap?.documents.map(postFrom) ?? []
                if let self { self.refreshLikes(self.posts) }
            }
        }
    }

    func visible(myUid: String?, following: [String], blocked: [String]) -> [FeedPost] {
        let all = posts.filter { !blocked.contains($0.authorUid) }
        switch mode {
        case .siguiendo: return all.filter { following.contains($0.authorUid) || $0.authorUid == myUid }
        case .descubrir:
            return all.filter { !following.contains($0.authorUid) && $0.authorUid != myUid }
                .sorted { ($0.likes + $0.comments) > ($1.likes + $1.comments) }
        case .inicio: return all
        }
    }

    /// El reto del día sale del eje más bajo entre los que la persona eligió enfocar.
    func dailyAxis(_ profile: UserProfile?) -> Axis { dailyAxisFor(profile) }

    func completeDaily() {
        let session = Session.shared
        guard let uid = session.uid, session.profile?.retoDelDia != dayKey(), !savingDaily else { return }
        let axis = dailyAxis(session.profile)
        savingDaily = true
        Task {
            do {
                try await Users.recordAxisProgress(uid: uid, axis: axis, description: "Reto del día: \(dailyChallenges[axis]!.title)", dailyChallenge: true)
            } catch {
                Alerts.show("No se pudo guardar", error.localizedDescription)
            }
            savingDaily = false
        }
    }
}

/// Detalle de un logro con sus comentarios.
@MainActor
final class PostDetailHandler: ObservableObject {
    let postId: String
    @Published private(set) var post: FeedPost?
    @Published private(set) var missing = false
    @Published private(set) var liked = false
    @Published private(set) var comments: [Comment] = []
    @Published var text = ""
    @Published private(set) var sending = false
    private let listeners = Listeners()

    init(postId: String) {
        self.postId = postId
        listeners.watch(Db.posts().document(postId)) { [weak self] snap, error in
            guard let self else { return }
            if error != nil || snap?.exists != true { self.missing = true } else if let snap { self.post = postFrom(snap) }
        }
        listeners.watch(Posts.comments(postId)) { [weak self] snap, _ in
            self?.comments = snap?.documents.map(commentFrom) ?? []
        }
        if let uid = Session.shared.uid {
            Task {
                let ids = await Posts.likedIds(uid: uid, postIds: [postId])
                self.liked = ids.contains(postId)
            }
        }
    }

    func send() {
        guard let actor = Session.shared.actor, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, !sending else { return }
        sending = true
        Task {
            do {
                try await Posts.addComment(postId: postId, actor: actor, text: text)
                text = ""
            } catch {
                Alerts.show("No se pudo comentar", FirebaseErrors.isPermissionDenied(error) ? "No puedes comentar en esta publicación." : error.localizedDescription)
            }
            sending = false
        }
    }

    func deleteComment(_ id: String) {
        guard let uid = Session.shared.uid else { return }
        Task {
            do { try await Posts.deleteComment(postId: postId, commentId: id, myUid: uid) } catch { Alerts.show("No se pudo eliminar") }
        }
    }

    func toggleLike() {
        guard let actor = Session.shared.actor, post != nil else { return }
        liked.toggle()
        Task {
            do { try await Posts.toggleLike(postId: postId, actor: actor) } catch { liked.toggle() }
        }
    }
}
