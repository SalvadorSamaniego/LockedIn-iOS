import SwiftUI

/// Encabezado de pantallas apiladas: volver · título · acción opcional.
struct StackHeader<Trailing: View>: View {
    @EnvironmentObject var router: Router
    let title: String
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        HStack(spacing: 4) {
            Button { router.back() } label: {
                Image(systemName: "chevron.left").font(.system(size: 20, weight: .semibold)).foregroundStyle(C.text).frame(width: 44, height: 44)
            }
            .accessibilityLabel("Volver")
            Text(title).font(.system(size: 16, weight: .bold)).foregroundStyle(C.text).lineLimit(1)
            Spacer()
            trailing()
        }
        .padding(.horizontal, 6)
        .frame(height: 52)
        .overlay(alignment: .bottom) { Rectangle().fill(C.line).frame(height: 1) }
    }
}

extension StackHeader where Trailing == EmptyView {
    init(_ title: String) { self.init(title: title) { EmptyView() } }
}

// MARK: - Inicio

struct HomeScreen: View {
    @EnvironmentObject var session: Session
    @EnvironmentObject var router: Router
    @StateObject var vm = HomeHandler()
    @StateObject var moderation = ModerationController()
    @ObservedObject var favorites = QuoteFavorites.shared
    @State private var sharing: DailyQuote?
    @State private var savedOpen = false
    @StateObject var insights = InsightsHandler()
    @ObservedObject var focus = FocusTimer.shared
    @State private var streakOpen = false
    @State private var clock = Date()
    private let tick = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        let profile = session.profile
        let paused = rachaEnPausa(profile)
        let forgotten = insights.forgotten(profile)
        let axis = vm.dailyAxis(profile)
        let daily = dailyChallenges[axis]!
        let done = profile?.retoDelDia == dayKey()
        let quote = DailyQuotes.forDate()
        let purpose = profile?.proposito.trimmingCharacters(in: .whitespaces) ?? ""
        let racha = effectiveStreak(profile)
        let posts = vm.visible(myUid: session.uid, following: session.following, blocked: session.blocked)

