import SwiftUI

/// Alertas globales (antes Alert.alert / confirmAction): las lanza cualquier handler y las muestra la raíz.
@MainActor
final class Alerts: ObservableObject {
    static let shared = Alerts()

    struct Spec: Identifiable {
        let id = UUID()
        let title: String
        let message: String
        var confirmText: String?
        var onConfirm: (() -> Void)?
    }

    @Published var current: Spec?

    static func show(_ title: String, _ message: String = "") {
        shared.current = Spec(title: title, message: message)
    }

    static func confirm(_ title: String, _ message: String, _ confirmText: String, _ onConfirm: @escaping () -> Void) {
        shared.current = Spec(title: title, message: message, confirmText: confirmText, onConfirm: onConfirm)
    }

    /// Aviso corto abajo de la pantalla ("Perfil actualizado"); se va solo a los 2.6 s.
    @Published var toast: String?
    private var toastId = 0

    static func toast(_ text: String) {
        shared.toastId += 1
        let id = shared.toastId
        withAnimation(.springy) { shared.toast = text }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.6) {
            guard shared.toastId == id else { return }
            withAnimation(.easeOut(duration: 0.25)) { shared.toast = nil }
        }
    }
}

extension View {
    func alertHost() -> some View { modifier(AlertHost()) }
}

private struct AlertHost: ViewModifier {
    @ObservedObject var alerts = Alerts.shared

    func body(content: Content) -> some View {
        content
        .overlay(alignment: .bottom) {
            if let text = alerts.toast {
                HStack(spacing: 10) {
                    Image(systemName: "checkmark").font(.system(size: 15, weight: .bold)).foregroundStyle(C.primaryContainer)
                    Text(text).font(.system(size: 14, weight: .semibold)).foregroundStyle(.white)
                }
                .padding(.horizontal, 18).padding(.vertical, 13)
                .background(C.photo, in: Capsule())
                .padding(.bottom, 110)
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .accessibilityAddTraits(.isStaticText)
            }
        }
        .alert(
            alerts.current?.title ?? "",
            isPresented: Binding(get: { alerts.current != nil }, set: { if !$0 { alerts.current = nil } }),
            presenting: alerts.current
        ) { spec in
            if let onConfirm = spec.onConfirm {
                Button(spec.confirmText ?? "Aceptar", role: .destructive, action: onConfirm)
                Button("Cancelar", role: .cancel) {}
            } else {
                Button("OK", role: .cancel) {}
            }
        } message: { spec in
            if !spec.message.isEmpty { Text(spec.message) }
        }
    }
}

/// Menú inferior (reportar, bloquear, eliminar…).
struct SheetMenu: Identifiable {
    struct Option: Identifiable {
        let id = UUID()
        let label: String
        var destructive = false
        let action: () -> Void
    }
    let id = UUID()
    let title: String
    var message: String?
    let options: [Option]
}

extension View {
    func sheetMenu(_ menu: Binding<SheetMenu?>) -> some View {
        confirmationDialog(
            menu.wrappedValue?.title ?? "",
            isPresented: Binding(get: { menu.wrappedValue != nil }, set: { if !$0 { menu.wrappedValue = nil } }),
            titleVisibility: .visible,
            presenting: menu.wrappedValue
        ) { current in
            ForEach(current.options) { option in
                Button(option.label, role: option.destructive ? .destructive : nil) {
                    // Deja cerrar el menú actual antes de abrir el siguiente (por ejemplo, los motivos).
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { option.action() }
                }
            }
            Button("Cancelar", role: .cancel) {}
        } message: { current in
            if let message = current.message { Text(message) }
        }
    }
}

/// Menú del botón central "Crear".
struct CreateMenuSheet: View {
    @EnvironmentObject var router: Router
    @Environment(\.dismiss) var dismiss

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 4) {
                Text("Siguiente paso").eyebrow(C.muted)
                Text("¿Qué quieres crear?").font(.system(size: 20, weight: .bold)).foregroundStyle(C.text)
            }
            .padding(.top, 24).padding(.bottom, 12)
            option("photo", "Publicar logro", "Comparte un avance con la comunidad.") { router.publicar() }
            option("trophy", "Crear reto", "Invita a otros a avanzar contigo.") { router.newChallenge() }
            option("scope", "Nueva meta", "Convierte una intención en pasos concretos.") { router.newGoal() }
            Button("Cancelar") { dismiss() }.buttonStyle(.pill(.secondary)).padding(.top, 12)
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 12)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(C.sheet)
        .presentationDragIndicator(.visible)
    }

    private func option(_ symbol: String, _ title: String, _ detail: String, _ action: @escaping () -> Void) -> some View {
        Button {
            dismiss()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: action)
        } label: {
            HStack(spacing: 14) {
                Image(systemName: symbol).font(.system(size: 20)).foregroundStyle(C.text)
                    .frame(width: 46, height: 46).background(C.surface2, in: Circle())
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.system(size: 15, weight: .bold)).foregroundStyle(C.text)
                    Text(detail).font(.system(size: 13)).foregroundStyle(C.muted)
                }
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(C.faint)
            }
            .frame(minHeight: 68)
            .overlay(alignment: .top) { Rectangle().fill(C.line).frame(height: 1) }
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Compartir un logro como imagen

struct Achievement: Identifiable {
    let id = UUID()
    /// Línea pequeña de arriba, p. ej. "RETO COMPLETADO".
    let kicker: String
    let big: String
    let bigLabel: String
    let title: String
    var hashtag = ""
    var name = ""

    var text: String { "\(kicker): \(big) \(bigLabel) · \(title) \(hashtag) — Locked In" }
}

