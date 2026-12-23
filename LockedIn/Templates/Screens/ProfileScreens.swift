import SwiftUI

/// @usuario a partir del nombre (sin acentos, en minúsculas, con puntos).
func handle(_ name: String) -> String {
    let base = normalizeSearch(name).split(separator: " ").joined(separator: ".")
    return base.isEmpty ? "usuario" : base
}

// MARK: - Piezas del perfil

/// Rueda de ejes, nombre, nivel, bio, propósito, estadísticas y acciones.
struct ProfileHero<Actions: View>: View {
    let name: String
    let photoURL: String
    let points: Int
    let streak: Int
    let bio: String
    let purpose: String
    let purposeLabel: String
    let percents: [Axis: Int]
    let stats: [(String, String)]
    var colorIndex: Int = 0
    @ViewBuilder var actions: () -> Actions

    var body: some View {
        VStack(spacing: 14) {
            AxisWheel(name: name, url: photoURL, percents: percents, colorIndex: colorIndex)
                .overlay(alignment: .bottom) {
                    Label("\(streak)", systemImage: "flame.fill").labelStyle(StreakLabelStyle())
                        .font(.system(size: 12, weight: .heavy)).foregroundStyle(C.text)
                        .padding(.horizontal, 10).frame(height: 26)
                        .background(Color.white, in: Capsule()).overlay(Capsule().stroke(C.line))
                        .offset(y: 2)
                }
            HStack(spacing: 10) {
                ForEach(Axis.allCases) { a in
                    HStack(spacing: 4) {
                        Image(systemName: a.symbol).font(.system(size: 10, weight: .semibold)).foregroundStyle(a.color)
                        Text("\(percents[a] ?? 0)%").font(.system(size: 11)).foregroundStyle(C.muted)
                    }
                }
            }
            VStack(spacing: 6) {
                Text(name).font(.display(26)).foregroundStyle(C.text).multilineTextAlignment(.center)
                HStack(spacing: 8) {
                    Text("@\(handle(name))").font(.system(size: 14)).foregroundStyle(C.muted)
                    Text(levelFor(points).name).font(.system(size: 12, weight: .bold)).foregroundStyle(C.accentText)
                        .padding(.horizontal, 10).frame(height: 24)
                        .background(C.accentDeep, in: Capsule()).overlay(Capsule().stroke(C.accent))
                }
                if !bio.isEmpty {
                    Text(bio).font(.system(size: 14)).foregroundStyle(C.text).multilineTextAlignment(.center).frame(maxWidth: 300)
                }
            }
            VStack(spacing: 6) {
                Label(purposeLabel, systemImage: "scope").eyebrow()
                Text("“\(purpose)”").font(.display(18, .semibold)).foregroundStyle(C.text).multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .card(padding: 14)
            // Indicadores en píldoras bien redondeadas, con entrada escalonada.
            HStack(spacing: 8) {
                ForEach(Array(stats.enumerated()), id: \.offset) { index, stat in
                    VStack(spacing: 2) {
                        Text(stat.0).font(.display(20)).foregroundStyle(C.text)
                        Text(stat.1).font(.system(size: 12)).foregroundStyle(C.muted)
                    }
                    .frame(maxWidth: .infinity).padding(.vertical, 12)
                    .background(C.surface, in: RoundedRectangle(cornerRadius: 32, style: .continuous))
                    .springIn(index + 2)
                }
            }
            HStack(spacing: 8) { actions() }
        }
        .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 20)
        .background(RadialGradient(colors: [C.accentDeep, C.bg], center: .top, startRadius: 0, endRadius: 420))
    }
}

