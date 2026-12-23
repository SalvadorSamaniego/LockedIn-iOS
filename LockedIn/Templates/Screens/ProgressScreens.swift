import SwiftUI

// MARK: - Avances (Metas · Retos · 6 Ejes)

struct ProgressScreen: View {
    @EnvironmentObject var router: Router
    @StateObject var goals = GoalsHandler()
    @StateObject var challenges = ChallengesHandler()
    @StateObject var axes = AxesHandler()

    var body: some View {
        VStack(spacing: 0) {
            UnderlineTabs(options: ProgressSegment.allCases, selection: $router.progress) { $0.rawValue }
                .padding(.top, 6)
            switch router.progress {
            case .metas: GoalsTab(vm: goals)
            case .retos: ChallengesTab(vm: challenges)
            case .ejes: AxesTab(vm: axes)
            }
        }
        .background(C.bg)
        .sheet(isPresented: $goals.formOpen, onDismiss: { goals.closeForm() }) { GoalForm(vm: goals) }
        .sheet(isPresented: $challenges.formOpen) { ChallengeForm(vm: challenges) { router.push(.reto($0, nuevo: true)) } }
        .sheet(item: $axes.selected) { AxisProgressSheet(vm: axes, axis: $0) }
        .sheet(item: $challenges.achievement) { AchievementShareView(achievement: $0) }
        .onAppear(perform: openPendingForms)
        .onChange(of: router.openGoalForm) { _ in openPendingForms() }
        .onChange(of: router.openChallengeForm) { _ in openPendingForms() }
    }

    private func openPendingForms() {
        if router.openGoalForm { router.openGoalForm = false; goals.formOpen = true }
        if router.openChallengeForm { router.openChallengeForm = false; challenges.formOpen = true }
    }
}

private struct HeaderRow: View {
    let eyebrow: String
    let title: String
    let action: String
    let onAction: () -> Void

    var body: some View {
        HStack(alignment: .bottom) {
            ScreenTitle(eyebrow: eyebrow, title: title)
            Spacer()
            Button(action: onAction) { Label(action, systemImage: "plus") }
                .buttonStyle(.pill(.secondary, height: 40, full: false))
        }
    }
}

// MARK: Metas

private struct GoalsTab: View {
    @EnvironmentObject var session: Session
    @ObservedObject var vm: GoalsHandler

    var body: some View {
        let profile = session.profile
        let list = vm.visibleGoals
        ZStack(alignment: .bottomTrailing) {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    HeaderRow(eyebrow: "Un paso a la vez", title: "Mis Metas", action: "Nueva meta") { vm.formOpen = true }
                    HStack(spacing: 12) {
                        Image(systemName: "flame.fill").font(.system(size: 22)).foregroundStyle(C.flame)
                            .frame(width: 44, height: 44).background(C.peach, in: Circle())
                        VStack(alignment: .leading, spacing: 3) {
                            Text(rachaEnRiesgo(profile) ? "Racha en riesgo" : "Racha activa").font(.system(size: 15, weight: .bold)).foregroundStyle(C.text)
                            Label(comodinDisponible(profile) ? "Comodín de la semana disponible" : "Comodín usado esta semana", systemImage: "shield")
                                .font(.system(size: 13)).foregroundStyle(C.muted)
                        }
                        Spacer()
                        (Text("\(effectiveStreak(profile))").font(.display(26)) + Text(" días").font(.system(size: 13, weight: .semibold)).foregroundColor(C.muted))
                            .foregroundStyle(C.text)
                    }
                    .card(padding: 14)
                    ChipTabs(options: GoalTab.allCases, selection: $vm.tab) { $0.rawValue }
                    SectionTitle(title: vm.tab.rawValue) {
                        Text("\(list.count) \(list.count == 1 ? "meta" : "metas")").font(.system(size: 13)).foregroundStyle(C.muted)
                    }
                    if list.isEmpty {
                        EmptyCard(symbol: "scope", title: vm.tab == .activas ? "Sin metas activas" : "Nada por aquí",
                                  text: "Convierte una intención en pasos concretos con una nueva meta.")
                    }
                    ForEach(list) { GoalCard(goal: $0, vm: vm) }
                }
                .padding(.horizontal, 14).padding(.top, 16).padding(.bottom, 170)
            }
            FloatingAddButton(label: "Nueva meta") { vm.formOpen = true }
        }
        .overlay(alignment: .top) {
            if vm.confetti {
                Label("¡Paso completado! +5 pts", systemImage: "sparkles")
                    .font(.system(size: 14, weight: .bold)).foregroundStyle(C.onPrimaryContainer)
                    .padding(.horizontal, 18).frame(height: 44).background(C.primaryContainer, in: Capsule())
                    .padding(.top, 12).transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.spring(), value: vm.confetti)
    }
}

