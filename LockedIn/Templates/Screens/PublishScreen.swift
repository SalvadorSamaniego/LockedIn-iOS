import SwiftUI
import PhotosUI

/// Publicar un logro (pantalla completa sobre las pestañas).
struct PublishScreen: View {
    @EnvironmentObject var session: Session
    @Environment(\.dismiss) var dismiss
    @StateObject var vm: PublishHandler
    @State var pickerItem: PhotosPickerItem?

    init(request: PublishRequest) { _vm = StateObject(wrappedValue: PublishHandler(request: request)) }

    private let visibilityDetail: [Visibility: (String, String)] = [
        .publico: ("Público", "Toda la comunidad"),
        .amigos: ("Amigos", "Solo quienes me siguen"),
        .soloYo: ("Solo yo", "Privado"),
    ]

    var body: some View {
        let name = session.actor?.name ?? ""
        let myCommunities = communities.filter { (session.profile?.comunidades ?? []).contains($0.id) || $0.id == vm.comunidad }
        VStack(spacing: 0) {
            HStack {
                BackCircle { dismiss() }
                Text("Nuevo logro").font(.display(20)).foregroundStyle(C.text).padding(.leading, 8)
                Spacer()
                Button { vm.publish { dismiss() } } label: {
                    if vm.publishing { ProgressView() } else { Text("Publicar").font(.system(size: 15, weight: .bold)) }
                }
                .foregroundStyle(vm.ready ? C.accentText : C.faint)
                .disabled(!vm.ready || vm.publishing)
                .frame(minWidth: 60, minHeight: 44)
            }
            .padding(.horizontal, 8).frame(height: 52)
            .overlay(alignment: .bottom) { Rectangle().fill(C.line).frame(height: 1) }

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .top, spacing: 12) {
                        Avatar(name: name, url: session.profile?.photoURL ?? "", size: 40)
                        VStack(alignment: .leading, spacing: 6) {
                            Text(name).font(.system(size: 14, weight: .semibold)).foregroundStyle(C.text)
                            TextField("¿Qué lograste hoy?", text: $vm.texto, axis: .vertical)
                                .lineLimit(4...10).font(.system(size: 16)).foregroundStyle(C.text)
                                .onChange(of: vm.texto) { if $0.count > 280 { vm.texto = String($0.prefix(280)) } }
                            Text("\(vm.texto.count)/280").font(.system(size: 12)).foregroundStyle(C.faint).frame(maxWidth: .infinity, alignment: .trailing)
                        }
                    }
                    .padding(16)

                    section("¿A qué eje pertenece?") { AxisPicker(selection: $vm.eje) }

                    section("¿Quién puede verlo?") {
                        // La opción elegida se rellena de verde claro y su ícono rebota con un giro.
                        VStack(spacing: 2) {
                            ForEach(Array(Visibility.allCases.enumerated()), id: \.element) { i, v in
                                let on = vm.visibility == v
                                Button { vm.visibility = v } label: {
                                    HStack(spacing: 14) {
                                        Image(systemName: v.symbol).font(.system(size: 20)).foregroundStyle(on ? C.accent : C.muted).frame(width: 26)
                                            .popOnChange(on, peak: 1.3, enabled: on)
                                            .turnOnChange(on, degrees: on ? 360 : 0)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(visibilityDetail[v]?.0 ?? v.rawValue).font(.system(size: 15, weight: on ? .bold : .semibold)).foregroundStyle(C.text)
                                            Text(visibilityDetail[v]?.1 ?? "").font(.system(size: 13)).foregroundStyle(C.muted)
                                        }
                                        Spacer()
                                        RadioDot(on: on)
                                    }
                                    .padding(.horizontal, 12)
                                    .frame(minHeight: 60)
                                    .background(on ? C.accentDeep : .clear, in: RoundedRectangle(cornerRadius: R.tile, style: .continuous))
                                    .contentShape(Rectangle())
                                    .animation(.easeOut(duration: 0.25), value: on)
                                }
                                .buttonStyle(.plain)
                                .springIn(i + 1)
                                .accessibilityAddTraits(on ? .isSelected : [])
                            }
                        }
                        .padding(6)
                        .background(C.surface, in: RoundedRectangle(cornerRadius: R.card, style: .continuous))
                    }

                    if vm.visibility == .publico {
                        section("Publicar también en una comunidad") {
                            FlowLayout {
                                Chip(label: "Ninguna", selected: vm.comunidad.isEmpty) { vm.comunidad = "" }
                                ForEach(myCommunities) { c in
                                    Chip(label: c.hashtag, selected: vm.comunidad == c.id) { vm.comunidad = c.id }
                                }
                            }
                        }
                    }

                    section("Agregar foto (opcional)") {
                        PhotosPicker(selection: $pickerItem, matching: .images) {
                            ZStack {
                                if let data = vm.photo, let image = UIImage(data: data) {
                                    Image(uiImage: image).resizable().scaledToFill().frame(height: 200).clipped()
                                } else {
                                    VStack(spacing: 8) {
                                        Image(systemName: "camera").font(.system(size: 28))
                                        Text("Subir foto").font(.system(size: 14, weight: .semibold))
                                    }
                                    .foregroundStyle(C.muted)
                                }
                            }
                            .frame(maxWidth: .infinity, minHeight: 120)
                            .clipShape(RoundedRectangle(cornerRadius: R.card, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: R.card, style: .continuous).stroke(C.faint, style: StrokeStyle(lineWidth: 1.5, dash: vm.photo == nil ? [6, 5] : [])))
                        }
                        if vm.photo != nil {
                            Button("Quitar foto", role: .destructive) { vm.photo = nil; pickerItem = nil }.font(.system(size: 14, weight: .semibold))
                        }
                    }

                    Toggle(isOn: $vm.crearReto) {
                        HStack(spacing: 14) {
                            Image(systemName: "bolt.fill").font(.system(size: 18)).foregroundStyle(C.flame)
                                .frame(width: 40, height: 40).background(C.surface2, in: Circle())
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Crear un reto con esto").font(.system(size: 15, weight: .semibold)).foregroundStyle(C.text)
                                Text("Invita a tus amigos a lograrlo también").font(.system(size: 13)).foregroundStyle(C.muted)
                            }
                        }
                    }
                    .tint(C.accent)
                    .card(padding: 14)
                    .padding(.horizontal, 16).padding(.top, 4).padding(.bottom, 24)
                }
            }
        }
        .background(C.bg.ignoresSafeArea())
        .alertHost()
        .onChange(of: pickerItem) { item in
            guard let item else { return }
            Task { vm.photo = try? await item.loadTransferable(type: Data.self) }
        }
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.system(size: 13, weight: .bold)).foregroundStyle(C.muted)
            content()
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .top) { Rectangle().fill(C.line).frame(height: 1) }
    }
}

/// Botón de opción única.
struct RadioDot: View {
    let on: Bool
    var body: some View {
        ZStack {
            Circle().stroke(on ? C.accentText : C.checkOff, lineWidth: 2)
            Circle().fill(C.accentText).padding(5).scaleEffect(on ? 1 : 0.01)
        }
        .frame(width: 22, height: 22)
        .scaleEffect(on ? 1.08 : 1)
        .animation(.springy, value: on)
    }
}
