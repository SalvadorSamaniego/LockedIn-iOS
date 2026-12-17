import SwiftUI

struct LoginScreen: View {
    @StateObject var vm = LoginHandler()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: vm.registering ? 22 : 28) {
                VStack(spacing: 12) {
                    LockedInLogo(size: 72)
                        .frame(width: 96, height: 96)
                        .background(C.surface, in: Circle())
                        .overlay(Circle().stroke(C.line))
                    Text("LOCKED IN").font(.display(22)).tracking(6).foregroundStyle(C.text)
                    Text("COMPROMETIDO CON TU SIGUIENTE NIVEL").font(.system(size: 11, weight: .semibold)).tracking(1.5).foregroundStyle(C.faint)
                }
                .frame(maxWidth: .infinity)

                VStack(alignment: .leading, spacing: 8) {
                    Text(vm.registering ? "Empieza hoy" : "Bienvenido de nuevo").eyebrow()
                    Text(vm.registering ? "Crea tu cuenta." : "Vuelve a enfocarte.").font(.display(30)).foregroundStyle(C.text)
                    Text("Tu propósito al centro. Seis ejes en movimiento.").font(.system(size: 14)).foregroundStyle(C.muted)
                }

                VStack(spacing: 14) {
                    if vm.registering { FieldBox(label: "Nombre", text: $vm.name, placeholder: "Tu nombre") }
                    FieldBox(label: "Email", text: $vm.email, placeholder: "tu@email.com", keyboard: .emailAddress)
                    FieldBox(label: "Contraseña", text: $vm.password, placeholder: "••••••••", secure: true)
                    if vm.registering { FieldBox(label: "Confirmar contraseña", text: $vm.confirm, placeholder: "••••••••", secure: true) }
                }

                if !vm.error.isEmpty {
                    Text(vm.error).font(.system(size: 13)).foregroundStyle(C.danger)
                }

                Button {
                    vm.submit()
                } label: {
                    if vm.submitting { ProgressView().tint(.white) } else { Text(vm.registering ? "Crear cuenta" : "Entrar") }
                }
                .buttonStyle(.pill(height: 52))
                .disabled(vm.submitting)

                HStack(spacing: 4) {
                    Text(vm.registering ? "¿Ya tienes una cuenta?" : "¿Nuevo en Locked In?").foregroundStyle(C.muted)
                    Button(vm.registering ? "Entrar" : "Crear cuenta", action: vm.toggleMode).fontWeight(.bold).foregroundStyle(C.accentText)
                }
                .font(.system(size: 14))
                .frame(maxWidth: .infinity)

                Text("SEIS EJES. UN PROPÓSITO. TODOS LOS DÍAS.").font(.system(size: 11, weight: .semibold)).tracking(1.5).foregroundStyle(C.faint)
                    .frame(maxWidth: .infinity).padding(.top, 12)
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 40)
        }
        .scrollDismissesKeyboard(.interactively)
    }
}