        VStack(spacing: 0) {
            HStack(spacing: 2) {
                LockedInLogo(size: 30)
                Text("Locked In").font(.display(20)).foregroundStyle(C.text).padding(.leading, 6)
                Spacer()
                Button { streakOpen = true } label: {
                    Label("\(racha)", systemImage: paused ? "snowflake" : "flame.fill")
                        .font(.system(size: 13, weight: .bold)).foregroundStyle(C.text)
                        .labelStyle(StreakLabelStyle(tint: paused ? C.navyText : nil))
                        .padding(.horizontal, 10).frame(height: 30).background(C.surface2, in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Racha de \(racha) días" + (paused ? ", en pausa" : ""))
                Button { router.push(.notificaciones) } label: {
                    Image(systemName: "heart").font(.system(size: 22)).foregroundStyle(C.text).frame(width: 44, height: 44)
                        .overlay(alignment: .topTrailing) {
                            if session.unreadNotifications > 0 {
                                Circle().fill(C.like).frame(width: 9, height: 9).overlay(Circle().stroke(.black, lineWidth: 2)).offset(x: -9, y: 9)
                            }
                        }
                }
                .accessibilityLabel("Notificaciones")
                Button { Alerts.show("Mensajes", "La bandeja de mensajes estará disponible próximamente.") } label: {
                    Image(systemName: "paperplane").font(.system(size: 21)).foregroundStyle(C.text).frame(width: 44, height: 44)
                }
                .accessibilityLabel("Mensajes")
            }
            .padding(.leading, 14).padding(.trailing, 6).frame(height: 54)

            UnderlineTabs(options: FeedMode.allCases, selection: $vm.mode) { $0.rawValue }

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    if vm.mode == .inicio {
                        QuoteCard(
                            quote: quote,
                            saved: favorites.isSaved(quote.id),
                            savedCount: favorites.ids.count,
                            onSave: { favorites.toggle(quote.id) },
                            onShare: { sharing = quote },
                            onOpenSaved: { savedOpen = true }
                        )
                        .padding(.horizontal, 14).padding(.top, 14)

                        HStack(spacing: 12) {
                            Image(systemName: axis.symbol).font(.system(size: 20)).foregroundStyle(axis.color)
                                .frame(width: 44, height: 44).background(C.surface2, in: Circle())
                            VStack(alignment: .leading, spacing: 3) {
                                Text("Reto del día · \(axis.label)").eyebrow()
                                Text(daily.title).font(.system(size: 15, weight: .bold)).foregroundStyle(C.text)
                                Text(done ? "Cumplido. +5 puntos y tu racha sigue viva." : daily.detail).font(.system(size: 13)).foregroundStyle(C.muted)
                            }
                            Spacer()
                            Button(action: vm.completeDaily) {
                                Group {
                                    if vm.savingDaily { ProgressView().tint(.white) } else { Image(systemName: done ? "checkmark" : "plus").font(.system(size: 18, weight: .bold)) }
                                }
                                .foregroundStyle(.white).frame(width: 44, height: 44).background(done ? C.accentDeep : C.accent, in: Circle())
                            }
                            .disabled(done || vm.savingDaily)
                            .accessibilityLabel("Cumplir reto del día")
                        }
                        .card(background: done ? C.accentDeep : C.surface, border: done ? C.accent : C.line, padding: 14)
                        .padding(.horizontal, 14)

                        if let forgotten {
                            ForgottenAxisCard(
                                forgotten: forgotten,
                                creating: insights.creatingChallenge,
                                onStart: { insights.startForgottenChallenge(forgotten) { router.retos() } },
                                onDismiss: { withAnimation { insights.dismissForgotten() } }
                            )
                            .padding(.horizontal, 14)
                            .transition(.opacity)
                        }
                        if insights.summaryPending {
                            WeeklySummaryTeaser(summary: insights.lastWeek) { router.push(.resumen) }
                                .padding(.horizontal, 14)
                        }
                        FocusTeaser(running: focus.session.map { formatClock($0.remaining(clock)) }) { router.push(.enfoque) }
                            .padding(.horizontal, 14)

                        VStack(alignment: .leading, spacing: 14) {
                            SectionTitle(title: "Mis 6 ejes") {
                                Button("Ver todos") { router.ejes() }.font(.system(size: 14, weight: .semibold)).foregroundStyle(C.accentText)
                            }
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 4) {
                                    ForEach(Axis.allCases) { a in
                                        VStack(spacing: 4) {
                                            AxisRing(axis: a, percent: profile?.pct(a) ?? 0, size: 66)
                                            Text(a.label).font(.system(size: 12)).foregroundStyle(C.text)
                                            Text("\(profile?.pct(a) ?? 0)%").font(.system(size: 11)).foregroundStyle(C.muted)
                                        }
                                        .frame(width: 72)
                                    }
                                }
                            }
                            Button { router.select(.perfil) } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: "scope").font(.system(size: 22)).foregroundStyle(C.accentText)
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text("Centro · Mi propósito").eyebrow()
                                        Text(purpose.isEmpty ? "Define tu propósito — toca para escribirlo." : purpose)
                                            .font(.system(size: 14, weight: .semibold)).foregroundStyle(purpose.isEmpty ? C.muted : C.text)
                                            .italic(purpose.isEmpty).multilineTextAlignment(.leading)
                                    }
                                    Spacer()
                                    Image(systemName: "chevron.right").foregroundStyle(C.faint)
                                }
                                .card(R.tile, padding: 14)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 14).padding(.top, 10)
                    }

                    Text(vm.mode == .siguiendo ? "De quienes sigues" : vm.mode == .descubrir ? "Descubre gente nueva" : "Comunidad")
                        .font(.system(size: 15, weight: .bold)).foregroundStyle(C.text)
                        .padding(.horizontal, 14).padding(.top, 12)

                    if vm.loading {
                        LoadingView()
                    } else if !vm.error.isEmpty {
                        EmptyText(text: vm.error)
                    } else if posts.isEmpty {
                        VStack(spacing: 10) {
                            LockedInLogo(size: 72).frame(width: 110, height: 110).background(C.surface, in: Circle())
                            Text(vm.mode == .siguiendo ? "Tu círculo" : vm.mode == .descubrir ? "Nada nuevo por ahora" : "Tu historia empieza aquí").eyebrow()
                            Text(vm.mode == .siguiendo ? "Rodéate bien." : "Haz que cuente.").font(.display(26)).foregroundStyle(C.text)
                            Text(vm.mode == .siguiendo ? "Sigue a personas que te inspiren desde Inicio o Descubrir." : "Cada avance, por pequeño que sea, te acerca a tu propósito.")
                                .font(.system(size: 14)).foregroundStyle(C.muted).multilineTextAlignment(.center)
                            Button("Publica tu primer logro") { router.publicar() }.buttonStyle(.pill()).padding(.top, 8)
                        }
                        .padding(.horizontal, 28).padding(.vertical, 20)
                    } else {
                        ForEach(posts) { post in
                            PostCard(
                                post: post, liked: vm.liked.contains(post.id), isMine: post.authorUid == session.uid,
                                isFollowing: session.following.contains(post.authorUid),
                                onLike: { vm.toggleLike(post) }, onFollow: { toggleFollow(post.authorUid) },
                                onMore: { moderation.openPostMenu(post) }
                            )
                        }
                    }
                }
                .padding(.bottom, 110)
            }
        }
        .sheetMenu($moderation.menu)
        .sheet(item: $sharing) { QuoteShareView(quote: $0) }
        .sheet(isPresented: $savedOpen) {
            SavedQuotesSheet(onShare: { q in
                savedOpen = false
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { sharing = q }
            })
            .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $streakOpen) {
            ShareCardScreen(
                title: "Mi racha en Locked In",
                text: "Llevo \(racha) \(racha == 1 ? "día" : "días") de racha en Locked In 🔥 Nivel \(levelFor(profile?.puntos ?? 0).name). Seis ejes. Un propósito."
            ) {
                StreakShareCard(
                    name: profile?.nombre.isEmpty == false ? profile!.nombre : (session.actor?.name ?? "Yo"),
                    racha: racha,
                    level: levelFor(profile?.puntos ?? 0).name,
                    percents: Dictionary(uniqueKeysWithValues: Axis.allCases.map { ($0, profile?.pct($0) ?? 0) })
                )
            }
        }
        .onReceive(tick) { date in if focus.session?.paused == false { clock = date } }
        .onAppear { vm.start(); favorites.load(uid: session.uid); insights.start(uid: session.uid) }
        .onChange(of: session.following) { vm.updateFriends($0) }
        .onChange(of: session.uid) { favorites.load(uid: $0); insights.start(uid: $0) }
    }
}