/// Barras de los 6 ejes.
struct AxisBars: View {
    let title: String
    let percents: [Axis: Int]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.system(size: 15, weight: .bold)).foregroundStyle(C.text)
            ForEach(Axis.allCases) { a in
                HStack(spacing: 10) {
                    Image(systemName: a.symbol).font(.system(size: 14)).foregroundStyle(a.color).frame(width: 18)
                    Text(a.label).font(.system(size: 13)).foregroundStyle(C.text).frame(width: 86, alignment: .leading)
                    ProgressBar(percent: percents[a] ?? 0, color: a.color, height: 5)
                    Text("\(percents[a] ?? 0)%").font(.system(size: 13)).foregroundStyle(C.muted).frame(width: 36, alignment: .trailing)
                }
                .frame(minHeight: 24)
            }
        }
        .card(padding: 16)
    }
}

// MARK: - Mi perfil

/// Insignia abierta en la hoja de detalle (celebrate = recién ganada).
struct BadgeSelection: Identifiable {
    let badge: Badge
    let celebrate: Bool
    var id: String { badge.rawValue }
}

struct ProfileScreen: View {
    @EnvironmentObject var session: Session
    @EnvironmentObject var router: Router
    @StateObject var vm = ProfileHandler()
    @State private var shareOpen = false
    @State private var gearTurns = 0
    @State private var assessOpen = false
    @State private var badgeOpen: BadgeSelection?
    @State private var section: ProfileSection = .publicaciones

    private var badgeStats: BadgeStats {
        let p = session.profile
        return BadgeStats(
            rachaMax: max(p?.rachaMax ?? 0, effectiveStreak(p)),
            posts: vm.posts.count,
            goalsDone: vm.goalsDone,
            challengesDone: vm.challengesDone,
            focusSessions: p?.enfoque.sesiones ?? 0,
            assessed: p?.autoevaluacion != nil
        )
    }

