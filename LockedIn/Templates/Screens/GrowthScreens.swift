import SwiftUI

// MARK: - Sesión de enfoque

/// Cronómetro de enfoque (25 min por defecto). Sigue corriendo con la app cerrada: iOS avisa al terminar
/// y, al volver, suma avance en el eje, racha y +10 puntos.
struct FocusScreen: View {
    @EnvironmentObject var session: Session
    @ObservedObject var timer = FocusTimer.shared
    @State private var minutes = 25
    @State private var axis: Axis = .profesional
    @State private var now = Date()
    private let tick = Timer.publish(every: 0.5, on: .main, in: .common).autoconnect()

    var body: some View {
        let current = timer.session
        let total = current?.total ?? Double(minutes * 60)
        let remaining = current?.remaining(now) ?? total
        let progress = current == nil ? 0 : 1 - remaining / total
        let ringAxis = current?.axis ?? axis
        let stats = session.profile?.enfoque

        VStack(spacing: 0) {
            StackHeader("Sesión de enfoque")
            ScrollView {
                VStack(spacing: 20) {
                    if let done = timer.result, current == nil {
                        VStack(spacing: 8) {
                            Image(systemName: "trophy.fill").font(.system(size: 36)).foregroundStyle(C.accentText)
                            Text("¡Sesión completa!").font(.display(24)).foregroundStyle(C.text)
                            Text("\(done.minutes) minutos de enfoque en \(done.axis.label). +10 puntos y tu racha suma.")
                                .font(.system(size: 14)).foregroundStyle(C.text).multilineTextAlignment(.center)
                            Button("Otra sesión") { timer.result = nil }.buttonStyle(.pill(.secondary, height: 40, full: false))
                        }
                        .frame(maxWidth: .infinity)
                        .card(background: C.accentDeep, border: C.accent, padding: 18)
                        .transition(.scale.combined(with: .opacity))
                    }

                    ZStack {
                        Circle().stroke(C.line, lineWidth: 12)
                        Circle().trim(from: 0, to: max(0, min(progress, 1)))
                            .stroke(ringAxis.color, style: StrokeStyle(lineWidth: 12, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                            .animation(.linear(duration: 0.5), value: progress)
                        VStack(spacing: 4) {
                            Text(formatClock(remaining)).font(.display(56)).foregroundStyle(C.text).monospacedDigit()
                                .accessibilityLabel("Quedan \(formatClock(remaining))")
                            Text(current == nil ? "Listo para empezar" : current!.paused ? "En pausa" : "Locked In · \(current!.axis.label)")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(current?.paused == true ? C.flame : C.muted)
                        }
                    }
                    .frame(width: 260, height: 260)
                    .padding(.top, 8)

                    if let current {
                        HStack(spacing: 10) {
                            if current.paused {
                                Button { timer.resume() } label: { Label("Reanudar", systemImage: "play.fill").frame(maxWidth: .infinity) }
                                    .buttonStyle(.pill())
                            } else {
                                Button { timer.pause() } label: { Label("Pausar", systemImage: "pause.fill").frame(maxWidth: .infinity) }
                                    .buttonStyle(.pill(.secondary))
                            }
                            Button("Abandonar") {
                                Alerts.confirm("¿Abandonar la sesión?", "No ganarás los puntos de esta sesión.", "Abandonar") { timer.cancel() }
                            }
                            .buttonStyle(.pill(.outline))
                        }
                    } else {
                        VStack(alignment: .leading, spacing: 10) {
                            FieldLabel(text: "Duración")
                            HStack(spacing: 8) {
                                ForEach(FocusTimer.durations, id: \.self) { m in
                                    Chip(label: "\(m) min", selected: minutes == m) { minutes = m }
                                }
                            }
                            FieldLabel(text: "¿En qué eje?").padding(.top, 6)
                            AxisPicker(selection: Binding(get: { axis }, set: { axis = $0 ?? axis }))
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        Button { withAnimation { timer.start(minutes: minutes, axis: axis) } } label: {
                            Label("Empezar", systemImage: "play.fill").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.pill())
                        Text("Deja el celular boca abajo. Si sales de la app, el cronómetro sigue y te avisamos al terminar.")
                            .font(.system(size: 13)).foregroundStyle(C.muted).multilineTextAlignment(.center)
                    }

                    HStack(spacing: 8) {
                        stat("\(stats?.sesiones ?? 0)", "Sesiones")
                        stat("\(stats?.minutos ?? 0)", "Minutos")
                        stat("+10", "Puntos por sesión")
                    }
                }
                .padding(16)
                .padding(.bottom, 40)
            }
        }
        .onReceive(tick) { date in
            guard timer.session != nil else { return }
            now = date
            if timer.checkDue() { withAnimation(.spring()) { now = date } }
        }
        // Pantalla encendida mientras corre.
        .onChange(of: timer.session) { UIApplication.shared.isIdleTimerDisabled = $0 != nil && $0?.paused == false }
        .onAppear { UIApplication.shared.isIdleTimerDisabled = timer.session?.paused == false }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.display(22)).foregroundStyle(C.text)
            Text(label).font(.system(size: 11)).foregroundStyle(C.muted).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .card(R.tile, padding: 12)
    }
}

// MARK: - Resumen semanal

/// "Wrapped" de la semana pasada: 4 páginas deslizables y tarjeta para compartir.
struct WeeklySummaryScreen: View {
    @EnvironmentObject var session: Session
    @EnvironmentObject var router: Router
    @StateObject var vm = InsightsHandler()
    @State private var page = 0
    @State private var sharing = false

    var body: some View {
        let summary = vm.lastWeek
        VStack(spacing: 0) {
            StackHeader(title: "Tu semana") {
                Button { sharing = true } label: {
                    Image(systemName: "square.and.arrow.up").font(.system(size: 18)).foregroundStyle(C.text).frame(width: 44, height: 44)
                }
                .accessibilityLabel("Compartir")
            }
            HStack(spacing: 4) {
                ForEach(0..<4, id: \.self) { i in
                    Capsule().fill(i <= page ? C.text : C.line).frame(height: 3)
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 8)

            if !vm.loaded {
                Spacer()
                ProgressView().tint(C.accent)
                Spacer()
            } else {
                TabView(selection: $page) {
                    ForEach(0..<4, id: \.self) { i in
                        ScrollView {
                            VStack(alignment: .leading, spacing: 14) { pageContent(i, summary) }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(24)
                        }
                        .tag(i)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .animation(.easeInOut, value: page)
            }

            HStack(spacing: 10) {
                if page > 0 {
                    Button("Atrás") { withAnimation { page -= 1 } }.buttonStyle(.pill(.secondary))
                }
                Button(page < 3 ? "Siguiente" : "Listo") {
                    if page < 3 { withAnimation { page += 1 } } else { router.back() }
                }
                .buttonStyle(.pill())
            }
            .padding(16)
        }
        .background(Color.black.ignoresSafeArea())
        .onAppear { vm.start(uid: session.uid) }
        .onChange(of: vm.loaded) { if $0 { vm.markSummarySeen() } }
        .sheet(isPresented: $sharing) {
            ShareCardScreen(title: "Mi semana en Locked In", text: shareText(summary)) { WeeklyShareCard(summary: summary) }
        }
    }

    private func shareText(_ s: WeeklySummary) -> String {
        "Mi semana en Locked In: \(s.total) actividades en \(s.activeDays) de 7 días"
            + (s.star.map { ". Mi área estrella: \($0.label)" } ?? "") + ". \(s.comparison)"
    }

    @ViewBuilder
    private func pageContent(_ i: Int, _ s: WeeklySummary) -> some View {
        switch i {
        case 0:
            Text("Semana del \(s.range)").eyebrow()
            Text("Tu semana en Locked In").font(.display(30)).foregroundStyle(C.text)
            Text("\(s.total)").font(.display(96)).foregroundStyle(C.accentText)
            Text(s.total == 1 ? "actividad registrada" : "actividades registradas").font(.system(size: 17, weight: .bold)).foregroundStyle(C.text)
            Text("Estuviste activo \(s.activeDays) de 7 días y ganaste \(s.points) puntos.").font(.system(size: 15)).foregroundStyle(C.text)
        case 1:
            Text("Tu área estrella").eyebrow()
            if let star = s.star {
                Image(systemName: star.symbol).font(.system(size: 40)).foregroundStyle(star.color)
                    .frame(width: 88, height: 88).background(C.surface2, in: Circle())
                Text(star.label).font(.display(44)).foregroundStyle(star.color)
                Text("\(s.perAxis[star] ?? 0) actividades. \(star.desc)").font(.system(size: 15)).foregroundStyle(C.text)
            } else {
                Text("Sin área estrella esta vez").font(.display(30)).foregroundStyle(C.text)
                Text("Registra al menos un avance esta semana y aquí aparecerá el área donde más te moviste.").font(.system(size: 15)).foregroundStyle(C.text)
            }
        case 2:
            Text("Contra la semana pasada").eyebrow()
            Text(s.change.map { $0 >= 0 ? "+\($0)%" : "\($0)%" } ?? (s.total > 0 ? "¡Arrancaste!" : "Semana en pausa"))
                .font(.display(64)).foregroundStyle((s.change ?? 0) >= 0 ? C.accentText : C.danger)
            Text(s.comparison).font(.system(size: 15)).foregroundStyle(C.text)
            AxisBarsMini(perAxis: s.perAxis, previous: s.previousPerAxis)
            Text("↑ subió · ↓ bajó contra la semana anterior").font(.system(size: 13)).foregroundStyle(C.muted)
        default:
            let weakest = Axis.allCases.min { (s.perAxis[$0] ?? 0) < (s.perAxis[$1] ?? 0) } ?? .mental
            Text("Para esta semana").eyebrow()
            Text("Dale una vuelta a \(weakest.label)").font(.display(30)).foregroundStyle(C.text)
            Text("Fue tu área con menos actividad. Un avance pequeño cuenta: \(dailyChallenges[weakest]?.detail ?? "")")
                .font(.system(size: 15)).foregroundStyle(C.text)
            Button { sharing = true } label: { Label("Compartir mi semana", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity) }
                .buttonStyle(.pill())
            Button("Ir a mis ejes") { router.back(); router.ejes() }.buttonStyle(.pill(.secondary))
        }
    }
}
