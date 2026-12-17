import SwiftUI

// MARK: - Compartir como imagen

/// Fondo y marco de las tarjetas 4:5 para compartir (mismo diseño que logros y frase del día).
struct ShareCardFrame<Content: View>: View {
    var glow: Color = C.accent
    @ViewBuilder var content: () -> Content

    var body: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 26, style: .continuous).fill(Color(hex: 0x0D1009))
            Circle().stroke(glow.opacity(0.45)).frame(width: 160).offset(x: 170, y: -30)
            Circle().stroke(glow.opacity(0.22)).frame(width: 260).offset(x: 120, y: -80)
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 8) {
                    LockedInLogo(size: 28)
                    Text("LOCKED IN").font(.system(size: 12, weight: .heavy)).tracking(3).foregroundStyle(.white)
                }
                Spacer(minLength: 12)
                content()
                Spacer(minLength: 12)
                HStack {
                    Spacer()
                    Text("Seis ejes. Un propósito.").font(.system(size: 10, weight: .semibold)).foregroundStyle(C.muted)
                }
            }
            .padding(22)
        }
        .frame(width: 300, height: 375)
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).stroke(Color(hex: 0x2F3820)))
    }
}

/// Pantalla negra con la tarjeta y los botones para compartir imagen o texto.
struct ShareCardScreen<Card: View>: View {
    let title: String
    let text: String
    @ViewBuilder var card: () -> Card
    @Environment(\.dismiss) var dismiss

    var body: some View {
        let image = renderImage()
        VStack(spacing: 22) {
            Spacer()
            card()
            VStack(spacing: 10) {
                if let image {
                    ShareLink(item: image, preview: SharePreview(title, image: image)) {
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
        .background(Color.black.ignoresSafeArea())
    }

    @MainActor
    private func renderImage() -> Image? {
        let renderer = ImageRenderer(content: card())
        renderer.scale = 3
        return renderer.uiImage.map { Image(uiImage: $0) }
    }
}

/// Rueda de los 6 ejes sin foto (se dibuja igual en la imagen).
struct WheelRings<Center: View>: View {
    let percents: [Axis: Int]
    var size: CGFloat = 112
    var lineWidth: CGFloat = 7
    @ViewBuilder var center: () -> Center

    var body: some View {
        ZStack {
            ForEach(Array(Axis.allCases.enumerated()), id: \.element) { index, axis in
                let start = (Double(index) * 60 + 5) / 360
                let length = 50.0 / 360
                Circle().trim(from: start, to: start + length)
                    .stroke(C.line, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                Circle().trim(from: start, to: start + max(length * Double(percents[axis] ?? 0) / 100, 0.004))
                    .stroke(axis.color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .opacity((percents[axis] ?? 0) > 0 ? 1 : 0)
            }
            .rotationEffect(.degrees(-90))
            .padding(lineWidth)
            center()
        }
        .frame(width: size, height: size)
    }
}

/// Racha + rueda + nivel, para presumir el avance.
struct StreakShareCard: View {
    let name: String
    let racha: Int
    let level: String
    let percents: [Axis: Int]

    var body: some View {
        let best = percents.filter { $0.value > 0 }.max { $0.value < $1.value }?.key
        ShareCardFrame(glow: C.flame) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 16) {
                    WheelRings(percents: percents) {
                        Image(systemName: "flame.fill").font(.system(size: 30)).foregroundStyle(C.flame)
                    }
                    VStack(alignment: .leading, spacing: 0) {
                        Text("\(racha)").font(.display(64)).foregroundStyle(.white).minimumScaleFactor(0.5).lineLimit(1)
                        Text(racha == 1 ? "día de racha" : "días de racha").font(.system(size: 15, weight: .bold)).foregroundStyle(C.flame)
                    }
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text(name).font(.system(size: 17, weight: .bold)).foregroundStyle(.white)
                    Text("Nivel \(level)" + (best.map { " · Fuerte en \($0.label)" } ?? ""))
                        .font(.system(size: 13, weight: .semibold)).foregroundStyle(C.accentText)
                    AxisLegend(percents: percents)
                }
            }
        }
    }
}

private struct AxisLegend: View {
    let percents: [Axis: Int]
    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible(), alignment: .leading), GridItem(.flexible(), alignment: .leading)], alignment: .leading, spacing: 4) {
            ForEach(Axis.allCases) { axis in
                HStack(spacing: 4) {
                    Circle().fill(axis.color).frame(width: 7, height: 7)
                    Text("\(axis.label) \(percents[axis] ?? 0)%").font(.system(size: 10)).foregroundStyle(C.muted)
                }
            }
        }
    }
}