struct WelcomeScreen: View {
    @StateObject var vm = WelcomeHandler()

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                if vm.step == 0 {
                    LockedInLogo(size: 28)
                } else {
                    Button { vm.back() } label: { Label("Atrás", systemImage: "chevron.left").font(.system(size: 15, weight: .semibold)) }
                        .foregroundStyle(C.text)
                }
                Spacer()
                Button("Omitir") { vm.finish(skip: true) }.foregroundStyle(C.muted).disabled(vm.saving)
            }
            .frame(height: 52)
            .padding(.horizontal, 16)

            HStack(alignment: .top, spacing: 8) {
                ForEach(Array(WelcomeHandler.steps.enumerated()), id: \.offset) { index, label in
                    VStack(alignment: .leading, spacing: 6) {
                        Capsule().fill(index <= vm.step ? C.text : C.line).frame(height: 3)
                        Text(label).font(.system(size: 11, weight: .semibold)).foregroundStyle(index == vm.step ? C.text : C.faint)
                    }
                }
            }
            .padding(.horizontal, 16)

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    switch vm.step {
                    case 0: purposeStep
                    case 1: axesStep
                    case 2: evaluationStep
                    case 3: communitiesStep
                    default: wakeStep
                    }
                }
                .padding(16)
                .padding(.top, 8)
            }

            VStack(spacing: 10) {
                if vm.step == 1 && vm.focus.isEmpty {
                    Text("Elige al menos un eje para continuar.").font(.system(size: 13)).foregroundStyle(C.muted)
                }
                Button(ctaLabel) { vm.next() }
                    .buttonStyle(.pill(height: 52))
                    .disabled(!vm.canContinue || vm.saving)
                    .opacity(vm.canContinue ? 1 : 0.45)
            }
            .padding(16)
            .overlay(alignment: .top) { Rectangle().fill(C.line).frame(height: 1) }
        }
    }

    private var ctaLabel: String {
        if vm.saving { return "Guardando…" }
        if vm.step == 3 && !vm.picked.isEmpty { return "Unirme y continuar (\(vm.picked.count))" }
        if vm.step < WelcomeHandler.steps.count - 1 { return "Continuar" }
        return "Empezar"
    }

    private func intro(_ eyebrow: String, _ title: String, _ body: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(eyebrow).eyebrow()
            Text(title).font(.display(28)).foregroundStyle(C.text)
            Text(body).font(.system(size: 15)).foregroundStyle(C.muted)
        }
    }

    private var purposeStep: some View {
        VStack(alignment: .leading, spacing: 22) {
            intro(vm.firstName.isEmpty ? "Bienvenido" : "Bienvenido, \(vm.firstName)", "¿Para qué te estás construyendo?",
                  "Tu propósito es el centro. Todo lo que hagas en tus seis ejes gira alrededor de él.")
            VStack(alignment: .leading, spacing: 8) {
                Label("MI PROPÓSITO", systemImage: "scope").font(.system(size: 12, weight: .bold)).foregroundStyle(C.accentText)
                TextField("Escríbelo en una frase…", text: $vm.proposito, axis: .vertical)
                    .font(.system(size: 19, weight: .semibold)).foregroundStyle(C.text).lineLimit(2...4)
                    .onChange(of: vm.proposito) { if $0.count > 120 { vm.proposito = String($0.prefix(120)) } }
                Text("\(vm.proposito.count)/120").font(.system(size: 12)).foregroundStyle(C.faint).frame(maxWidth: .infinity, alignment: .trailing)
            }
            .card()
            VStack(alignment: .leading, spacing: 8) {
                Text("¿Sin ideas? Empieza con una de estas:").font(.system(size: 13, weight: .semibold)).foregroundStyle(C.muted)
                ForEach(WelcomeHandler.ideas, id: \.self) { idea in
                    let on = vm.proposito == idea
                    Button { vm.proposito = idea } label: {
                        Text(idea).font(.system(size: 14)).foregroundStyle(on ? C.accentText : C.text)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .card(R.tile, background: on ? C.accentDeep : C.surface, border: on ? C.accent : C.line, padding: 14)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var axesStep: some View {
        VStack(alignment: .leading, spacing: 20) {
            intro("Tus 6 ejes", "¿Dónde quieres enfocarte primero?",
                  "Elige hasta 3. Tu reto del día saldrá de estos ejes; los demás siguen ahí cuando los necesites.")
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                ForEach(Axis.allCases) { axis in
                    let on = vm.focus.contains(axis)
                    let disabled = !on && vm.focus.count >= WelcomeHandler.maxFocus
                    Button { vm.toggleFocus(axis) } label: {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Image(systemName: axis.symbol).font(.system(size: 20)).foregroundStyle(axis.color)
                                Spacer()
                                CheckCircle(on: on, size: 22)
                            }
                            Text(axis.label).font(.system(size: 15, weight: .bold)).foregroundStyle(C.text)
                            Text(axis.desc).font(.system(size: 12)).foregroundStyle(C.muted).lineLimit(3).multilineTextAlignment(.leading)
                        }
                        .frame(maxHeight: .infinity, alignment: .top)
                        .card(R.card, background: on ? C.accentDeep : C.surface, border: on ? C.accent : C.line, padding: 14)
                    }
                    .buttonStyle(.plain)
                    .opacity(disabled ? 0.45 : 1)
                }
            }
            Text("\(vm.focus.count)/\(WelcomeHandler.maxFocus) elegidos").font(.system(size: 13, weight: .semibold)).foregroundStyle(C.muted).frame(maxWidth: .infinity)
        }
    }

    private var evaluationStep: some View {
        VStack(alignment: .leading, spacing: 18) {
            intro("Tu punto de partida", "¿Cómo estás hoy en cada área?",
                  "Del 1 al 10, sin pensarlo mucho. Es tu punto de partida: en un mes podrás ver cuánto cambiaste.")
            AssessmentSliders(values: $vm.evaluation)
        }
    }

    private var wakeStep: some View {
        let chosen = vm.wake ?? .default
        let quote = DailyQuotes.forDate()
        return VStack(alignment: .leading, spacing: 18) {
            intro("Tu frase de cada mañana", "¿A qué hora despiertas?",
                  "Cada mañana te llega una frase para arrancar el día. Cada día toca un eje distinto.")
            FlowLayout {
                ForEach(WelcomeHandler.wakeTimes.indices, id: \.self) { i in
                                        let t = WelcomeHandler.wakeTimes[i]
                    let option = MorningSettings(activo: true, hora: t.0, minuto: t.1)
                    Chip(label: option.label, selected: vm.wake == option) {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { vm.wake = option }
                    }
                }
            }
            HStack(alignment: .top, spacing: 12) {
                LockedInLogo(size: 34)
                VStack(alignment: .leading, spacing: 3) {
                    HStack {
                        Text("Locked In").font(.system(size: 12, weight: .semibold)).foregroundStyle(C.muted)
                        Spacer()
                        Text(chosen.label).font(.system(size: 12)).foregroundStyle(C.faint)
                    }
                    Text("Tu frase de hoy · \(quote.category.label)").font(.system(size: 14, weight: .bold)).foregroundStyle(C.text)
                    Text(quote.text).font(.system(size: 13)).foregroundStyle(C.muted).lineLimit(2)
                }
            }
            .card(R.tile, background: C.surface2, padding: 14)
            Text("Si no eliges, te llegará a las 7:00 a. m. Puedes cambiarla o apagarla en Ajustes.")
                .font(.system(size: 13)).foregroundStyle(C.muted)
        }
    }

    private var communitiesStep: some View {
        VStack(alignment: .leading, spacing: 18) {
            intro("No avances solo", "Únete a tus primeras comunidades",
                  "Gente que trabaja en lo mismo que tú. Puedes cambiarlas cuando quieras desde Explorar.")
            VStack(spacing: 8) {
                ForEach(vm.suggested) { c in
                    let on = vm.picked.contains(c.id)
                    Button { vm.toggleCommunity(c.id) } label: {
                        HStack(spacing: 12) {
                            Image(systemName: c.axis.symbol).foregroundStyle(c.axis.color).frame(width: 40, height: 40).background(C.surface2, in: Circle())
                            VStack(alignment: .leading, spacing: 2) {
                                Text(c.name).font(.system(size: 14, weight: .bold)).foregroundStyle(C.text)
                                Text(c.hashtag + (vm.focus.contains(c.axis) ? " · Para tu enfoque" : "")).font(.system(size: 12)).foregroundStyle(C.muted)
                            }
                            Spacer()
                            CheckCircle(on: on)
                        }
                        .card(R.tile, background: on ? C.accentDeep : C.surface, border: on ? C.accent : C.line, padding: 12)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}
