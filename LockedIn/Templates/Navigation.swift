import SwiftUI

/// Pestañas del dock inferior.
enum Tab: Hashable { case inicio, explorar, avances, perfil }

enum ExploreSegment: String, CaseIterable { case comunidades = "Comunidades", personas = "Personas", trending = "Trending" }
enum ProgressSegment: String, CaseIterable { case metas = "Metas", retos = "Retos", ejes = "6 Ejes" }

/// Pantallas apiladas (antes los archivos de src/app con Expo Router).
enum Route: Hashable {
    case post(String)
    case user(String)
    case reto(String, nuevo: Bool)
    case comunidad(String)
    case notificaciones
    case ajustes
    case enfoque
    case resumen
}

struct PublishRequest: Identifiable {
    let id = UUID()
    var eje: String = ""
    var reto = false
    var comunidad: String = ""
}

/// Navegación global, como `router` de Expo Router: cualquier vista la usa como EnvironmentObject.
@MainActor
final class Router: ObservableObject {
    @Published var tab: Tab = .inicio
    @Published var paths: [Tab: NavigationPath] = [.inicio: NavigationPath(), .explorar: NavigationPath(), .avances: NavigationPath(), .perfil: NavigationPath()]
    @Published var explore: ExploreSegment = .comunidades
    @Published var progress: ProgressSegment = .metas
    @Published var publish: PublishRequest?
    @Published var createOpen = false
    /// Formularios que se abren al llegar a Avances.
    @Published var openGoalForm = false
    @Published var openChallengeForm = false

    func path(_ tab: Tab) -> Binding<NavigationPath> {
        Binding(get: { self.paths[tab] ?? NavigationPath() }, set: { self.paths[tab] = $0 })
    }

    var isAtRoot: Bool { (paths[tab]?.count ?? 0) == 0 }

    func select(_ next: Tab) {
        if next == tab { paths[tab] = NavigationPath() }
        tab = next
    }

    func push(_ route: Route) { paths[tab, default: NavigationPath()].append(route) }

    /// Mi propio perfil abre la pestaña Perfil; el de otra persona, la pantalla pública.
    func user(_ uid: String) {
        guard !uid.isEmpty else { return }
        if uid == Session.shared.uid { select(.perfil) } else { push(.user(uid)) }
    }

    func back() {
        guard var path = paths[tab], !path.isEmpty else { return }
        path.removeLast()
        paths[tab] = path
    }

    func publicar(eje: String = "", reto: Bool = false, comunidad: String = "") {
        publish = PublishRequest(eje: eje, reto: reto, comunidad: comunidad)
    }

    func newGoal() {
        progress = .metas
        tab = .avances
        paths[.avances] = NavigationPath()
        openGoalForm = true
    }

    func newChallenge() {
        progress = .retos
        tab = .avances
        paths[.avances] = NavigationPath()
        openChallengeForm = true
    }

    func ejes() {
        progress = .ejes
        select(.avances)
    }

    func retos() {
        progress = .retos
        select(.avances)
    }

    /// Enlace lockedin://reto/{id}
    func open(url: URL) {
        guard url.scheme == "lockedin", url.host == "reto", let id = url.pathComponents.dropFirst().first else { return }
        push(.reto(id, nuevo: false))
    }
}

/// Destinos de las pantallas apiladas.
struct RouteDestination: View {
    let route: Route
    var body: some View {
        switch route {
        case .post(let id): PostDetailScreen(postId: id)
        case .user(let uid): UserProfileScreen(uid: uid)
        case .reto(let id, let nuevo): ChallengeDetailScreen(challengeId: id, nuevo: nuevo)
        case .comunidad(let id): CommunityFeedScreen(communityId: id)
        case .notificaciones: NotificationsScreen()
        case .ajustes: SettingsScreen()
        case .enfoque: FocusScreen()
        case .resumen: WeeklySummaryScreen()
        }
    }
}

/// Barra de vidrio flotante: cápsula blanca con 5 lugares (Inicio, Explorar, Crear, Avances, Perfil).
/// La burbuja verde se desliza con resorte a la pestaña elegida y se estira al moverse; el ícono rebota.
struct GlassTabBar: View {
    @EnvironmentObject var router: Router
    @EnvironmentObject var session: Session
    @State private var stretch: CGFloat = 1

    private func slot(_ tab: Tab) -> CGFloat {
        switch tab {
        case .inicio: return 0
        case .explorar: return 1
        case .avances: return 3
        case .perfil: return 4
        }
    }