/// Resumen semanal como imagen.
struct WeeklyShareCard: View {
    let summary: WeeklySummary

    var body: some View {
        ShareCardFrame {
            VStack(alignment: .leading, spacing: 4) {
                Text("Mi semana · \(summary.range)").eyebrow()
                Text("\(summary.total)").font(.display(64)).foregroundStyle(.white)
                Text("actividades en \(summary.activeDays) de 7 días").font(.system(size: 15, weight: .bold)).foregroundStyle(C.accentText)
                if let star = summary.star {
                    Text("Área estrella: \(star.label)").font(.system(size: 15, weight: .bold)).foregroundStyle(.white).padding(.top, 8)
                }
                Text(summary.comparison).font(.system(size: 12)).foregroundStyle(C.muted).padding(.bottom, 8)
                AxisBarsMini(perAxis: summary.perAxis)
            }
        }
    }
}

/// Barras por eje con el conteo de la semana (y flechas contra la anterior).
struct AxisBarsMini: View {
    let perAxis: [Axis: Int]
    var previous: [Axis: Int]?

    var body: some View {
        let maxValue = max(1, (Array(perAxis.values) + (previous.map { Array($0.values) } ?? [])).max() ?? 1)
        VStack(spacing: 6) {
            ForEach(Axis.allCases) { axis in
                let count = perAxis[axis] ?? 0
                HStack(spacing: 8) {
                    Text(axis.label).font(.system(size: 11)).foregroundStyle(C.muted).frame(width: 74, alignment: .leading)
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(C.line)
                            Capsule().fill(axis.color).frame(width: geo.size.width * CGFloat(count) / CGFloat(maxValue))
                        }
                    }
                    .frame(height: 8)
                    Text(arrow(axis, count)).font(.system(size: 11, weight: .bold)).foregroundStyle(C.text).frame(width: 34, alignment: .trailing)
                }
            }
        }
    }

    private func arrow(_ axis: Axis, _ count: Int) -> String {
        guard let prev = previous?[axis] else { return "\(count)" }
        return "\(count)" + (count > prev ? " ↑" : count < prev ? " ↓" : "")
    }
}

// MARK: - Autoevaluación

/// "Del 1 al 10, ¿cómo estás en cada área?" — una fila por eje con su deslizador.
struct AssessmentSliders: View {
    @Binding var values: [Axis: Int]

    var body: some View {
        VStack(spacing: 10) {
            ForEach(Axis.allCases) { axis in
                let value = values[axis] ?? 5
                VStack(spacing: 6) {
                    HStack(spacing: 10) {
                        Image(systemName: axis.symbol).foregroundStyle(axis.color)
                        Text(axis.label).font(.system(size: 15, weight: .bold)).foregroundStyle(C.text)
                        Spacer()
                        Text("\(value)").font(.display(22)).foregroundStyle(C.text)
                        Text("/10").font(.system(size: 12)).foregroundStyle(C.faint)
                    }
                    Slider(value: Binding(get: { Double(value) }, set: { values[axis] = Int($0.rounded()) }), in: 1...10, step: 1)
                        .tint(axis.color)
                        .accessibilityLabel(axis.label)
                        .accessibilityValue("\(value) de 10")
                }
                .card(R.tile, padding: 14)
            }
        }
    }
}

