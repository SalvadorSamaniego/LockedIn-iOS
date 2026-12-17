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

/// Dock flotante: pestañas de ancho fijo (la activa se resalta) y Crear, el candado LiN, fijo al centro.
struct FloatingDock: View {
    @EnvironmentObject var router: Router
    @EnvironmentObject var session: Session

    var body: some View {
        // El candado LiN siempre queda al centro: cada lado ocupa la misma mitad y las pestañas tienen ancho fijo.
        HStack(spacing: 0) {
            HStack(spacing: 0) {
                Spacer(minLength: 0)
                item(.inicio, "house", "Inicio")
                Spacer(minLength: 0)
                item(.explorar, "magnifyingglass", "Explorar")
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity)
            Button { router.createOpen = true } label: {
                LockedInLogo(size: 40)
                    .frame(width: 58, height: 58)
                    .background(C.accent, in: Circle())
                    .overlay(Circle().stroke(C.bg, lineWidth: 4))
            }
            .offset(y: -18)
            .accessibilityLabel("Crear")
            HStack(spacing: 0) {
                Spacer(minLength: 0)
                item(.avances, "chart.bar", "Avances")
                Spacer(minLength: 0)
                profileItem
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity)
        }
        .padding(.horizontal, 10)
        .frame(height: 60)
        .background(Color(hex: 0x141414), in: Capsule())
        .overlay(Capsule().stroke(C.line))
        .padding(.horizontal, 12)
        .padding(.bottom, 6)
    }

    private func item(_ tab: Tab, _ symbol: String, _ label: String) -> some View {
        let on = router.tab == tab
        return Button { router.select(tab) } label: {
            Image(systemName: symbol).font(.system(size: 19, weight: on ? .semibold : .regular))
                .foregroundStyle(on ? C.accentText : C.muted)
                .frame(width: 56, height: 44)
                .background(on ? C.accentDeep : .clear, in: Capsule())
        }
        .accessibilityLabel(label)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private var profileItem: some View {
        let on = router.tab == .perfil
        return Button { router.select(.perfil) } label: {
            Avatar(name: session.profile?.nombre ?? "", url: session.profile?.photoURL ?? "", size: 22)
                .overlay(Circle().stroke(on ? C.accentText : .clear, lineWidth: 2).padding(-2))
                .frame(width: 56, height: 44)
                .background(on ? C.accentDeep : .clear, in: Capsule())
        }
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
                FloatingDock()
                    .background(LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .center).ignoresSafeArea())
            }
        }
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