private struct GoalCard: View {
    let goal: Goal
    @ObservedObject var vm: GoalsHandler

    var body: some View {
        let color = goal.axis.color
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Image(systemName: goal.axis.symbol).font(.system(size: 20)).foregroundStyle(color)
                    .frame(width: 44, height: 44).background(C.surface2, in: Circle())
                VStack(alignment: .leading, spacing: 3) {
                    Text(goal.name).font(.system(size: 16, weight: .bold)).foregroundStyle(C.text)
                    Text("\(goal.axis.label) · Límite \(deadlineLabel(goal.deadline))").font(.system(size: 13)).foregroundStyle(C.muted)
                }
                Spacer()
                ShareLink(item: "Mi meta en Locked In: \(goal.name) — \(goal.progress)% (\(goal.doneSteps)/\(goal.steps.count) pasos)") {
                    Image(systemName: "square.and.arrow.up").font(.system(size: 17)).foregroundStyle(C.muted).frame(width: 40, height: 40)
                }
                .accessibilityLabel("Compartir meta")
            }
            HStack(alignment: .firstTextBaseline) {
                Text("\(goal.progress)%").font(.display(30)).foregroundStyle(color)
                Spacer()
                Text("\(goal.doneSteps)/\(goal.steps.count) pasos").font(.system(size: 13, weight: .semibold)).foregroundStyle(C.muted)
            }
            ProgressBar(percent: goal.progress, color: color)
            VStack(spacing: 0) {
                ForEach(goal.steps) { step in
                    Button { vm.toggleStep(goalId: goal.id, stepId: step.id) } label: {
                        HStack(spacing: 12) {
                            CheckCircle(on: step.done, size: 22)
                            Text(step.label).font(.system(size: 14)).foregroundStyle(step.done ? C.faint : C.text).strikethrough(step.done)
                            Spacer()
                        }
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(step.done ? .isSelected : [])
                }
            }
            .padding(.top, 4)
            .overlay(alignment: .top) { Rectangle().fill(C.line).frame(height: 1) }
        }
        .card(padding: 16)
    }
}

private struct GoalForm: View {
    @ObservedObject var vm: GoalsHandler

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                SheetHeader(eyebrow: "Diseña tu siguiente paso", title: "Nueva meta") { vm.closeForm() }
                FieldBox(label: "Nombre de la meta", text: $vm.name, placeholder: "Ej. Correr mi primer 10K")
                VStack(alignment: .leading, spacing: 8) { FieldLabel(text: "Eje"); AxisPicker(selection: $vm.axis) }
                FieldBox(label: "Fecha límite · DD/MM/AAAA", text: $vm.deadline, keyboard: .numbersAndPunctuation)
                FieldBox(label: "Pasos intermedios · uno por línea", text: $vm.stepsInput,
                         placeholder: "Definir el plan semanal\nCompletar el primer hito\nAlcanzar la meta", multiline: true, minHeight: 96)
                VStack(alignment: .leading, spacing: 8) {
                    FieldLabel(text: "Visibilidad")
                    HStack(spacing: 8) {
                        ForEach(GoalVisibility.allCases) { v in
                            Chip(label: v.rawValue, symbol: v == .publica ? "globe" : "lock", selected: vm.visibility == v, expand: true) { vm.visibility = v }
                        }
                    }
                }
                Button("Crear meta", action: vm.create).buttonStyle(.pill(height: 50))
            }
            .padding(.horizontal, 18).padding(.vertical, 20)
        }
        .background(C.sheet)
        .presentationDragIndicator(.visible)
    }
}