/// Hoja para hacer (o repetir) la autoevaluación desde el perfil.
struct SelfAssessmentSheet: View {
    let current: SelfAssessments?
    let onSave: @MainActor ([Axis: Int]) async -> Bool
    @Environment(\.dismiss) var dismiss
    @State private var values: [Axis: Int] = [:]
    @State private var saving = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                SheetHeader(eyebrow: "Autoevaluación", title: current == nil ? "¿Cómo estás en cada área?" : "¿Cómo estás hoy?") { dismiss() }
                Text(current == nil
                     ? "Del 1 al 10, sin pensarlo mucho. Es tu punto de partida: en un mes podrás ver cuánto cambiaste."
                     : "Compárate con tu primera evaluación. Lo ideal es repetirla cada mes.")
                    .font(.system(size: 13)).foregroundStyle(C.muted)
                AssessmentSliders(values: $values)
                Button(saving ? "Guardando…" : "Guardar") {
                    saving = true
                    Task {
                        if await onSave(values) { dismiss() }
                        saving = false
                    }
                }
                .buttonStyle(.pill())
                .disabled(saving)
            }
            .padding(18)
        }
        .background(C.sheet.ignoresSafeArea())
        .onAppear {
            values = Dictionary(uniqueKeysWithValues: Axis.allCases.map { axis in
                let v = current?.actual.value(axis) ?? 0
                return (axis, v > 0 ? v : 5)
            })
        }
    }
}

/// Primera evaluación contra la más reciente.
struct AssessmentCard: View {
    let assessments: SelfAssessments?
    let onEvaluate: () -> Void

    private func date(_ key: String) -> String {
        let parse = DateFormatter()
        parse.locale = Locale(identifier: "en_US_POSIX")
        parse.dateFormat = "yyyy-MM-dd"
        guard let d = parse.date(from: key) else { return key }
        let f = DateFormatter()
        f.locale = Locale(identifier: "es_MX")
        f.dateFormat = "d MMM yyyy"
        return f.string(from: d)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Autoevaluación").font(.system(size: 15, weight: .bold)).foregroundStyle(C.text)
                    Text(subtitle).font(.system(size: 13)).foregroundStyle(C.muted)
                }
                Spacer()
                Button(assessments == nil ? "Empezar" : "Reevaluarme", action: onEvaluate).buttonStyle(.pill(.secondary, height: 34, full: false))
            }
            if let a = assessments {
                ForEach(Axis.allCases) { axis in
                    let first = a.inicial.value(axis)
                    let now = a.actual.value(axis)
                    let delta = now - first
                    HStack(spacing: 10) {
                        Image(systemName: axis.symbol).font(.system(size: 15)).foregroundStyle(axis.color).frame(width: 20)
                        Text(axis.label).font(.system(size: 14)).foregroundStyle(C.text)
                        Spacer()
                        Text("\(first) → \(now)").font(.system(size: 13)).foregroundStyle(C.muted)
                        Text(delta > 0 ? "+\(delta)" : delta < 0 ? "\(delta)" : "=")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(delta > 0 ? C.accentText : delta < 0 ? C.danger : C.faint)
                            .frame(width: 30, alignment: .trailing)
                    }
                }
            }
        }
        .card()
    }

    private var subtitle: String {
        guard let a = assessments else { return "Califícate del 1 al 10 en cada área." }
        if a.inicial.fecha == a.actual.fecha { return "Primera: \(date(a.inicial.fecha))" }
        return "\(date(a.inicial.fecha)) → \(date(a.actual.fecha))"
    }
}

// MARK: - Pausar racha

func pauseEndLabel(_ pausa: StreakPause) -> String {
    let parse = DateFormatter()
    parse.locale = Locale(identifier: "en_US_POSIX")
    parse.dateFormat = "yyyy-MM-dd"
    guard let end = parse.date(from: pausa.hasta), let next = Calendar.current.date(byAdding: .day, value: 1, to: end) else { return pausa.hasta }
    let f = DateFormatter()
    f.locale = Locale(identifier: "es_MX")
    f.dateFormat = "EEEE d 'de' MMMM"
    return f.string(from: next)
}

