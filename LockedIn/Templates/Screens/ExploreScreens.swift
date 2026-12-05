import SwiftUI

// MARK: - Explorar

struct ExploreScreen: View {
    @EnvironmentObject var router: Router
    @StateObject var communitiesVM = CommunitiesHandler()
    @StateObject var peopleVM = PeopleHandler()
    @StateObject var challengesVM = ChallengesHandler()

    var body: some View {
        VStack(spacing: 0) {
            Text("Explorar").font(.display(22)).foregroundStyle(C.text)
                .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16).padding(.top, 10)
            Group {
                switch router.explore {
                case .comunidades: SearchBox(text: $communitiesVM.search, placeholder: "Buscar comunidades o hashtags")
                case .personas: SearchBox(text: $peopleVM.search, placeholder: "Buscar personas por nombre")
                case .trending: EmptyView()
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 10)
            UnderlineTabs(options: ExploreSegment.allCases, selection: $router.explore) { $0.rawValue }

            switch router.explore {
            case .comunidades: CommunitiesTab(vm: communitiesVM)
            case .personas: PeopleTab(vm: peopleVM)
            case .trending: TrendingTab(vm: challengesVM)
            }
        }
        .background(C.bg)
        .sheet(item: $challengesVM.achievement) { AchievementShareView(achievement: $0) }
    }
}

private struct CommunitiesTab: View {
    @EnvironmentObject var session: Session
    @EnvironmentObject var router: Router
    @ObservedObject var vm: CommunitiesHandler

    var body: some View {
        let mine = session.profile?.comunidades ?? []
        let joined = vm.joined(mine).filter(vm.matches)
        let discover = vm.discover(mine)
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                ScreenTitle(eyebrow: "Comunidades", title: "Crece en comunidad")
                VStack(alignment: .leading, spacing: 10) {
                    SectionTitle("Explorar por eje", subtitle: "Filtra tu feed")
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            Chip(label: "Todos", selected: vm.axis == nil) { vm.axis = nil }
                            ForEach(Axis.allCases) { a in
                                Chip(label: a.label, symbol: a.symbol, symbolColor: a.color, selected: vm.axis == a) { vm.axis = vm.axis == a ? nil : a }
                            }
                        }
                    }
                }
                if !joined.isEmpty {
                    SectionTitle("Mis comunidades", subtitle: "Personas que avanzan contigo").padding(.top, 6)
                    ForEach(joined) { card($0, mine: mine) }
                }
                SectionTitle("Descubrir", subtitle: "Las comunidades con más miembros").padding(.top, 6)
                if discover.isEmpty { EmptyText(text: "No encontramos comunidades con ese filtro.") }
                ForEach(discover) { card($0, mine: mine) }
            }
            .padding(16).padding(.bottom, 100)
        }
    }

    private func card(_ c: Community, mine: [String]) -> some View {
        let isMember = mine.contains(c.id)
        return Button { router.push(.comunidad(c.id)) } label: {
            HStack(spacing: 12) {
                Image(systemName: c.axis.symbol).font(.system(size: 20)).foregroundStyle(c.axis.color)
                    .frame(width: 48, height: 48).background(C.surface2, in: Circle())
                VStack(alignment: .leading, spacing: 3) {
                    Text(c.name).font(.system(size: 15, weight: .bold)).foregroundStyle(C.text).lineLimit(1)
                    Text("\(c.hashtag) · \(membersLabel(vm.members(c.id, mine: mine)))").font(.system(size: 12)).foregroundStyle(C.muted)
                    Text(c.description).font(.system(size: 13)).foregroundStyle(C.muted).lineLimit(2)
                }
                Spacer(minLength: 0)
                Button { vm.toggleJoin(c) } label: {
                    if vm.busyId == c.id { ProgressView() } else { Text(isMember ? "Miembro" : "Unirme") }
                }
                .buttonStyle(.pill(isMember ? .secondary : .primary, height: 34, full: false))
                .disabled(vm.busyId != nil)
            }
            .card(padding: 14)
        }
        .buttonStyle(.plain)
    }
}

private struct PeopleTab: View {
    @EnvironmentObject var session: Session
    @EnvironmentObject var router: Router
    @ObservedObject var vm: PeopleHandler

    var body: some View {
        let list = vm.visible(blocked: session.blocked)
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 4) {
                ScreenTitle(eyebrow: "Personas", title: "Ranking por puntos").padding(.bottom, 8)
                if vm.people == nil { LoadingView() }
                else if list.isEmpty { EmptyText(text: vm.search.isEmpty ? "Todavía no hay perfiles públicos." : "Nadie coincide con esa búsqueda.") }
                ForEach(Array(list.enumerated()), id: \.element.uid) { index, p in
                    let me = p.uid == session.uid
                    let following = session.following.contains(p.uid)
                    Button { router.user(p.uid) } label: {
                        HStack(spacing: 12) {
                            Text("\(index + 1)").font(.system(size: 14, weight: .bold)).foregroundStyle(index < 3 ? C.accentText : C.faint).frame(width: 24)
                            Avatar(name: p.nombre, url: p.photoURL, size: 44)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(p.nombre).font(.system(size: 14, weight: .bold)).foregroundStyle(C.text).lineLimit(1)
                                Text("\(levelFor(p.puntos).name) · \(formatCount(p.puntos)) pts · \(effectiveStreak(p)) días")
                                    .font(.system(size: 12)).foregroundStyle(C.muted)
                            }
                            Spacer(minLength: 0)
                            if !me {
                                Button { vm.follow(p.uid) } label: {
                                    if vm.busyUid == p.uid { ProgressView() } else { Text(following ? "Siguiendo" : "Seguir") }
                                }
                                .buttonStyle(.pill(following ? .secondary : .primary, height: 34, full: false))
                            }
                        }
                        .padding(.vertical, 8)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(16).padding(.bottom, 100)
        }
    }
}

