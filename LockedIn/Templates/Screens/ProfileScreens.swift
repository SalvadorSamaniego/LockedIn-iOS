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
    @ViewBuilder var actions: () -> Actions

    var body: some View {
        VStack(spacing: 14) {
            AxisWheel(name: name, url: photoURL, percents: percents)
                .overlay(alignment: .bottom) {
                    Label("\(streak)", systemImage: "flame.fill").labelStyle(StreakLabelStyle())
                        .font(.system(size: 12, weight: .heavy)).foregroundStyle(C.text)
                        .padding(.horizontal, 10).frame(height: 26)
                        .background(Color.black, in: Capsule()).overlay(Capsule().stroke(C.line))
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
            HStack(spacing: 0) {
                ForEach(Array(stats.enumerated()), id: \.offset) { index, stat in
                    VStack(spacing: 2) {
                        Text(stat.0).font(.display(20)).foregroundStyle(C.text)
                        Text(stat.1).font(.system(size: 12)).foregroundStyle(C.muted)
                    }
                    .frame(maxWidth: .infinity).padding(.vertical, 12)
                    .overlay(alignment: .leading) { if index > 0 { Rectangle().fill(C.line).frame(width: 1) } }
                }
            }
            .overlay(RoundedRectangle(cornerRadius: R.card, style: .continuous).stroke(C.line))
            HStack(spacing: 8) { actions() }
        }
        .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 20)
        .background(RadialGradient(colors: [Color(hex: 0x161B0E), .black], center: .top, startRadius: 0, endRadius: 420))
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

/// Calendario del mes actual coloreado por cantidad de actividad.
struct ActivityCalendar: View {
    let counts: [Int: Int]
    let shades: [UInt32] = [0x1A1A1A, 0x2E3A1C, 0x4F5A2A, 0x7A8C40, 0xB4C66A]

    var body: some View {
        let cal = Calendar(identifier: .gregorian)
        let now = Date()
        let start = cal.date(from: cal.dateComponents([.year, .month], from: now))!
        let days = cal.range(of: .day, in: .month, for: now)!.count
        let offset = (cal.component(.weekday, from: start) + 5) % 7 // lunes primero
        let today = cal.component(.day, from: now)
        let month = start.formatted(.dateTime.month(.wide).year().locale(esMX))
        let columns = Array(repeating: GridItem(.flexible(), spacing: 5), count: 7)
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Actividad").font(.system(size: 15, weight: .bold)).foregroundStyle(C.text)
                Spacer()
                Text(month.prefix(1).uppercased() + String(month.dropFirst())).font(.system(size: 12)).foregroundStyle(C.muted)
            }
            LazyVGrid(columns: columns, spacing: 5) {
                ForEach(Array("LMXJVSD").map(String.init), id: \.self) { d in
                    Text(d).font(.system(size: 11, weight: .semibold)).foregroundStyle(C.faint)
                }
                ForEach(0..<(offset + days), id: \.self) { i in
                    let day = i - offset + 1
                    if day < 1 {
                        Color.clear.frame(height: 32)
                    } else {
                        let count = counts[day] ?? 0
                        Text("\(day)").font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(count >= 3 ? Color(hex: 0x0B0D09) : C.muted)
                            .frame(maxWidth: .infinity, minHeight: 32)
                            .background(Color(hex: shades[min(count, 4)]), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(day == today ? C.text : .clear, lineWidth: 1.5))
                            .accessibilityLabel("Día \(day): \(count) actividades")
                    }
                }
            }
            HStack(spacing: 4) {
                Spacer()
                Text("Menos").font(.system(size: 11)).foregroundStyle(C.faint)
                ForEach(shades, id: \.self) { RoundedRectangle(cornerRadius: 3).fill(Color(hex: $0)).frame(width: 10, height: 10) }
                Text("Más").font(.system(size: 11)).foregroundStyle(C.faint)
            }
        }
        .card(padding: 16)
    }
}

// MARK: - Mi perfil