// MARK: Retos

private struct ChallengesTab: View {
    @EnvironmentObject var router: Router
    @ObservedObject var vm: ChallengesHandler

    var body: some View {
        let mine = vm.mine
        let mineIds = Set(vm.myChallenges.map(\.id))
        ZStack(alignment: .bottomTrailing) {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    HeaderRow(eyebrow: "Constancia en comunidad", title: "Retos", action: "Crear") { vm.formOpen = true }
                    if !vm.loadedMine {
                        LoadingView()
                    } else if !mine.isEmpty {
                        SectionTitle("Mis retos activos", subtitle: vm.pendingToday == 0 ? "Todo cumplido hoy" : "\(vm.pendingToday) pendiente\(vm.pendingToday == 1 ? "" : "s") hoy")
                        ForEach(mine) { c in
                            MyChallengeCard(challenge: c, busy: vm.busyId == c.id) { vm.checkIn(c) }
                        }
                    }
                    if vm.showPopular(.active) {
                        SectionTitle("Retos populares", subtitle: "Únete y compite en el ranking")
                        ForEach(vm.popular) { c in
                            PopularChallengeCard(challenge: c, joined: mineIds.contains(c.id), joining: vm.joiningId == c.id) { vm.join(c) }
                        }
                    }
                }
                .padding(.horizontal, 14).padding(.top, 16).padding(.bottom, 170)
            }
            FloatingAddButton(label: "Nuevo reto") { vm.formOpen = true }
        }
    }
}

/// Botón de check-in compartido por la tarjeta y el detalle.
struct CheckInButton: View {
    let challenge: MyChallenge
    let busy: Bool
    let action: () -> Void

    var body: some View {
        if challenge.finished {
            Label("Reto completado", systemImage: "trophy.fill").foregroundStyle(C.accentText)
                .font(.system(size: 15, weight: .bold)).frame(maxWidth: .infinity, minHeight: 46)
                .background(C.accentDeep, in: Capsule())
        } else if challenge.doneToday {
            Label("Día \(challenge.checkIns) cumplido · vuelve mañana", systemImage: "checkmark").foregroundStyle(C.accentText)
                .font(.system(size: 15, weight: .bold)).frame(maxWidth: .infinity, minHeight: 46)
                .background(C.surface2, in: Capsule())
        } else {
            Button(action: action) {
                if busy { ProgressView().tint(.white) } else { Text("Cumplí hoy · día \(challenge.checkIns + 1)") }
            }
            .buttonStyle(.pill(height: 46))
            .disabled(busy)
        }
    }
}

private struct MyChallengeCard: View {
    @EnvironmentObject var router: Router
    let challenge: MyChallenge
    let busy: Bool
    let onCheckIn: () -> Void

    var body: some View {
        let c = challenge
        let color = c.axis.color
        let pct = min(100, Int((Double(c.checkIns) / Double(max(c.durationDays, 1)) * 100).rounded()))
        VStack(alignment: .leading, spacing: 12) {
            Button { if c.shared { router.push(.reto(c.id, nuevo: false)) } } label: {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        AxisTag(axis: c.axis)
                        Spacer()
                        Text(c.hashtag).font(.system(size: 13, weight: .semibold)).foregroundStyle(C.muted)
                    }
                    Text(c.name).font(.system(size: 19, weight: .bold)).foregroundStyle(C.text)
                    if !c.info.description.isEmpty { Text(c.info.description).font(.system(size: 14)).foregroundStyle(C.muted) }
                    HStack(alignment: .firstTextBaseline) {
                        Text("Día \(c.checkIns) de \(c.durationDays)").eyebrow(C.muted)
                        Spacer()
                        Text("\(pct)%").font(.display(24)).foregroundStyle(color)
                    }
                    ProgressBar(percent: pct, color: color)
                    HStack(spacing: 12) {
                        Text(c.finished ? "Terminado" : "\(c.durationDays - c.checkIns) días para terminar").font(.system(size: 13)).foregroundStyle(C.muted)
                        Spacer()
                        Label("\(c.racha) seguidos", systemImage: "flame.fill").labelStyle(StreakLabelStyle())
                            .font(.system(size: 13, weight: .semibold)).foregroundStyle(C.text)
                        if c.shared { Text("Ranking").font(.system(size: 13, weight: .bold)).foregroundStyle(C.accentText) }
                    }
                }
            }
            .buttonStyle(.plain)
            CheckInButton(challenge: c, busy: busy, action: onCheckIn)
        }
        .card(padding: 16)
    }
}