    var body: some View {
        let p = session.profile
        let stats = badgeStats
        let earned = Set(Badge.allCases.filter { $0.earned(stats) })
        let name = p?.nombre.isEmpty == false ? p!.nombre : (session.actor?.name ?? "")
        let points = p?.puntos ?? 0
        let percents = Dictionary(uniqueKeysWithValues: Axis.allCases.map { ($0, p?.pct($0) ?? 0) })
        let purpose = p?.proposito.trimmingCharacters(in: .whitespaces) ?? ""
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                Text("Perfil").font(.display(24)).foregroundStyle(C.text)
                Spacer()
                Button { router.push(.notificaciones) } label: {
                    Image(systemName: "bell").font(.system(size: 21)).foregroundStyle(C.text).frame(width: 44, height: 44)
                }
                .accessibilityLabel("Notificaciones")
                // El engranaje da medio giro con resorte y abre Ajustes.
                Button {
                    gearTurns += 1
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) { router.push(.ajustes) }
                } label: {
                    Image(systemName: "gearshape").font(.system(size: 21)).foregroundStyle(C.text)
                        .turnOnChange(gearTurns).frame(width: 44, height: 44)
                }
                .buttonStyle(.spring)
                .accessibilityLabel("Ajustes")
            }
            .padding(.leading, 16).padding(.trailing, 6).frame(height: 52)

            ScrollView {
                VStack(spacing: 0) {
                        ProfileHero(
                            name: name, photoURL: p?.photoURL ?? "", points: points, streak: effectiveStreak(p), bio: p?.bio ?? "",
                            purpose: purpose.isEmpty ? defaultPurpose : purpose, purposeLabel: "Mi propósito · El centro", percents: percents,
                            stats: [(formatCount(vm.posts.count), "Logros"), (formatCount(vm.followers), "Seguidores"), (formatCount(session.following.count), "Siguiendo")],
                            colorIndex: p?.avatarColor ?? 0
                        ) {
                            Button("Editar perfil", action: vm.startEditing).buttonStyle(.pill(height: 50))
                            Button { shareOpen = true } label: {
                                Label("Compartir", systemImage: "square.and.arrow.up")
                            }
                            .buttonStyle(.pill(.secondary, height: 50, full: false))
                        }

                    // Pestañas tipo Instagram: Publicaciones (cuadrícula) y Progreso (nivel, ejes, insignias…).
                    UnderlineTabs(options: ProfileSection.allCases, selection: $section) { $0.rawValue }
                        .padding(.top, 4)
                    if section == .publicaciones {
                        PostGrid(posts: vm.gridPosts, onOpen: { router.push(.post($0)) }, onAdd: { router.publicar() })
                            .padding(.top, 2)
                        if vm.gridPosts.isEmpty {
                            EmptyText(text: "Publica tu primer logro: una foto o un avance que quieras presumir.")
                        }
                        Color.clear.frame(height: 110)
                    } else {
                    VStack(alignment: .leading, spacing: 12) {
                        levelCard(points)
                        AxisBars(title: "Mis 6 ejes", percents: percents)
                        AssessmentCard(assessments: p?.autoevaluacion) { assessOpen = true }
                        linkRow("chart.bar.xaxis", C.accentText, "Resumen semanal", "Tu semana pasada contra la anterior.") { router.push(.resumen) }
                        linkRow("timer", C.navyText, "Sesiones de enfoque", "\(p?.enfoque.sesiones ?? 0) sesiones · \(p?.enfoque.minutos ?? 0) minutos") { router.push(.enfoque) }
                        HStack(alignment: .top, spacing: 8) {
                            statCard("flame.fill", C.flame, "\(effectiveStreak(p))", "Días de racha · récord \(p?.rachaMax ?? 0)")
                            statCard("scope", C.accentText, "\(vm.goalsDone)", "Metas cumplidas")
                            statCard("bolt.fill", C.navyText, "\(vm.challengesDone)", "Retos ganados")
                        }
                        Text("Insignias").font(.system(size: 15, weight: .bold)).foregroundStyle(C.text).padding(.top, 4)
                        Text("\(earned.count) de \(Badge.allCases.count) · toca una para ver cómo se gana").font(.system(size: 13)).foregroundStyle(C.muted)
                        BadgesGrid(stats: stats) { badgeOpen = BadgeSelection(badge: $0, celebrate: false) }
                    }
                    .padding(.horizontal, 14).padding(.top, 4).padding(.bottom, 20)

                    VStack(alignment: .leading, spacing: 12) {
                        ChipTabs(options: [ProfileTab.retos, ProfileTab.metas], selection: $vm.tab) { $0.rawValue }
                        if vm.items.isEmpty {
                            EmptyText(text: vm.tab == .logros ? "Aún no publicas logros." : vm.tab == .retos ? "Aún no tienes retos." : "Aún no tienes metas.")
                        }
                        ForEach(vm.items) { item in itemRow(item) }
                    }
                    .padding(.horizontal, 14).padding(.bottom, 110)
                    }
                }
            }
        }
        .background(C.bg)
        .sheet(isPresented: Binding(get: { vm.editing }, set: { if !$0 { vm.cancel() } })) {
            editSheet.presentationDetents([.large])
        }
        .sheet(isPresented: $shareOpen) {
            let racha = effectiveStreak(p)
            ShareCardScreen(
                title: "Mi racha en Locked In",
                text: "Llevo \(racha) \(racha == 1 ? "día" : "días") de racha en Locked In 🔥 Nivel \(levelFor(points).name). Seis ejes. Un propósito."
            ) {
                StreakShareCard(name: name, racha: racha, level: levelFor(points).name, percents: percents)
            }
        }
        .sheet(isPresented: $assessOpen) {
            SelfAssessmentSheet(current: p?.autoevaluacion) { values in
                guard let uid = session.uid else { return false }
                do {
                    try await Users.saveSelfAssessment(uid: uid, values: values, profile: session.profile)
                    return true
                } catch {
                    Alerts.show("No se pudo guardar", error.localizedDescription)
                    return false
                }
            }
        }
        .sheet(item: $badgeOpen) { sel in
            BadgeDetailSheet(badge: sel.badge, stats: stats, celebrate: sel.celebrate).presentationDetents([.medium])
        }
        // Espera a que carguen logros, metas y retos antes de celebrar una insignia nueva.
        .task(id: earned.map(\.rawValue).sorted().joined(separator: "|")) {
            guard let uid = session.uid else { return }
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            guard !Task.isCancelled else { return }
            if let first = BadgeCelebrations.newlyEarned(uid: uid, earned: earned).first {
                badgeOpen = BadgeSelection(badge: first, celebrate: true)
            }
        }
    }

    private func linkRow(_ symbol: String, _ color: Color, _ title: String, _ subtitle: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: symbol).font(.system(size: 20)).foregroundStyle(color).frame(width: 24)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.system(size: 15, weight: .bold)).foregroundStyle(C.text)
                    Text(subtitle).font(.system(size: 13)).foregroundStyle(C.muted)
                }
                Spacer()
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(C.faint)
            }
            .card(R.tile, padding: 14)
        }
        .buttonStyle(.plain)
    }

    /// Editar perfil: vista previa del avatar, 5 colores, nombre, bio y propósito. Guardar escribe en Appwrite.
    private var editSheet: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                SheetHeader(eyebrow: "Mi perfil", title: "Editar perfil", onClose: vm.cancel)
                VStack(spacing: 14) {
                    Avatar(name: vm.nombre.isEmpty ? "?" : vm.nombre, url: session.profile?.photoURL ?? "", size: 88, colorIndex: vm.avatarColor)
                        .popOnChange(vm.avatarColor, peak: 1.12)
                    if !(session.profile?.photoURL ?? "").isEmpty {
                        Text("Tu foto se muestra encima del color.").font(.system(size: 13)).foregroundStyle(C.muted)
                    }
                    HStack(spacing: 12) {
                        ForEach(Array(avatarPalette.enumerated()), id: \.offset) { i, hex in
                            let on = vm.avatarColor == i + 1
                            Button { vm.avatarColor = i + 1 } label: {
                                ZStack {
                                    Circle().fill(Color(hex: hex)).padding(on ? 4 : 0)
                                    if on {
                                        Image(systemName: "checkmark").font(.system(size: 15, weight: .bold)).foregroundStyle(.white)
                                            .transition(.scale(scale: 0.2).combined(with: .opacity))
                                    }
                                }
                                .frame(width: 42, height: 42)
                                .overlay(Circle().stroke(on ? Color(hex: hex) : .clear, lineWidth: 2.5))
                                .animation(.springy, value: on)
                                .popOnChange(on, peak: 1.25, enabled: on)
                            }
                            .buttonStyle(.spring)
                            .accessibilityLabel("Color \(i + 1)")
                            .accessibilityAddTraits(on ? .isSelected : [])
                        }
                    }
                }
                .frame(maxWidth: .infinity)
                FieldBox(label: "Nombre", text: $vm.nombre, placeholder: "Tu nombre", limit: 40)
                FieldBox(label: "Bio", text: $vm.bio, placeholder: "Cuéntale a la comunidad quién eres", multiline: true, minHeight: 80, limit: 160)
                FieldBox(label: "Mi propósito · El centro", text: $vm.proposito, placeholder: defaultPurpose, multiline: true, minHeight: 80, limit: 120)
                HStack(spacing: 8) {
                    Button("Cancelar", action: vm.cancel).buttonStyle(.pill(.secondary, height: 50))
                    Button(action: vm.save) {
                        if vm.saving { ProgressView().tint(.white) } else { Text("Guardar") }
                    }
                    .buttonStyle(.pill(height: 50))
                    .disabled(vm.saving || vm.nombre.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .padding(18)
        }
        .background(C.sheet)
    }

    private func levelCard(_ points: Int) -> some View {
        let current = levelFor(points)
        let next = levels.first { $0.points > points }
        let pct = next.map { Int(Double(points) / Double(max($0.points, 1)) * 100) } ?? 100
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Nivel actual").eyebrow(C.muted)
                    Text(current.name).font(.system(size: 20, weight: .bold)).foregroundStyle(C.text)
                }
                Spacer()
                (Text("\(formatCount(points)) ").font(.display(22)) + Text("PTS").font(.system(size: 12)).foregroundColor(C.muted)).foregroundStyle(C.text)
            }
            HStack {
                Text("Experiencia").font(.system(size: 12, weight: .semibold)).foregroundStyle(C.muted)
                Spacer()
                Text(next.map { "\(formatCount(points)) / \(formatCount($0.points)) pts · \($0.name)" } ?? "Nivel máximo").font(.system(size: 12)).foregroundStyle(C.muted)
            }
            ProgressBar(percent: pct)
        }
        .card(padding: 16)
    }

    private func statCard(_ symbol: String, _ color: Color, _ value: String, _ label: String) -> some View {
        VStack(spacing: 4) {
            Image(systemName: symbol).font(.system(size: 22)).foregroundStyle(color)
            Text(value).font(.display(24)).foregroundStyle(C.text)
            Text(label.uppercased()).font(.system(size: 11, weight: .semibold)).tracking(0.4).foregroundStyle(C.muted).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .padding(.vertical, 14).padding(.horizontal, 6)
        .background(C.surface, in: RoundedRectangle(cornerRadius: R.card, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: R.card, style: .continuous).stroke(C.line))
    }

    private func itemRow(_ item: ProfileItem) -> some View {
        Button {
            switch vm.tab {
            case .logros: router.push(.post(item.id))
            case .retos: router.push(.reto(item.id, nuevo: false))
            case .metas: router.progress = .metas; router.select(.avances)
            }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: item.symbol).font(.system(size: 20)).foregroundStyle(item.axis?.color ?? C.flame)
                    .frame(width: 44, height: 44).background(C.surface2, in: Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.label).eyebrow(C.muted)
                    Text(item.text).font(.system(size: 14)).foregroundStyle(C.text).lineLimit(1)
                }
                Spacer(minLength: 0)
                if vm.tab == .logros {
                    Label(item.meta, systemImage: "heart").font(.system(size: 13)).foregroundStyle(C.muted)
                } else {
                    Text(item.meta).font(.system(size: 13, weight: .semibold)).foregroundStyle(C.muted)
                }
            }
            .padding(.horizontal, 14).padding(.vertical, 12)
            .background(C.surface, in: RoundedRectangle(cornerRadius: R.card, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: R.card, style: .continuous).stroke(C.line))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Perfil público