/// Congelar la racha por viaje o enfermedad.
struct PauseStreakSheet: View {
    let profile: UserProfile?
    let onPause: @MainActor (Int) async -> Bool
    let onResume: @MainActor () async -> Bool
    @Environment(\.dismiss) var dismiss
    @State private var days = 3
    @State private var saving = false

    var body: some View {
        let racha = effectiveStreak(profile)
        let pausa = profile?.pausa
        let paused = rachaEnPausa(profile)
        let upcoming = pausa != nil && !paused && pausa!.desde > dayKey()
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                SheetHeader(eyebrow: "Congelar racha", title: paused || upcoming ? "Tu racha está congelada" : "¿Te vas de viaje o te enfermaste?") { dismiss() }
                if let pausa, paused || upcoming {
                    Text("Tus \(racha) días quedan a salvo. Vuelves a contar el \(pauseEndLabel(pausa)). Si registras algo mientras tanto, la racha sigue sumando.")
                        .font(.system(size: 14)).foregroundStyle(C.text)
                    Button(saving ? "Guardando…" : "Terminar la pausa hoy") { run { await onResume() } }
                        .buttonStyle(.pill(.secondary)).disabled(saving)
                } else if profile?.puedePausar != true {
                    Text("Ya usaste tu pausa de este mes. Se renueva el día 1. Mientras, el comodín semanal te salva un día suelto.")
                        .font(.system(size: 14)).foregroundStyle(C.text)
                    Button("Entendido") { dismiss() }.buttonStyle(.pill(.secondary))
                } else {
                    Text("Pausa tu racha hasta \(maxPauseDays) días sin perder lo que llevas. Tienes una pausa al mes.")
                        .font(.system(size: 13)).foregroundStyle(C.muted)
                    FieldLabel(text: "¿Cuántos días?")
                    FlowLayout {
                        ForEach([1, 2, 3, 5, 7], id: \.self) { d in
                            Chip(label: d == 1 ? "1 día" : "\(d) días", selected: days == d) { days = d }
                        }
                    }
                    HStack(spacing: 10) {
                        Image(systemName: "snowflake").font(.system(size: 20)).foregroundStyle(C.navyText)
                        Text("Tus \(racha) días de racha se congelan y nadie te los quita.").font(.system(size: 13)).foregroundStyle(C.text)
                    }
                    .card(R.tile, background: C.surface2, padding: 14)
                    Button(saving ? "Guardando…" : "Congelar \(days) \(days == 1 ? "día" : "días")") { run { await onPause(days) } }
                        .buttonStyle(.pill()).disabled(saving)
                }
            }
            .padding(18)
        }
        .background(C.sheet.ignoresSafeArea())
    }

    private func run(_ action: @escaping @MainActor () async -> Bool) {
        saving = true
        Task {
            if await action() { dismiss() }
            saving = false
        }
    }
}

// MARK: - Insignias

/// Cuadrícula de insignias; las bloqueadas muestran cuánto falta.
struct BadgesGrid: View {
    let stats: BadgeStats
    let onTap: (Badge) -> Void

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
            ForEach(Badge.allCases) { badge in
                let earned = badge.earned(stats)
                Button { onTap(badge) } label: {
                    VStack(spacing: 8) {
                        Image(systemName: badge.symbol).font(.system(size: 26))
                            .foregroundStyle(earned ? C.accentText : C.muted).opacity(earned ? 1 : 0.25)
                        Text(badge.title).font(.system(size: 12, weight: .semibold)).foregroundStyle(earned ? C.text : C.faint)
                            .multilineTextAlignment(.center).lineLimit(2)
                        if !earned {
                            ProgressBar(percent: Int(badge.progress(stats) * 100), color: C.muted, height: 3).padding(.horizontal, 14)
                        }
                    }
                    .frame(maxWidth: .infinity, minHeight: 92)
                    .card(R.card, border: earned ? C.accent : C.line, padding: 10)
                }
                .buttonStyle(.plain)
                .accessibilityValue(earned ? "Obtenida" : "Bloqueada")
            }
        }
    }
}