/// Frase del día: la misma todo el día; cambia al día siguiente. Tarjeta editorial con el color
/// del eje que toca hoy, comilla grande de fondo y la semana de ejes abajo.
struct QuoteCard: View {
    let quote: DailyQuote
    let saved: Bool
    let savedCount: Int
    let onSave: () -> Void
    let onShare: () -> Void
    let onOpenSaved: () -> Void

    private var weekday: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "es_MX")
        f.dateFormat = "EEEE"
        return f.string(from: Date()).capitalized
    }

    /// 0 = lunes … 6 = domingo
    private var todayIndex: Int { (Calendar.current.component(.weekday, from: Date()) + 5) % 7 }

    var body: some View {
        let tint = quote.category.color
        let shape = RoundedRectangle(cornerRadius: R.post, style: .continuous)
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Label(quote.category.label.uppercased(), systemImage: quote.category.symbol)
                    .font(.system(size: 11, weight: .bold)).tracking(1.2).foregroundStyle(tint)
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .background(tint.opacity(0.16), in: Capsule())
                Text("Frase de hoy · \(weekday)").font(.system(size: 12, weight: .semibold)).foregroundStyle(C.muted)
            }
            Text(quote.text).font(.display(23, .semibold)).foregroundStyle(C.text).fixedSize(horizontal: false, vertical: true)
            if !quote.author.isEmpty {
                HStack(spacing: 8) {
                    Rectangle().fill(tint).frame(width: 18, height: 2)
                    Text(quote.author).font(.system(size: 13, weight: .semibold)).foregroundStyle(tint)
                }
            }
            HStack(spacing: 5) {
                // La semana de ejes: cada día toca uno; el de hoy resaltado.
                ForEach(Array(QuoteCategory.allCases.enumerated()), id: \.offset) { index, c in
                    Circle().fill(index == todayIndex ? c.color : c.color.opacity(0.35))
                        .frame(width: index == todayIndex ? 10 : 6, height: index == todayIndex ? 10 : 6)
                }
                if savedCount > 0 {
                    Button("Guardadas (\(savedCount))", action: onOpenSaved)
                        .font(.system(size: 12, weight: .semibold)).foregroundStyle(C.accentText).padding(.leading, 6)
                }
                Spacer()
                action(saved ? "bookmark.fill" : "bookmark", saved ? "Quitar de guardadas" : "Guardar", saved ? tint : C.text, onSave)
                action("square.and.arrow.up", "Compartir", C.text, onShare)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(alignment: .topTrailing) {
            Text("\u{201C}").font(.display(120)).foregroundStyle(tint.opacity(0.18)).padding(.trailing, 14).offset(y: -30)
                .accessibilityHidden(true)
        }
        .background(LinearGradient(colors: [tint.opacity(0.22), C.surface, C.surface], startPoint: .top, endPoint: .bottom), in: shape)
        .clipShape(shape)
        .overlay(shape.stroke(tint.opacity(0.35)))
        .animation(.spring(response: 0.3, dampingFraction: 0.8), value: saved)
    }

    private func action(_ symbol: String, _ label: String, _ color: Color, _ run: @escaping () -> Void) -> some View {
        Button(action: run) {
            Image(systemName: symbol).font(.system(size: 17, weight: .semibold)).foregroundStyle(color)
                .frame(width: 40, height: 40).background(C.surface2, in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

/// Lista de frases guardadas.
struct SavedQuotesSheet: View {
    @ObservedObject var favorites = QuoteFavorites.shared
    let onShare: (DailyQuote) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Frases guardadas").font(.system(size: 17, weight: .bold)).foregroundStyle(C.text)
                .padding(.horizontal, 16).padding(.top, 20).padding(.bottom, 12)
            if favorites.quotes.isEmpty {
                Text("Aún no guardas frases. Toca Guardar en la frase del día.")
                    .font(.system(size: 14)).foregroundStyle(C.muted).padding(16)
                Spacer()
            } else {
                ScrollView {
                    VStack(spacing: 10) {
                        ForEach(favorites.quotes) { q in
                            VStack(alignment: .leading, spacing: 8) {
                                Label(q.category.label, systemImage: q.category.symbol).eyebrow(q.category.color)
                                Text(q.text).font(.system(size: 15, weight: .semibold)).foregroundStyle(C.text)
                                if !q.author.isEmpty {
                                    Text("— \(q.author)").font(.system(size: 12)).foregroundStyle(C.muted)
                                }
                                HStack(spacing: 16) {
                                    Button { onShare(q) } label: { Label("Compartir", systemImage: "square.and.arrow.up") }
                                    Button { favorites.toggle(q.id) } label: { Label("Quitar", systemImage: "bookmark.slash") }
                                }
                                .font(.system(size: 13, weight: .semibold)).foregroundStyle(C.muted)
                            }
                            .card(padding: 14)
                        }
                    }
                    .padding(.horizontal, 16).padding(.bottom, 24)
                }
            }
        }
        .background(C.bg.ignoresSafeArea())
    }
}

/// Ícono de llama naranja con el número de la racha.
struct StreakLabelStyle: LabelStyle {
    /// Color del ícono; por defecto la llama naranja (azul si la racha está congelada).
    var tint: Color? = nil

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 4) {
            configuration.icon.foregroundStyle(tint ?? C.flame)
            configuration.title
        }
    }
}