    var body: some View {
        GeometryReader { geo in
            let w = (geo.size.width - 8) / 5
            ZStack(alignment: .leading) {
                // Burbuja (lente) de la pestaña activa.
                Capsule()
                    .fill(C.accent.opacity(0.13))
                    .overlay(Capsule().stroke(C.accent.opacity(0.2), lineWidth: 0.5))
                    .frame(width: w - 4, height: 58)
                    .scaleEffect(x: stretch, y: 2 - stretch * 0.9 - 0.1)
                    .offset(x: 4 + 2 + w * slot(router.tab))
                    .animation(.spring(response: 0.5, dampingFraction: 0.62), value: router.tab)
                HStack(spacing: 0) {
                    item(.inicio, "house", "Inicio")
                    item(.explorar, "safari", "Explorar")
                    Button { router.createOpen = true } label: {
                        VStack(spacing: 2) {
                            Image(systemName: "plus").font(.system(size: 16, weight: .bold)).foregroundStyle(.white)
                                .frame(width: 30, height: 30).background(C.accent, in: Circle())
                            Text("Crear").font(.system(size: 10, weight: .medium)).foregroundStyle(C.text)
                        }
                        .frame(width: w, height: 58)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.spring)
                    .accessibilityLabel("Crear")
                    item(.avances, "chart.bar", "Avances")
                    profileItem(w)
                }
                .padding(.horizontal, 4)
            }
            .frame(width: geo.size.width, height: 64)
        }
        .frame(height: 64)
        .background(.ultraThinMaterial, in: Capsule())
        .background(Color.white.opacity(0.75), in: Capsule())
        .overlay(Capsule().stroke(Color.white, lineWidth: 0.5))
        .shadow(color: .black.opacity(0.12), radius: 18, y: 8)
        .padding(.horizontal, 16)
        .padding(.bottom, 6)
        .onChange(of: router.tab) { _ in
            withAnimation(.easeOut(duration: 0.14)) { stretch = 1.28 }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) {
                withAnimation(.spring(response: 0.4, dampingFraction: 0.45)) { stretch = 1 }
            }
        }
    }

    private func item(_ tab: Tab, _ symbol: String, _ label: String) -> some View {
        let on = router.tab == tab
        return Button { router.select(tab) } label: {
            VStack(spacing: 2) {
                Image(systemName: symbol).font(.system(size: 21, weight: on ? .semibold : .regular))
                    .popOnChange(on, peak: 1.2, enabled: on)
                Text(label).font(.system(size: 10, weight: on ? .bold : .medium))
            }
            .foregroundStyle(on ? C.accent : C.text)
            .frame(maxWidth: .infinity, minHeight: 58)
            .contentShape(Rectangle())
            .animation(.easeOut(duration: 0.2), value: on)
        }
        .buttonStyle(.spring)
        .accessibilityLabel(label)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func profileItem(_ w: CGFloat) -> some View {
        let on = router.tab == .perfil
        return Button { router.select(.perfil) } label: {
            VStack(spacing: 2) {
                Avatar(name: session.profile?.nombre ?? "", url: session.profile?.photoURL ?? "", size: 24,
                       colorIndex: session.profile?.avatarColor ?? 0, spin: false)
                    .padding(2)
                    .overlay(Circle().stroke(on ? C.accent : .clear, lineWidth: 1.5))
                    .popOnChange(on, peak: 1.2, enabled: on)
                Text("Perfil").font(.system(size: 10, weight: on ? .bold : .medium)).foregroundStyle(on ? C.accent : C.text)
            }
            .frame(maxWidth: .infinity, minHeight: 58)
            .contentShape(Rectangle())
        }
        .buttonStyle(.spring)
        .accessibilityLabel("Perfil")
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// Las 4 pestañas, cada una con su pila de navegación, y el dock encima.
struct MainShell: View {
    @StateObject var router = Router()
    @EnvironmentObject var session: Session
    let pendingURL: URL?

    var body: some View {
        ZStack(alignment: .bottom) {
            ZStack {
                stack(.inicio) { HomeScreen() }
                stack(.explorar) { ExploreScreen() }
                stack(.avances) { ProgressScreen() }
                stack(.perfil) { ProfileScreen() }
            }
            if router.isAtRoot {
                GlassTabBar()
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.springy, value: router.isAtRoot)
        .environmentObject(router)
        .sheet(isPresented: $router.createOpen) { CreateMenuSheet().environmentObject(router).presentationDetents([.height(380)]) }
        .fullScreenCover(item: $router.publish) { request in
            PublishScreen(request: request).environmentObject(router).environmentObject(session)
        }
        .onAppear { if let pendingURL { router.open(url: pendingURL) } }
        .onChange(of: pendingURL) { url in if let url { router.open(url: url) } }
    }

    private func stack<Content: View>(_ tab: Tab, @ViewBuilder content: () -> Content) -> some View {
        NavigationStack(path: router.path(tab)) {
            content()
                .navigationDestination(for: Route.self) { RouteDestination(route: $0).toolbar(.hidden, for: .navigationBar) }
                .toolbar(.hidden, for: .navigationBar)
        }
        .opacity(router.tab == tab ? 1 : 0)
        .allowsHitTesting(router.tab == tab)
    }
}
