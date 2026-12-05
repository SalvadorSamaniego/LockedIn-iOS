import SwiftUI
import UserNotifications

/// Arranque: conecta Firebase y empieza a escuchar la sesión (como main.go en Avante).
final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        Db.connect()
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    /// Muestra el recordatorio aunque la app esté abierta.
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}

@main
struct LockedInApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State var pendingURL: URL?

    var body: some Scene {
        WindowGroup {
            RootView(pendingURL: pendingURL)
                .preferredColorScheme(.dark)
                .tint(C.accentText)
                .onOpenURL { pendingURL = $0 }
        }
    }
}

/// Raíz: login, bienvenida o la app (antes AuthRouter en _layout.tsx).
struct RootView: View {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject var session = Session.shared
    @StateObject var reminders = ReminderSync()
    let pendingURL: URL?

    var body: some View {
        ZStack {
            C.bg.ignoresSafeArea()
            if session.loading {
                ProgressView().tint(C.accent)
            } else if session.user == nil {
                LoginScreen()
            } else if needsOnboarding(session.profile) {
                WelcomeScreen()
            } else {
                MainShell(pendingURL: pendingURL)
            }
        }
        .environmentObject(session)
        .alertHost()
        .onAppear { session.start() }
        // Reprograma las frases de los próximos 14 días cada vez que se abre la app.
        .onChange(of: scenePhase) { if $0 == .active { Task { await MorningQuote.sync() } } }
        .onChange(of: session.uid) { uid in
            if let uid { reminders.start(uid: uid) } else { reminders.stop() }
        }
    }
}
