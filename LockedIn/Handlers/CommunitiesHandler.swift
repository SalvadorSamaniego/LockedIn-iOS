import Foundation
import FirebaseFirestore

/// Comunidades: mis comunidades, descubrir y el conteo de miembros.
@MainActor
final class CommunitiesHandler: ObservableObject {
    @Published var search = ""
    @Published var axis: Axis?
    @Published private(set) var busyId: String?
    @Published private var counts: [String: Int]?
    /// Mi membresía cuando se contó (la copia pública tarda en actualizarse).
    private var countedMembership: [String] = []

    init() {
        Task {
            if let counts = try? await Communities.memberCounts() {
                self.countedMembership = Session.shared.profile?.comunidades ?? []
                self.counts = counts
            }
        }
    }

    /// Miembros reales, ajustados con mis propios cambios desde que se contaron.
    func members(_ id: String, mine: [String]) -> Int? {
        guard let count = counts?[id] else { return nil }
        let before = countedMembership.contains(id) ? 1 : 0
        let now = mine.contains(id) ? 1 : 0
        return max(0, count - before + now)
    }

    func matches(_ c: Community) -> Bool {
        let q = normalizeSearch(search)
        let text = normalizeSearch("\(c.name) \(c.hashtag) \(c.description) \(c.axis.label)")
        return (q.isEmpty || text.contains(q)) && (axis == nil || c.axis == axis)
    }

    func joined(_ mine: [String]) -> [Community] { communities.filter { mine.contains($0.id) } }

    /// Descubrir: las que no sigo, las más grandes primero.
    func discover(_ mine: [String]) -> [Community] {
        communities.filter { !mine.contains($0.id) && matches($0) }
            .sorted { (members($0.id, mine: mine) ?? 0) > (members($1.id, mine: mine) ?? 0) }
    }

    func toggleJoin(_ c: Community) {
        guard let uid = Session.shared.uid, busyId == nil else { return }
        let isMember = Session.shared.profile?.comunidades.contains(c.id) == true
        busyId = c.id
        Task {
            do { try await Users.toggleCommunity(uid: uid, communityId: c.id, isMember: isMember) } catch {
                Alerts.show("No se pudo actualizar", "Revisa tu conexión e inténtalo de nuevo.")
            }
            busyId = nil
        }
    }
}

/// Feed de una comunidad.
@MainActor
final class CommunityFeedHandler: PostsHandler {
    @Published private(set) var posts: [FeedPost]?

    init(communityId: String) {
        super.init()
        listeners.watch(Posts.byCommunity(communityId)) { [weak self] snap, _ in
            guard let self else { return }
            let list = (snap?.documents.map(postFrom) ?? []).sorted { $0.createdAt > $1.createdAt }
            self.posts = list
            self.refreshLikes(list)
        }
    }
}