struct UserProfileScreen: View {
    @EnvironmentObject var session: Session
    @EnvironmentObject var router: Router
    @StateObject var vm: UserProfileHandler
    @StateObject var moderation = ModerationController()
    @State private var section: ProfileSection = .publicaciones

    init(uid: String) { _vm = StateObject(wrappedValue: UserProfileHandler(uid: uid)) }

    var body: some View {
        let isFollowing = session.following.contains(vm.uid)
        let isBlocked = session.blocked.contains(vm.uid)
        VStack(spacing: 0) {
            StackHeader(title: "") {
                if let p = vm.profile {
                    Button { moderation.openUserMenu(Target(uid: p.uid, nombre: p.nombre)) } label: {
                        Image(systemName: "ellipsis").font(.system(size: 20, weight: .bold)).foregroundStyle(C.text).frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("Opciones del perfil")
                }
            }
            if vm.missing {
                EmptyText(text: "Este perfil no existe o ya no está disponible.")
                Spacer()
            } else if let p = vm.profile {
                if isBlocked {
                    VStack(spacing: 12) {
                        Avatar(name: p.nombre, url: p.photoURL, size: 80, colorIndex: p.avatarColor)
                        Text(p.nombre).font(.display(22)).foregroundStyle(C.text)
                        Text("Bloqueaste a esta persona. No verás su contenido.").font(.system(size: 14)).foregroundStyle(C.muted).multilineTextAlignment(.center)
                        Button("Desbloquear") { moderation.unblock(Target(uid: p.uid, nombre: p.nombre)) }
                            .buttonStyle(.pill(.secondary, height: 44, full: false))
                    }
                    .padding(32)
                    Spacer()
                } else {
                    content(p, isFollowing: isFollowing)
                }
            } else {
                LoadingView()
                Spacer()
            }
        }
        .background(C.bg)
        .sheetMenu($moderation.menu)
        .onAppear { vm.updateFollowing(isFollowing) }
        .onChange(of: session.following) { vm.updateFollowing($0.contains(vm.uid)) }
    }

    private func content(_ p: PublicProfile, isFollowing: Bool) -> some View {
        let percents = Dictionary(uniqueKeysWithValues: Axis.allCases.map { ($0, p.pct($0)) })
        let posts = vm.posts(isFollowing: isFollowing)
        let purpose = p.proposito.trimmingCharacters(in: .whitespaces)
        return ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                ProfileHero(
                    name: p.nombre, photoURL: p.photoURL, points: p.puntos, streak: effectiveStreak(p), bio: p.bio,
                    purpose: purpose.isEmpty ? defaultPurpose : purpose, purposeLabel: "Su propósito", percents: percents,
                    stats: [(formatCount(posts.count), "Logros"), (formatCount(vm.followers), "Seguidores"), (formatCount(p.puntos), "Puntos")],
                    colorIndex: p.avatarColor
                ) {
                    Button(action: vm.follow) {
                        if vm.busyFollow { ProgressView() } else { Text(isFollowing ? "Siguiendo" : "Seguir") }
                    }
                    .buttonStyle(.pill(isFollowing ? .secondary : .primary, height: 44))
                    .disabled(vm.busyFollow)
                }
                UnderlineTabs(options: ProfileSection.allCases, selection: $section) { $0.rawValue }
                if section == .publicaciones {
                    if posts.isEmpty { EmptyText(text: "Todavía no comparte logros.") }
                    PostGrid(posts: posts, onOpen: { router.push(.post($0)) })
                } else {
                    AxisBars(title: "Sus 6 ejes de hoy", percents: percents).padding(.horizontal, 14)
                    HStack(alignment: .top, spacing: 8) {
                        publicStat("flame.fill", C.flame, "\(effectiveStreak(p))", "Días de racha · récord \(p.rachaMax)")
                        publicStat("trophy", C.accentText, levelFor(p.puntos).name, "Nivel")
                    }
                    .padding(.horizontal, 14)
                }
            }
            .padding(.bottom, 30)
        }
    }

    private func publicStat(_ symbol: String, _ color: Color, _ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: symbol).font(.system(size: 18)).foregroundStyle(color)
            Text(value).font(.display(20)).foregroundStyle(C.text).lineLimit(1).minimumScaleFactor(0.6)
            Text(label).font(.system(size: 12)).foregroundStyle(C.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(R.tile, padding: 14)
    }
}