/// Retos populares (también se usa en Avances › Retos cuando no tienes retos).
struct PopularChallengeCard: View {
    @EnvironmentObject var router: Router
    let challenge: PublicChallenge
    let joined: Bool
    let joining: Bool
    let onJoin: () -> Void

    var body: some View {
        let info = challenge.info
        Button { if !challenge.template { router.push(.reto(challenge.id, nuevo: false)) } } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    AxisTag(axis: info.axis)
                    Spacer()
                    Text("\(info.durationDays) días").font(.system(size: 12, weight: .semibold)).foregroundStyle(C.muted)
                }
                Text(info.name).font(.system(size: 17, weight: .bold)).foregroundStyle(C.text)
                if !info.description.isEmpty { Text(info.description).font(.system(size: 13)).foregroundStyle(C.muted).lineLimit(2) }
                HStack {
                    Label(challenge.participantCount == 0 ? "Sé el primero" : participantsLabel(challenge.participantCount), systemImage: "person.2")
                        .font(.system(size: 12, weight: .semibold)).foregroundStyle(C.muted)
                    Spacer()
                    Button(action: onJoin) {
                        if joining { ProgressView() } else { Text(joined ? "En curso" : "Unirme") }
                    }
                    .buttonStyle(.pill(joined ? .secondary : .primary, height: 34, full: false))
                    .disabled(joined || joining)
                }
            }
            .card(padding: 16)
        }
        .buttonStyle(.plain)
    }
}

private struct TrendingTab: View {
    @EnvironmentObject var router: Router
    @ObservedObject var vm: ChallengesHandler

    var body: some View {
        let mineIds = Set(vm.myChallenges.map(\.id))
        ZStack(alignment: .bottomTrailing) {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    ScreenTitle(eyebrow: "Trending", title: "Retos populares")
                    Text("Únete y compite en el ranking").font(.system(size: 13)).foregroundStyle(C.muted)
                    ForEach(vm.popular) { c in
                        PopularChallengeCard(challenge: c, joined: mineIds.contains(c.id), joining: vm.joiningId == c.id) { vm.join(c) }
                    }
                }
                .padding(16).padding(.bottom, 150)
            }
            FloatingAddButton(label: "Nuevo reto") { router.newChallenge() }
        }
    }
}

// MARK: - Feed de comunidad

struct CommunityFeedScreen: View {
    @EnvironmentObject var session: Session
    @EnvironmentObject var router: Router
    @StateObject var vm: CommunityFeedHandler
    @StateObject var join = CommunitiesHandler()
    @StateObject var moderation = ModerationController()
    let community: Community?

    init(communityId: String) {
        community = communityById(communityId)
        _vm = StateObject(wrappedValue: CommunityFeedHandler(communityId: communityId))
    }

    var body: some View {
        let mine = session.profile?.comunidades ?? []
        VStack(spacing: 0) {
            StackHeader(community?.name ?? "Comunidad")
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    if let c = community {
                        let isMember = mine.contains(c.id)
                        VStack(alignment: .leading, spacing: 12) {
                            HStack(spacing: 14) {
                                Image(systemName: c.axis.symbol).font(.system(size: 26)).foregroundStyle(c.axis.color)
                                    .frame(width: 64, height: 64).background(C.surface2, in: Circle())
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(c.name).font(.display(20)).foregroundStyle(C.text)
                                    Text("\(c.hashtag) · \(membersLabel(join.members(c.id, mine: mine)))").font(.system(size: 13)).foregroundStyle(C.muted)
                                }
                            }
                            Text(c.description).font(.system(size: 14)).foregroundStyle(C.text)
                            HStack(spacing: 10) {
                                Button { join.toggleJoin(c) } label: {
                                    if join.busyId == c.id { ProgressView() } else { Text(isMember ? "Miembro · Salir" : "Unirme") }
                                }
                                .buttonStyle(.pill(isMember ? .secondary : .primary, height: 42))
                                Button("Publicar un logro aquí") { router.publicar(eje: c.axis.label, comunidad: c.id) }
                                    .buttonStyle(.pill(.outline, height: 42))
                            }
                        }
                        .padding(16)
                    }
                    if let posts = vm.posts {
                        let visible = posts.filter { !session.blocked.contains($0.authorUid) }
                        if visible.isEmpty { EmptyText(text: "Aún no hay logros en esta comunidad. ¡Publica el primero!") }
                        ForEach(visible) { post in
                            PostCard(
                                post: post, liked: vm.liked.contains(post.id), isMine: post.authorUid == session.uid,
                                isFollowing: session.following.contains(post.authorUid),
                                onLike: { vm.toggleLike(post) }, onFollow: { toggleFollow(post.authorUid) },
                                onMore: { moderation.openPostMenu(post) }
                            )
                        }
                    } else {
                        LoadingView()
                    }
                }
                .padding(.bottom, 30)
            }
        }
        .background(C.bg)
        .sheetMenu($moderation.menu)
    }
}
