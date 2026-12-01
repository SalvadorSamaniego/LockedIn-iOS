import Foundation
import FirebaseFirestore

/// Personas: ranking de los 100 perfiles con más puntos; la búsqueda filtra sobre esa lista.
@MainActor
final class PeopleHandler: ObservableObject {
    @Published private(set) var people: [PublicProfile]?
    @Published var search = ""
    @Published private(set) var busyUid: String?
    private let listeners = Listeners()

    init() {
        listeners.watch(Db.profiles().order(by: "puntos", descending: true).limit(to: 100)) { [weak self] snap, _ in
            self?.people = snap?.documents.map { mapPublicProfile($0.documentID, $0.data(with: .estimate)) } ?? []
        }
    }

    func visible(blocked: [String]) -> [PublicProfile] {
        let term = normalizeSearch(search)
        let list = (people ?? []).filter { !blocked.contains($0.uid) }
        return term.isEmpty ? list : list.filter { normalizeSearch($0.nombre).contains(term) }
    }

    func follow(_ uid: String) {
        guard busyUid == nil else { return }
        busyUid = uid
        toggleFollow(uid) { [weak self] in self?.busyUid = nil }
    }
}

/// Perfil público de otra persona.
@MainActor
final class UserProfileHandler: PostsHandler {
    let uid: String
    @Published private(set) var profile: PublicProfile?
    @Published private(set) var missing = false
    @Published private(set) var followers = 0
    @Published private(set) var busyFollow = false
    @Published private var publicPosts: [FeedPost] = []
    @Published private var friendPosts: [FeedPost] = []
    private let friendListeners = Listeners()
    private var watchingFriends = false

    init(uid: String) {
        self.uid = uid
        super.init()
        listeners.watch(Db.profiles().document(uid)) { [weak self] snap, error in
            guard let self else { return }
            if let snap, snap.exists { self.profile = mapPublicProfile(snap.documentID, snap.fields); self.missing = false } else { self.missing = true }
            if error != nil { self.missing = true }
        }
        listeners.watch(Db.userCol(uid, "followers")) { [weak self] snap, _ in self?.followers = snap?.count ?? 0 }
        // Posts públicos siempre; los de "Amigos" solo si lo sigo (así lo exigen las reglas).
        listeners.watch(Posts.byAuthor(uid, .publico)) { [weak self] snap, _ in
            self?.publicPosts = snap?.documents.map(postFrom) ?? []
        }
    }

    func updateFollowing(_ isFollowing: Bool) {
        guard isFollowing != watchingFriends else { return }
        watchingFriends = isFollowing
        friendListeners.removeAll()
        friendPosts = []
        if isFollowing {
            friendListeners.watch(Posts.byAuthor(uid, .amigos)) { [weak self] snap, _ in
                self?.friendPosts = snap?.documents.map(postFrom) ?? []
            }
        }
    }

    func posts(isFollowing: Bool) -> [FeedPost] {
        (publicPosts + (isFollowing ? friendPosts : [])).sorted { $0.createdAt > $1.createdAt }
    }

    func follow() {
        guard !busyFollow else { return }
        busyFollow = true
        toggleFollow(uid) { [weak self] in self?.busyFollow = false }
    }
}