/// Detalle de una insignia: cómo se gana y cuánto falta.
struct BadgeDetailSheet: View {
    let badge: Badge
    let stats: BadgeStats
    var celebrate = false
    @Environment(\.dismiss) var dismiss
    @State private var pop = false

    var body: some View {
        let earned = badge.earned(stats)
        VStack(spacing: 18) {
            SheetHeader(eyebrow: celebrate ? "¡Nueva insignia!" : "Insignia", title: badge.title) { dismiss() }
            ZStack {
                Circle().fill(earned ? C.accentDeep : C.surface2).overlay(Circle().stroke(earned ? C.accent : C.line, lineWidth: 2))
                Image(systemName: badge.symbol).font(.system(size: 44)).foregroundStyle(earned ? C.accentText : C.muted).opacity(earned ? 1 : 0.35)
            }
            .frame(width: 96, height: 96)
            .scaleEffect(pop ? 1 : 0.6)
            .animation(.spring(response: 0.45, dampingFraction: 0.55), value: pop)
            Text(badge.detail).font(.system(size: 15)).foregroundStyle(C.text).multilineTextAlignment(.center)
            if earned {
                Text(celebrate ? "La acabas de ganar. Sigue así." : "Ya es tuya.").font(.system(size: 14, weight: .bold)).foregroundStyle(C.accentText)
            } else {
                ProgressBar(percent: Int(badge.progress(stats) * 100))
                Text("Vas en \(Int(badge.progress(stats) * 100))%.").font(.system(size: 13)).foregroundStyle(C.muted)
            }
            Button(celebrate ? "¡Vamos!" : "Cerrar") { dismiss() }.buttonStyle(.pill(celebrate ? .primary : .secondary))
        }
        .padding(18)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(C.sheet.ignoresSafeArea())
        .onAppear { pop = true }
    }
}

// MARK: - Tarjetas de Inicio

/// "Llevas 3 semanas sin nada de Social, ¿probamos un reto de 7 días?"
struct ForgottenAxisCard: View {
    let forgotten: ForgottenAxis
    let creating: Bool
    let onStart: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        let axis = forgotten.axis
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: axis.symbol).font(.system(size: 20)).foregroundStyle(axis.color)
                    .frame(width: 44, height: 44).background(C.surface2, in: Circle())
                VStack(alignment: .leading, spacing: 3) {
                    Text("Área olvidada · \(axis.label)").eyebrow(axis.color)
                    Text(forgotten.message).font(.system(size: 14, weight: .semibold)).foregroundStyle(C.text)
                }
                Spacer(minLength: 0)
                Button(action: onDismiss) {
                    Image(systemName: "xmark").font(.system(size: 13, weight: .semibold)).foregroundStyle(C.faint).frame(width: 28, height: 28)
                }
                .accessibilityLabel("Ahora no")
            }
            HStack(spacing: 8) {
                Button(creating ? "Creando…" : "Empezar reto de 7 días", action: onStart).buttonStyle(.pill(height: 38)).disabled(creating)
                Button("Ahora no", action: onDismiss).buttonStyle(.pill(.ghost, height: 38, full: false))
            }
        }
        .card(border: axis.color.opacity(0.6))
    }
}

/// Invitación al resumen de la semana pasada.
struct WeeklySummaryTeaser: View {
    let summary: WeeklySummary
    let onOpen: () -> Void

    var body: some View {
        Button(action: onOpen) {
            HStack(spacing: 12) {
                Image(systemName: "chart.bar.xaxis").font(.system(size: 20)).foregroundStyle(C.accentText)
                    .frame(width: 44, height: 44).background(Color(hex: 0x2A331A), in: Circle())
                VStack(alignment: .leading, spacing: 3) {
                    Text("Tu semana · \(summary.range)").eyebrow()
                    Text("\(summary.total) actividades" + (summary.star.map { " · Estrella: \($0.label)" } ?? ""))
                        .font(.system(size: 15, weight: .bold)).foregroundStyle(C.text)
                    Text("Mira tu resumen y compáralo con la semana pasada.").font(.system(size: 13)).foregroundStyle(C.muted)
                }
                Spacer(minLength: 0)
            }
            .card(background: C.accentDeep, border: C.accent, padding: 14)
        }
        .buttonStyle(.plain)
    }
}