private struct ChallengeForm: View {
    @ObservedObject var vm: ChallengesHandler
    let onCreatedPublic: (String) -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                SheetHeader(eyebrow: "Diseña tu siguiente meta", title: "Crear reto") { vm.formOpen = false }
                FieldBox(label: "Nombre del reto", text: $vm.name, placeholder: "Ej. Corre cada mañana")
                VStack(alignment: .leading, spacing: 8) { FieldLabel(text: "Elige un eje"); AxisPicker(selection: $vm.axis) }
                VStack(alignment: .leading, spacing: 8) {
                    FieldLabel(text: "Duración")
                    HStack(spacing: 8) {
                        ForEach([7, 14, 30, 60, 90], id: \.self) { d in
                            Chip(label: "\(d)d", selected: vm.duration == d, expand: true) { vm.duration = d }
                        }
                    }
                }
                FieldBox(label: "Descripción", text: $vm.description, placeholder: "¿Qué vas a lograr y cómo?", multiline: true, minHeight: 80)
                VStack(alignment: .leading, spacing: 8) {
                    FieldLabel(text: "Visibilidad")
                    HStack(spacing: 8) {
                        ForEach(ChallengeVisibility.allCases) { v in
                            Chip(label: v.rawValue, symbol: v == .publico ? "globe" : "lock", selected: vm.privacy == v, expand: true) { vm.privacy = v }
                        }
                    }
                    Text(vm.privacy == .publico
                         ? "Cualquiera puede unirse y verás un ranking con su avance. Después podrás invitar a tus amigos."
                         : "Solo tú lo verás. Ideal para hábitos personales.")
                        .font(.system(size: 13)).foregroundStyle(C.muted)
                }
                Button { vm.create(onCreatedPublic: onCreatedPublic) } label: {
                    if vm.creating { ProgressView().tint(.white) } else { Text("Crear reto") }
                }
                .buttonStyle(.pill(height: 50))
                .disabled(vm.creating)
            }
            .padding(.horizontal, 18).padding(.vertical, 20)
        }
        .background(C.sheet)
        .presentationDragIndicator(.visible)
    }
}

// MARK: 6 Ejes

private struct AxesTab: View {
    @EnvironmentObject var session: Session
    @ObservedObject var vm: AxesHandler