// MARK: - Detalle de logro

struct PostDetailScreen: View {
    @EnvironmentObject var session: Session
    @EnvironmentObject var router: Router
    @StateObject var vm: PostDetailHandler
    @StateObject var moderation = ModerationController()

    init(postId: String) { _vm = StateObject(wrappedValue: PostDetailHandler(postId: postId)) }

    var body: some View {
        let comments = vm.comments.filter { !session.blocked.contains($0.authorUid) }
        VStack(spacing: 0) {
            StackHeader("Logro")
            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    if vm.missing {
                        EmptyText(text: "Esta publicación ya no está disponible.")
                    } else if let post = vm.post {
                        PostCard(
                            post: post, liked: vm.liked, isMine: post.authorUid == session.uid,
                            isFollowing: session.following.contains(post.authorUid),
                            onLike: vm.toggleLike, onFollow: { toggleFollow(post.authorUid) },
                            onMore: { moderation.openPostMenu(post) { router.back() } }
                        )
                        .padding(.top, 12)
                        Text("Comentarios · \(comments.count)").font(.system(size: 15, weight: .bold)).foregroundStyle(C.text)
                            .padding(.horizontal, 14).padding(.top, 12)
                        if comments.isEmpty { EmptyText(text: "Sé el primero en reconocer este avance.") }
                        ForEach(comments) { comment in
                            HStack(alignment: .top, spacing: 12) {
                                Button { router.user(comment.authorUid) } label: { Avatar(name: comment.authorName, url: comment.authorPhotoURL, size: 32) }
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 6) {
                                        Button { router.user(comment.authorUid) } label: {
                                            Text(comment.authorName).font(.system(size: 14, weight: .semibold)).foregroundStyle(C.text).lineLimit(1)
                                        }
                                        .buttonStyle(.plain)
                                        Text(timeAgo(comment.createdAt)).font(.system(size: 12)).foregroundStyle(C.faint)
                                    }
                                    Text(comment.text).font(.system(size: 14)).foregroundStyle(C.text)
                                }
                                Spacer()
                                Button { moderation.openCommentMenu(comment, postId: vm.postId) { vm.deleteComment(comment.id) } } label: {
                                    Image(systemName: "ellipsis").foregroundStyle(C.muted).frame(width: 36, height: 36)
                                }
                                .accessibilityLabel("Opciones del comentario")
                            }
                            .padding(.leading, 14).padding(.trailing, 6).padding(.vertical, 6)
                        }
                    } else {
                        LoadingView()
                    }
                }
                .padding(.bottom, 20)
            }
            HStack(spacing: 10) {
                Avatar(name: session.profile?.nombre ?? "", url: session.profile?.photoURL ?? "", size: 34)
                TextField("Escribe algo que sume…", text: $vm.text, axis: .vertical)
                    .lineLimit(1...4).font(.system(size: 14)).foregroundStyle(C.text)
                    .padding(.horizontal, 16).padding(.vertical, 11)
                    .overlay(Capsule().stroke(C.line))
                Button(action: vm.send) {
                    if vm.sending { ProgressView() } else { Text("Publicar").font(.system(size: 14, weight: .bold)) }
                }
                .foregroundStyle(C.accentText)
                .disabled(vm.text.trimmingCharacters(in: .whitespaces).isEmpty || vm.sending)
            }
            .padding(.horizontal, 14).padding(.vertical, 10)
            .overlay(alignment: .top) { Rectangle().fill(C.line).frame(height: 1) }
        }
        .background(C.bg)
        .sheetMenu($moderation.menu)
    }
}