/// Acceso a la sesión de enfoque (muestra el tiempo si hay una corriendo).
struct FocusTeaser: View {
    let running: String?
    let onOpen: () -> Void

    var body: some View {
        Button(action: onOpen) {
            HStack(spacing: 12) {
                Image(systemName: "timer").font(.system(size: 20)).foregroundStyle(C.navyText)
                    .frame(width: 44, height: 44).background(C.surface2, in: Circle())
                VStack(alignment: .leading, spacing: 3) {
                    Text(running != nil ? "Sesión en curso" : "Modo Locked In").eyebrow(C.navyText)
                    Text(running.map { "Quedan \($0)" } ?? "Sesión de enfoque · 25 min").font(.system(size: 15, weight: .bold)).foregroundStyle(C.text)
                    Text(running != nil ? "Toca para volver al cronómetro." : "Trabaja o estudia sin distracciones y gana +10 puntos.")
                        .font(.system(size: 13)).foregroundStyle(C.muted)
                }
                Spacer(minLength: 0)
            }
            .card(border: running != nil ? C.navyText : C.line, padding: 14)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Cuadrícula de publicaciones (perfil tipo Instagram)

/// Pestañas del perfil.
enum ProfileSection: String, CaseIterable { case publicaciones = "Publicaciones", progreso = "Progreso" }

/// Cuadros de 3 en 3 con las publicaciones: la foto si tiene, o el arte del eje con el texto.
/// `onAdd` agrega un primer cuadro "+" para publicar (solo en mi perfil).
struct PostGrid: View {
    let posts: [FeedPost]
    let onOpen: (String) -> Void
    var onAdd: (() -> Void)?

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 3), spacing: 2) {
            if let onAdd {
                Button(action: onAdd) {
                    VStack(spacing: 6) {
                        Image(systemName: "plus").font(.system(size: 18, weight: .bold)).foregroundStyle(.white)
                            .frame(width: 40, height: 40).background(C.accent, in: Circle())
                        Text("Publicar").font(.system(size: 12, weight: .semibold)).foregroundStyle(C.text)
                    }
                    .frame(maxWidth: .infinity).aspectRatio(1, contentMode: .fit)
                    .background(C.surface).overlay(Rectangle().stroke(C.line))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Publicar")
            }
            ForEach(posts) { post in
                Button { onOpen(post.id) } label: { tile(post) }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Logro de \(post.axis.label): \(String(post.text.prefix(60)))")
            }
        }
    }

    private func tile(_ post: FeedPost) -> some View {
        Color.clear
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                if !post.imageUrl.isEmpty, let url = URL(string: post.imageUrl) {
                    AsyncImage(url: url) { image in image.resizable().scaledToFill() } placeholder: { C.surface2 }
                } else {
                    VStack(alignment: .leading) {
                        Image(systemName: post.axis.symbol).font(.system(size: 14)).foregroundStyle(post.axis.color)
                        Spacer(minLength: 0)
                        Text(post.stat.isEmpty ? post.text : post.stat)
                            .font(.system(size: post.stat.isEmpty ? 11 : 18, weight: .bold)).foregroundStyle(.white).lineLimit(4)
                    }
                    .padding(8)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                    .background(LinearGradient(colors: [post.axis.color.opacity(0.35), Color(hex: 0x0B0D0A)], startPoint: .top, endPoint: .bottom))
                }
            }
            .overlay(alignment: .bottomTrailing) {
                if post.likes > 0 {
                    Label("\(post.likes)", systemImage: "heart.fill").font(.system(size: 10, weight: .bold)).foregroundStyle(.white)
                        .padding(.horizontal, 6).padding(.vertical, 2).background(.black.opacity(0.55), in: Capsule()).padding(5)
                }
            }
            .clipped()
            .contentShape(Rectangle())
    }
}