    var body: some View {
        let profile = session.profile
        let average = Axis.allCases.map { profile?.pct($0) ?? 0 }.reduce(0, +) / Axis.allCases.count
        let purpose = profile?.proposito.trimmingCharacters(in: .whitespaces) ?? ""
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    ScreenTitle(eyebrow: "Equilibrio hoy", title: "Mis 6 Ejes")
                    Spacer()
                    VStack(spacing: 0) {
                        Text("\(average)%").font(.display(22)).foregroundStyle(C.text)
                        Text("Prom.").font(.system(size: 11, weight: .semibold)).foregroundStyle(C.muted)
                    }
                    .frame(width: 68, height: 68).overlay(Circle().stroke(C.accent, lineWidth: 2))
                }
                VStack(spacing: 8) {
                    Image(systemName: "scope").font(.system(size: 28)).foregroundStyle(C.accentText)
                    Text("Mi propósito · El centro").eyebrow()
                    Text(purpose.isEmpty ? defaultPurpose : purpose).font(.system(size: 15, weight: .semibold)).foregroundStyle(C.text).multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity).card(padding: 18)
                ForEach(Axis.allCases) { axis in
                    let pct = profile?.pct(axis) ?? 0
                    let total = profile?.habits(axis).count ?? 0
                    let done = profile?.doneToday(axis).count ?? 0
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(spacing: 12) {
                            Image(systemName: axis.symbol).font(.system(size: 22)).foregroundStyle(axis.color)
                                .frame(width: 48, height: 48).background(C.surface2, in: Circle())
                            VStack(alignment: .leading, spacing: 2) {
                                Text(axis.label).font(.system(size: 17, weight: .bold)).foregroundStyle(C.text)
                                Text(axis.sub).font(.system(size: 13)).foregroundStyle(C.muted)
                            }
                            Spacer()
                            Text("\(pct)%").font(.display(30)).foregroundStyle(axis.color)
                        }
                        ProgressBar(percent: pct, color: axis.color)
                        Text(total == 0 ? axis.desc : "\(done) de \(total) hábitos cumplidos hoy")
                            .font(.system(size: 14)).foregroundStyle(total == 0 ? C.muted : C.text)
                        Button { vm.open(axis) } label: {
                            Label(total == 0 ? "Crear mis hábitos" : "Registrar avance", systemImage: total == 0 ? "plus" : "checklist")
                        }
                        .buttonStyle(.pill(.secondary, height: 44))
                    }
                    .card(padding: 16)
                }
            }
            .padding(.horizontal, 14).padding(.top, 16).padding(.bottom, 110)
        }
    }
}

/// Checklist de hábitos del eje: se palomea cada día y de ahí sale el %.
private struct AxisProgressSheet: View {
    @EnvironmentObject var session: Session
    @ObservedObject var vm: AxesHandler
    let axis: Axis

    var body: some View {
        let habits = session.profile?.habits(axis) ?? []
        let doneIds = session.profile?.doneToday(axis) ?? []
        let pct = session.profile?.pct(axis) ?? 0
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Hábitos de hoy · \(axis.label)").eyebrow()
                    Text(habits.isEmpty ? "Crea tus hábitos" : "¿Qué cumpliste hoy?").font(.display(24)).foregroundStyle(C.text)
                }
                if habits.isEmpty {
                    Text("Escribe lo que quieres cumplir cada día en \(axis.label). Tu % del eje es lo que palomees hoy y se reinicia cada día.")
                        .font(.system(size: 13)).foregroundStyle(C.muted)
                    FieldLabel(text: "Ideas para empezar")
                    FlowLayout {
                        ForEach(habitIdeas[axis] ?? [], id: \.self) { idea in
                            Chip(label: idea, symbol: "plus", selected: false) { vm.add(idea) }.disabled(vm.busy != nil)
                        }
                    }
                } else {
                    HStack(spacing: 12) {
                        ProgressBar(percent: pct, color: axis.color, height: 8)
                        Text("\(pct)%").font(.display(22)).foregroundStyle(axis.color)
                    }
                    VStack(spacing: 8) {
                        ForEach(habits) { habit in
                            let done = doneIds.contains(habit.id)
                            Button { vm.toggle(habit, done: !done) } label: {
                                HStack(spacing: 12) {
                                    if vm.busy == habit.id { ProgressView().tint(C.accentText).frame(width: 24, height: 24) }
                                    else { CheckCircle(on: done) }
                                    Text(habit.texto).font(.system(size: 15, weight: .semibold))
                                        .foregroundStyle(done ? C.accentText : C.text).strikethrough(done)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                    if vm.editing {
                                        Button { vm.remove(habit) } label: {
                                            Image(systemName: "xmark.circle.fill").font(.system(size: 20)).foregroundStyle(C.danger)
                                        }
                                        .accessibilityLabel("Quitar \(habit.texto)")
                                    }
                                }
                                .card(R.tile, background: done ? C.accentDeep : C.surface, border: done ? C.accent : C.line, padding: 14)
                            }
                            .buttonStyle(.plain)
                            .disabled(vm.editing || vm.busy != nil)
                            .accessibilityValue(done ? "Cumplido" : "Pendiente")
                            .animation(.spring(response: 0.3, dampingFraction: 0.8), value: done)
                        }
                    }
                    Button(vm.editing ? "Terminar de editar" : "Editar hábitos") { vm.editing.toggle() }
                        .font(.system(size: 14, weight: .semibold)).foregroundStyle(C.accentText)
                }
                if habits.count < maxHabits && (habits.isEmpty || vm.editing || habits.count < 3) {
                    HStack(alignment: .bottom, spacing: 8) {
                        FieldBox(label: "Nuevo hábito", text: $vm.newHabit, placeholder: "Ej. \(habitIdeas[axis]?.first ?? "")", limit: 60)
                        Button(vm.busy == "nuevo" ? "…" : "Agregar") { vm.add() }
                            .buttonStyle(.pill(height: 48, full: false))
                            .disabled(vm.newHabit.trimmingCharacters(in: .whitespaces).isEmpty || vm.busy != nil)
                    }
                }
                Text("Cada hábito cumplido suma 5 puntos y mantiene tu racha. Mañana empiezas de cero.")
                    .font(.system(size: 13)).foregroundStyle(C.muted)
                Button("Listo") { vm.selected = nil }.buttonStyle(.pill(.secondary, height: 46))
            }
            .padding(.horizontal, 18).padding(.top, 24).padding(.bottom, 24)
        }
        .background(C.sheet)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}