struct ProfileScreen: View {
    @EnvironmentObject var session: Session
    @EnvironmentObject var router: Router
    @StateObject var vm = ProfileHandler()

    var body: some View {
        let p = session.profile
        let name = p?.nombre.isEmpty == false ? p!.nombre : (session.actor?.name ?? "")
        let points = p?.puntos ?? 0
        let percents = Dictionary(uniqueKeysWithValues: Axis.allCases.map { ($0, p?.pct($0) ?? 0) })
        let purpose = p?.proposito.trimmingCharacters(in: .whitespaces) ?? ""
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                Text("Mi perfil").font(.system(size: 16, weight: .bold)).foregroundStyle(C.muted)
                Spacer()
                Button { router.push(.notificaciones) } label: {
                    Image(systemName: "bell").font(.system(size: 21)).foregroundStyle(C.text).frame(width: 44, height: 44)
                }
                .accessibilityLabel("Notificaciones")
                Button { router.push(.ajustes) } label: {
                    Image(systemName: "gearshape").font(.system(size: 21)).foregroundStyle(C.text).frame(width: 44, height: 44)
                }
                .accessibilityLabel("Ajustes")
            }
            .padding(.leading, 16).padding(.trailing, 6).frame(height: 52)

            ScrollView {
                VStack(spacing: 0) {
                    if vm.editing {
                        editForm.padding(16)
                    } else {
                        ProfileHero(
                            name: name, photoURL: p?.photoURL ?? "", points: points, streak: effectiveStreak(p), bio: p?.bio ?? "",
                            purpose: purpose.isEmpty ? defaultPurpose : purpose, purposeLabel: "Mi propósito · El centro", percents: percents,
                            stats: [(formatCount(vm.posts.count), "Logros"), (formatCount(vm.followers), "Seguidores"), (formatCount(session.following.count), "Siguiendo")]
                        ) {
                            Button("Editar perfil", action: vm.startEditing).buttonStyle(.pill(height: 44))
                            ShareLink(item: "Sígueme en Locked In: \(name) — \(levelFor(points).name), \(effectiveStreak(p)) días de racha.") {
                                Label("Compartir", systemImage: "square.and.arrow.up")
                            }
                            .buttonStyle(.pill(.secondary, height: 44, full: false))
                        }
                    }

                    VStack(alignment: .leading, spacing: 12) {
                        levelCard(points)
                        ActivityCalendar(counts: vm.activity)
                        AxisBars(title: "Mis 6 ejes", percents: percents)
                        HStack(alignment: .top, spacing: 8) {
                            statCard("flame.fill", C.flame, "\(effectiveStreak(p))", "Días de racha · récord \(p?.rachaMax ?? 0)")
                            statCard("scope", C.accentText, "\(vm.goalsDone)", "Metas cumplidas")
                            statCard("bolt.fill", Color(hex: 0x7F95C6), "\(vm.challengesDone)", "Retos ganados")
                        }
                        Text("Insignias").font(.system(size: 15, weight: .bold)).foregroundStyle(C.text).padding(.top, 4)
                        badges(rachaMax: p?.rachaMax ?? 0)
                    }
                    .padding(.horizontal, 14).padding(.top, 4).padding(.bottom, 20)

                    VStack(alignment: .leading, spacing: 12) {
                        ChipTabs(options: ProfileTab.allCases, selection: $vm.tab) { $0.rawValue }
                        if vm.items.isEmpty {
                            EmptyText(text: vm.tab == .logros ? "Aún no publicas logros." : vm.tab == .retos ? "Aún no tienes retos." : "Aún no tienes metas.")
                        }
                        ForEach(vm.items) { item in itemRow(item) }
                    }
                    .padding(.horizontal, 14).padding(.bottom, 110)
                }
            }
        }
        .background(C.bg)
    }

    private var editForm: some View {
        VStack(alignment: .leading, spacing: 16) {
            SheetHeader(eyebrow: "Mi perfil", title: "Editar perfil", onClose: vm.cancel)
            FieldBox(label: "Nombre", text: $vm.nombre, placeholder: "Tu nombre", limit: 50)
            FieldBox(label: "Bio", text: $vm.bio, placeholder: "Cuéntale a la comunidad quién eres", multiline: true, minHeight: 80, limit: 160)
            FieldBox(label: "Mi propósito · El centro", text: $vm.proposito, placeholder: defaultPurpose, multiline: true, minHeight: 80, limit: 140)
            HStack(spacing: 8) {
                Button("Cancelar", action: vm.cancel).buttonStyle(.pill(.secondary, height: 46))
                Button(action: vm.save) {
                    if vm.saving { ProgressView().tint(.white) } else { Text("Guardar") }
                }
                .buttonStyle(.pill(height: 46))
                .disabled(vm.saving || vm.nombre.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .card(padding: 16)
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

    private func badges(rachaMax: Int) -> some View {
        let list: [(String, String, Bool)] = [
            ("medal", "Primer logro", !vm.posts.isEmpty),
            ("flame", "7 días", rachaMax >= 7),
            ("figure.fencing", "21 días", rachaMax >= 21),
            ("scope", "Primera meta", vm.goalsDone >= 1),
            ("trophy", "100 días", rachaMax >= 100),
            ("bolt", "10 retos", vm.challengesDone >= 10),
        ]
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
            ForEach(list, id: \.1) { symbol, name, earned in
                VStack(spacing: 8) {
                    Image(systemName: symbol).font(.system(size: 26)).foregroundStyle(earned ? C.accentText : C.muted).opacity(earned ? 1 : 0.25)
                    Text(name).font(.system(size: 12, weight: .semibold)).foregroundStyle(earned ? C.text : C.faint)
                }
                .frame(maxWidth: .infinity).padding(.vertical, 16).padding(.horizontal, 8)
                .background(C.surface, in: RoundedRectangle(cornerRadius: R.card, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: R.card, style: .continuous).stroke(earned ? C.accent : C.line))
                .accessibilityElement(children: .combine)
                .accessibilityValue(earned ? "Obtenida" : "Bloqueada")
            }
        }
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
                        Avatar(name: p.nombre, url: p.photoURL, size: 80)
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
                    stats: [(formatCount(posts.count), "Logros"), (formatCount(vm.followers), "Seguidores"), (formatCount(p.puntos), "Puntos")]
                ) {
                    Button(action: vm.follow) {
                        if vm.busyFollow { ProgressView() } else { Text(isFollowing ? "Siguiendo" : "Seguir") }
                    }
                    .buttonStyle(.pill(isFollowing ? .secondary : .primary, height: 44))
                    .disabled(vm.busyFollow)
                }
                AxisBars(title: "Sus 6 ejes", percents: percents).padding(.horizontal, 14)
                Text("Logros").font(.system(size: 15, weight: .bold)).foregroundStyle(C.text).padding(.horizontal, 14).padding(.top, 6)
                if posts.isEmpty { EmptyText(text: "Todavía no comparte logros.") }
                ForEach(posts) { post in
                    PostCard(
                        post: post, liked: vm.liked.contains(post.id), isMine: false, isFollowing: isFollowing, linkAuthor: false,
                        onLike: { vm.toggleLike(post) }, onFollow: vm.follow, onMore: { moderation.openPostMenu(post) }
                    )
                }
            }
            .padding(.bottom, 30)
        }
        .onAppear { vm.refreshLikes(posts) }
        .onChange(of: posts.map(\.id)) { _ in vm.refreshLikes(posts) }
    }
}

// MARK: - Ajustes

struct SettingsScreen: View {
    @EnvironmentObject var session: Session
    @StateObject var vm = SettingsHandler()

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
            .card(border: Color(hex: 0x4A2226), padding: 16)
        } else {
            Button { vm.deleteOpen = true } label: { Label("Eliminar cuenta", systemImage: "trash") }
                .font(.system(size: 15, weight: .semibold)).foregroundStyle(C.danger)
                .frame(maxWidth: .infinity, minHeight: 44)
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