// MARK: - Ajustes

struct SettingsScreen: View {
    @EnvironmentObject var session: Session
    @StateObject var vm = SettingsHandler()
    @State private var pauseOpen = false

    var body: some View {
        let reminder = session.profile?.recordatorio ?? .default
        let comodin = comodinDisponible(session.profile)
        VStack(spacing: 0) {
            StackHeader("Ajustes")
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    group("Recordatorio diario") {
                        Toggle(isOn: Binding(get: { reminder.activo }, set: { on in var next = reminder; next.activo = on; vm.save(next) })) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text("Avisarme para no romper mi racha").font(.system(size: 15, weight: .semibold)).foregroundStyle(C.text)
                                Text("Un aviso al día con tu racha y tus retos pendientes.").font(.system(size: 13)).foregroundStyle(C.muted)
                            }
                        }
                        .tint(C.accent)
                        .disabled(vm.saving)
                        if reminder.activo {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("¿A qué hora?").font(.system(size: 13, weight: .semibold)).foregroundStyle(C.muted)
                                FlowLayout {
                                    ForEach(SettingsHandler.hours, id: \.self) { h in
                                        Chip(label: SettingsHandler.label(h), selected: reminder.hora == h && reminder.minuto == 0) {
                                            var next = reminder; next.hora = h; next.minuto = 0; vm.save(next)
                                        }
                                    }
                                }
                            }
                            .padding(.top, 12)
                            .overlay(alignment: .top) { Rectangle().fill(C.line).frame(height: 1) }
                        }
                    }

                    group("Frase de la mañana") {
                        Toggle(isOn: Binding(get: { vm.morning.activo }, set: { on in var next = vm.morning; next.activo = on; vm.saveMorning(next) })) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text("Recibir la frase del día").font(.system(size: 15, weight: .semibold)).foregroundStyle(C.text)
                                Text("Te llega a la hora en que despiertas.").font(.system(size: 13)).foregroundStyle(C.muted)
                            }
                        }
                        .tint(C.accent)
                        if vm.morning.activo {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("¿A qué hora despiertas?").font(.system(size: 13, weight: .semibold)).foregroundStyle(C.muted)
                                FlowLayout {
                                    ForEach(WelcomeHandler.wakeTimes.indices, id: \.self) { i in
                                        let t = WelcomeHandler.wakeTimes[i]
                                        Chip(label: MorningSettings(activo: true, hora: t.0, minuto: t.1).label,
                                             selected: vm.morning.hora == t.0 && vm.morning.minuto == t.1) {
                                            var next = vm.morning; next.hora = t.0; next.minuto = t.1; vm.saveMorning(next)
                                        }
                                    }
                                }
                            }
                            .padding(.top, 12)
                            .overlay(alignment: .top) { Rectangle().fill(C.line).frame(height: 1) }
                        }
                    }

                    group("Racha") {
                        HStack(alignment: .top, spacing: 12) {
                            Image(systemName: comodin ? "shield" : "shield.slash").font(.system(size: 20)).foregroundStyle(comodin ? C.accentText : C.muted)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(comodin ? "Comodín semanal disponible" : "Comodín usado esta semana").font(.system(size: 15, weight: .semibold)).foregroundStyle(C.text)
                                Text("Si un día no registras nada, el comodín salva tu racha automáticamente cuando vuelves al día siguiente. Tienes uno por semana (se renueva el lunes).")
                                    .font(.system(size: 13)).foregroundStyle(C.muted)
                            }
                        }
                        pauseRow
                            .padding(.top, 12)
                            .overlay(alignment: .top) { Rectangle().fill(C.line).frame(height: 1) }
                    }

                    group("Usuarios bloqueados") {
                        if vm.blocked.isEmpty {
                            Text("No has bloqueado a nadie.").font(.system(size: 14)).foregroundStyle(C.muted)
                        }
                        ForEach(vm.blocked) { t in
                            HStack(spacing: 12) {
                                Avatar(name: t.nombre, size: 36)
                                Text(t.nombre).font(.system(size: 15, weight: .semibold)).foregroundStyle(C.text)
                                Spacer()
                                Button("Desbloquear") { vm.unblock(t.uid) }.buttonStyle(.pill(.secondary, height: 34, full: false))
                            }
                        }
                    }

                    group("Cuenta") {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Sesión iniciada como").font(.system(size: 13)).foregroundStyle(C.muted)
                            Text(session.user?.email ?? "").font(.system(size: 15, weight: .semibold)).foregroundStyle(C.text)
                        }
                    }

                    Button(action: vm.logout) { Label("Cerrar sesión", systemImage: "rectangle.portrait.and.arrow.right") }
                        .buttonStyle(.pill(.secondary, height: 48))

                    deleteCard
                }
                .padding(.horizontal, 14).padding(.vertical, 16).padding(.bottom, 20)
            }
        }
        .background(C.bg)
    }

    @ViewBuilder private var deleteCard: some View {
        if vm.deleteOpen {
            VStack(alignment: .leading, spacing: 12) {
                Label("Eliminar cuenta", systemImage: "trash").font(.system(size: 15, weight: .bold)).foregroundStyle(C.danger)
                Text("Se borran tu perfil, logros y fotos, retos, metas, seguidores y notificaciones. Los comentarios que dejaste en logros de otras personas pueden seguir visibles. Esto no se puede deshacer.")
                    .font(.system(size: 13)).foregroundStyle(C.muted)
                FieldBox(label: "Escribe tu contraseña para confirmar", text: $vm.password, placeholder: "Contraseña", secure: true)
                if !vm.deleteError.isEmpty { Text(vm.deleteError).font(.system(size: 13, weight: .semibold)).foregroundStyle(C.danger) }
                Button(action: vm.deleteAccount) {
                    if vm.deleting { ProgressView().tint(.white) } else { Text("Eliminar mi cuenta para siempre") }
                }
                .buttonStyle(.pill(.danger, height: 46))
                .disabled(vm.password.isEmpty || vm.deleting)
                Button("Cancelar", action: vm.closeDelete).buttonStyle(.pill(.ghost, height: 40))
            }
            .card(border: C.danger.opacity(0.35), padding: 16)
        } else {
            Button { vm.deleteOpen = true } label: { Label("Eliminar cuenta", systemImage: "trash") }
                .font(.system(size: 15, weight: .semibold)).foregroundStyle(C.danger)
                .frame(maxWidth: .infinity, minHeight: 44)
        }
    }

    /// Congelar racha: estado de la pausa y botón para abrir la hoja.
    private var pauseRow: some View {
        let profile = session.profile
        let pausa = profile?.pausa
        let paused = rachaEnPausa(profile)
        let upcoming = pausa != nil && !paused && pausa!.desde > dayKey()
        let subtitle: String
        if let pausa, paused || upcoming {
            subtitle = "Vuelves a contar el \(pauseEndLabel(pausa))."
        } else if profile?.puedePausar == true {
            subtitle = "¿Viaje o enfermedad? Pausa hasta \(maxPauseDays) días sin perder tu racha. Una vez al mes."
        } else {
            subtitle = "Ya usaste tu pausa de este mes."
        }
        return HStack(spacing: 12) {
            Image(systemName: "snowflake").font(.system(size: 20)).foregroundStyle(paused || upcoming ? C.navyText : C.muted)
            VStack(alignment: .leading, spacing: 4) {
                Text(paused ? "Racha congelada" : upcoming ? "Pausa programada" : "Congelar racha")
                    .font(.system(size: 15, weight: .semibold)).foregroundStyle(C.text)
                Text(subtitle).font(.system(size: 13)).foregroundStyle(C.muted)
            }
            Spacer(minLength: 0)
            Button(paused || upcoming ? "Ver" : "Pausar") { pauseOpen = true }.buttonStyle(.pill(.secondary, height: 34, full: false))
        }
        .sheet(isPresented: $pauseOpen) {
            PauseStreakSheet(
                profile: session.profile,
                onPause: { days in
                    guard let uid = session.uid, let profile = session.profile else { return false }
                    do { try await Users.pauseStreak(uid: uid, profile: profile, days: days); return true } catch {
                        Alerts.show("No se pudo pausar", error.localizedDescription)
                        return false
                    }
                },
                onResume: {
                    guard let uid = session.uid, let pausa = session.profile?.pausa else { return false }
                    do { try await Users.resumeStreak(uid: uid, pausa: pausa); return true } catch {
                        Alerts.show("No se pudo reanudar", error.localizedDescription)
                        return false
                    }
                }
            )
            .presentationDetents([.medium, .large])
        }
    }

    private func group<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.system(size: 13, weight: .bold)).foregroundStyle(C.muted).padding(.horizontal, 4)
            VStack(alignment: .leading, spacing: 12) { content() }
                .frame(maxWidth: .infinity, alignment: .leading)
                .card(padding: 16)
        }
    }
}