// MARK: - Detalle de reto

struct ChallengeDetailScreen: View {
    @EnvironmentObject var session: Session
    @EnvironmentObject var router: Router
    @StateObject var vm: ChallengeDetailHandler
    let nuevo: Bool

    init(challengeId: String, nuevo: Bool) {
        self.nuevo = nuevo
        _vm = StateObject(wrappedValue: ChallengeDetailHandler(id: challengeId))
    }

    private var inviteText: String {
        let name = vm.challenge?.info.name ?? "un reto"
        return "Te reto a unirte a \"\(name)\" en Locked In: lockedin://reto/\(vm.id)"
    }

    var body: some View {
        VStack(spacing: 0) {
            StackHeader(vm.challenge?.info.hashtag.isEmpty == false ? vm.challenge!.info.hashtag : "Reto")
            if vm.missing {
                EmptyText(text: "Este reto ya no está disponible.")
                Spacer()
            } else if let c = vm.challenge {
                content(c)
            } else {
                LoadingView()
                Spacer()
            }
        }
        .background(C.bg)
        .sheet(item: $vm.achievement) { AchievementShareView(achievement: $0) }
    }

    private func content(_ c: PublicChallenge) -> some View {
        let info = c.info
        let blocked = session.blocked
        let ranking = vm.participants.filter { !blocked.contains($0.uid) }
        let myRank = ranking.firstIndex { $0.uid == session.uid }.map { $0 + 1 }
        return ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if nuevo {
                    HStack(spacing: 12) {
                        Image(systemName: "party.popper").font(.system(size: 20)).foregroundStyle(C.accentText)
                        Text("¡Reto creado! Invita a tus amigos para competir en el ranking.").font(.system(size: 14, weight: .semibold)).foregroundStyle(C.text)
                    }
                    .card(background: C.accentDeep, border: C.accent, padding: 14)
                }
                VStack(alignment: .leading, spacing: 12) {
                    AxisTag(axis: info.axis)
                    Text(info.name).font(.display(26)).foregroundStyle(C.text)
                    if !info.description.isEmpty { Text(info.description).font(.system(size: 15)).foregroundStyle(C.muted) }
                    HStack(spacing: 8) {
                        fact("\(info.durationDays)", "días")
                        fact("\(c.participantCount)", c.participantCount == 1 ? "participante" : "participantes")
                        fact("\(vm.doneToday)", "cumplieron hoy")
                    }
                    Text("Creado por \(c.creatorName)").font(.system(size: 12)).foregroundStyle(C.faint)
                }

                if let mine = vm.mine {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Text("Tu avance").eyebrow()
                            Spacer()
                            if let myRank { Text("#\(myRank) en el ranking").font(.system(size: 13, weight: .bold)).foregroundStyle(C.accentText) }
                        }
                        (Text("Día \(mine.checkIns) ").font(.display(30)) + Text("de \(mine.durationDays)").font(.system(size: 16, weight: .semibold)).foregroundColor(C.muted))
                            .foregroundStyle(C.text)
                        ProgressBar(percent: min(100, mine.checkIns * 100 / max(mine.durationDays, 1)))
                        CheckInButton(challenge: mine, busy: vm.busyId == mine.id) { vm.checkIn(mine) }
                        if mine.checkIns > 0 {
                            Button {
                                vm.achievement = challengeAchievement(mine, day: mine.checkIns, name: session.actor?.name)
                            } label: { Label("Compartir mi avance", systemImage: "square.and.arrow.up") }
                                .buttonStyle(.pill(.ghost, height: 40))
                        }
                    }
                    .card(padding: 16)
                } else {
                    Button(action: vm.join) {
                        if vm.joining { ProgressView().tint(.white) } else { Text("Unirme al reto") }
                    }
                    .buttonStyle(.pill(height: 50))
                    .disabled(vm.joining)
                }

                ShareLink(item: inviteText) { Label("Retar a un amigo", systemImage: "paperplane").frame(maxWidth: .infinity) }
                    .buttonStyle(.pill(.outline, height: 46))

                Text("Ranking").font(.system(size: 17, weight: .bold)).foregroundStyle(C.text).padding(.top, 6)
                if ranking.isEmpty { EmptyText(text: "Nadie ha empezado todavía. ¡Sé el primero!") }
                VStack(spacing: 2) {
                    ForEach(Array(ranking.enumerated()), id: \.element.uid) { index, p in
                        rankRow(index, p, total: info.durationDays)
                    }
                }

                if vm.mine != nil {
                    Button("Salir del reto") { vm.leave { router.back() } }
                        .font(.system(size: 14, weight: .semibold)).foregroundStyle(C.danger)
                        .frame(maxWidth: .infinity, minHeight: 44).padding(.bottom, 24)
                }
            }
            .padding(.horizontal, 14).padding(.vertical, 16)
        }
    }

    private func fact(_ value: String, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.display(22)).foregroundStyle(C.text)
            Text(label).font(.system(size: 12)).foregroundStyle(C.muted).lineLimit(1).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 12).padding(.horizontal, 6)
        .background(C.surface2, in: RoundedRectangle(cornerRadius: R.tile, style: .continuous))
    }

    private func rankRow(_ index: Int, _ p: Participant, total: Int) -> some View {
        let me = p.uid == session.uid
        let friend = session.following.contains(p.uid)
        let medals: [UInt32] = [0xE3B341, 0xC0C0C0, 0xC08457]
        let tag = me ? " · Tú" : (friend ? " · Sigues" : "")
        let sub = "Día \(p.checkIns)/\(total)" + (p.racha > 1 ? " · \(p.racha) seguidos" : "") + (p.lastCheckIn == dayKey() ? " · hoy" : "")
        return Button { router.user(p.uid) } label: {
            HStack(spacing: 12) {
                if index < 3 {
                    Text("\(index + 1)").font(.system(size: 12, weight: .heavy)).foregroundStyle(.black)
                        .frame(width: 26, height: 26).background(Color(hex: medals[index]), in: Circle())
                } else {
                    Text("\(index + 1)").font(.system(size: 14, weight: .bold)).foregroundStyle(C.faint).frame(width: 26)
                }
                Avatar(name: p.nombre, url: p.photoURL, size: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text(p.nombre + tag).font(.system(size: 14, weight: .semibold)).foregroundStyle(C.text).lineLimit(1)
                    Text(sub).font(.system(size: 12)).foregroundStyle(C.muted)
                }
                Spacer()
                ProgressBar(percent: min(100, p.checkIns * 100 / max(total, 1)), height: 4).frame(width: 56)
            }
            .padding(.horizontal, 12).padding(.vertical, 10)
            .background(me ? C.surface : .clear, in: RoundedRectangle(cornerRadius: R.tile, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}