// MARK: - Notificaciones

struct NotificationsScreen: View {
    @EnvironmentObject var session: Session
    @EnvironmentObject var router: Router
    @StateObject var vm = NotificationsHandler()

    var body: some View {
        let visible = vm.items.filter { !session.blocked.contains($0.fromUid) }
        let unread = visible.filter { !$0.read }
        let older = visible.filter { $0.read }
        VStack(spacing: 0) {
            StackHeader(title: "Notificaciones") {
                if !unread.isEmpty {
                    Button("Marcar todas") { vm.markRead(unread.map(\.id)) }.font(.system(size: 14, weight: .semibold)).foregroundStyle(C.accentText).padding(.trailing, 8)
                }
            }
            if vm.loading {
                LoadingView()
                Spacer()
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        if !vm.error.isEmpty { EmptyText(text: vm.error) }
                        if !unread.isEmpty { group("Nuevas · \(unread.count)") }
                        ForEach(unread) { row($0) }
                        if !older.isEmpty { group("Anteriores") }
                        ForEach(older) { row($0) }
                        if vm.error.isEmpty && visible.isEmpty {
                            VStack(spacing: 8) {
                                Image(systemName: "bell").font(.system(size: 36)).foregroundStyle(C.muted)
                                Text("Todavía no hay nada aquí").font(.system(size: 17, weight: .bold)).foregroundStyle(C.text)
                                Text("Cuando alguien le dé like a tus logros, los comente, te siga o se una a tus retos, lo verás aquí.")
                                    .font(.system(size: 13)).foregroundStyle(C.muted).multilineTextAlignment(.center)
                            }
                            .padding(.horizontal, 32).padding(.top, 60).frame(maxWidth: .infinity)
                        }
                    }
                }
            }
        }
        .background(C.bg)
    }

    private func group(_ title: String) -> some View {
        Text(title).font(.system(size: 16, weight: .bold)).foregroundStyle(C.text).padding(.horizontal, 16).padding(.top, 16).padding(.bottom, 8)
    }

    private func row(_ n: AppNotification) -> some View {
        Button {
            if !n.read { vm.markRead([n.id]) }
            if !n.postId.isEmpty { router.push(.post(n.postId)) }
            else if !n.challengeId.isEmpty { router.push(.reto(n.challengeId, nuevo: false)) }
            else { router.user(n.fromUid) }
        } label: {
            HStack(spacing: 12) {
                Circle().fill(n.read ? .clear : C.accentText).frame(width: 8, height: 8)
                Avatar(name: n.fromName, url: n.fromPhotoURL, size: 44)
                    .overlay(alignment: .bottomTrailing) {
                        Image(systemName: n.type.symbol).font(.system(size: 10, weight: .bold)).foregroundStyle(.white)
                            .frame(width: 22, height: 22).background(Color(hex: n.type.tint), in: Circle())
                            .overlay(Circle().stroke(.black, lineWidth: 2)).offset(x: 4, y: 4)
                    }
                VStack(alignment: .leading, spacing: 2) {
                    (Text(n.fromName).fontWeight(.bold) + Text(" \(n.message) ") + Text(timeAgo(n.createdAt)).foregroundColor(C.faint))
                        .font(.system(size: 14)).foregroundStyle(C.text).multilineTextAlignment(.leading)
                    Text(n.detail).font(.system(size: 13)).foregroundStyle(C.muted).lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16).padding(.vertical, 10)
            .background(n.read ? Color.clear : C.surface)
        }
        .buttonStyle(.plain)
    }
}