/// Tarjeta 4:5 pensada para historias.
struct AchievementCard: View {
    let achievement: Achievement

    var body: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 26, style: .continuous).fill(C.accentDeep)
            Circle().stroke(C.accent.opacity(0.45)).frame(width: 160).offset(x: 170, y: -30)
            Circle().stroke(C.accent.opacity(0.22)).frame(width: 260).offset(x: 120, y: -80)
            VStack(alignment: .leading) {
                HStack(spacing: 8) {
                    LockedInLogo(size: 28)
                    Text("LOCKED IN").font(.system(size: 12, weight: .heavy)).tracking(3).foregroundStyle(C.text)
                }
                Spacer()
                Text(achievement.kicker).eyebrow()
                Text(achievement.big).font(.display(96)).foregroundStyle(C.text).minimumScaleFactor(0.5).lineLimit(1)
                Text(achievement.bigLabel).font(.system(size: 17, weight: .bold)).foregroundStyle(C.accentText)
                Text(achievement.title).font(.system(size: 19, weight: .bold)).foregroundStyle(C.text).padding(.top, 12)
                if !achievement.hashtag.isEmpty {
                    Text(achievement.hashtag).font(.system(size: 14, weight: .semibold)).foregroundStyle(C.muted)
                }
                Spacer()
                HStack(alignment: .bottom) {
                    Text(achievement.name).font(.system(size: 12, weight: .bold)).foregroundStyle(C.text)
                    Spacer()
                    Text("Seis ejes. Un propósito.").font(.system(size: 10, weight: .semibold)).foregroundStyle(C.muted)
                }
            }
            .padding(22)
        }
        .frame(width: 300, height: 375)
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).stroke(C.line))
    }
}

struct AchievementShareView: View {
    let achievement: Achievement
    @Environment(\.dismiss) var dismiss

    var body: some View {
        let image = renderImage()
        VStack(spacing: 22) {
            Spacer()
            AchievementCard(achievement: achievement)
            VStack(spacing: 10) {
                if let image {
                    ShareLink(item: image, preview: SharePreview(achievement.title, image: image)) {
                        Text("Compartir imagen").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.pill())
                }
                ShareLink(item: achievement.text) { Text("Compartir como texto").frame(maxWidth: .infinity) }
                    .buttonStyle(.pill(.secondary))
                Button("Cerrar") { dismiss() }.foregroundStyle(C.muted).frame(height: 44)
            }
            .frame(width: 300)
            Spacer()
        }
        .frame(maxWidth: .infinity)
        .background(C.bg.ignoresSafeArea())
    }

    @MainActor
    private func renderImage() -> Image? {
        let renderer = ImageRenderer(content: AchievementCard(achievement: achievement))
        renderer.scale = 3
        return renderer.uiImage.map { Image(uiImage: $0) }
    }
}

// MARK: - Frase del día

/// Tarjeta 4:5 para compartir la frase del día con el diseño de Locked In.
struct QuoteShareCard: View {
    let quote: DailyQuote

    var body: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 26, style: .continuous).fill(C.accentDeep)
            Circle().stroke(quote.category.color.opacity(0.45)).frame(width: 160).offset(x: 170, y: -30)
            Circle().stroke(quote.category.color.opacity(0.22)).frame(width: 260).offset(x: 120, y: -80)
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 8) {
                    LockedInLogo(size: 28)
                    Text("LOCKED IN").font(.system(size: 12, weight: .heavy)).tracking(3).foregroundStyle(C.text)
                }
                Spacer()
                Label("Frase de hoy · \(quote.category.label)", systemImage: quote.category.symbol).eyebrow(quote.category.color)
                Text("“\(quote.text)”").font(.display(26)).foregroundStyle(C.text).minimumScaleFactor(0.6).padding(.top, 12)
                if !quote.author.isEmpty {
                    Text("— \(quote.author)").font(.system(size: 14, weight: .semibold)).foregroundStyle(C.muted).padding(.top, 10)
                }
                Spacer()
                HStack {
                    Spacer()
                    Text("Seis ejes. Un propósito.").font(.system(size: 10, weight: .semibold)).foregroundStyle(C.muted)
                }
            }
            .padding(22)
        }
        .frame(width: 300, height: 375)
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).stroke(C.line))
    }
}

struct QuoteShareView: View {
    let quote: DailyQuote
    @Environment(\.dismiss) var dismiss

    private var text: String {
        let body = quote.author.isEmpty ? "“\(quote.text)”" : "“\(quote.text)” — \(quote.author)"
        return "\(body)\n\nFrase de hoy · \(quote.category.label) · Locked In"
    }

    var body: some View {
        let image = renderImage()
        VStack(spacing: 22) {
            Spacer()
            QuoteShareCard(quote: quote)
            VStack(spacing: 10) {
                if let image {
                    ShareLink(item: image, preview: SharePreview("Frase de hoy", image: image)) {
                        Text("Compartir imagen").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.pill())
                }
                ShareLink(item: text) { Text("Compartir como texto").frame(maxWidth: .infinity) }
                    .buttonStyle(.pill(.secondary))
                Button("Cerrar") { dismiss() }.foregroundStyle(C.muted).frame(height: 44)
            }
            .frame(width: 300)
            Spacer()
        }
        .frame(maxWidth: .infinity)
        .background(C.bg.ignoresSafeArea())
    }

    @MainActor
    private func renderImage() -> Image? {
        let renderer = ImageRenderer(content: QuoteShareCard(quote: quote))
        renderer.scale = 3
        return renderer.uiImage.map { Image(uiImage: $0) }
    }
}
