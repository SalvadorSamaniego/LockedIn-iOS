import SwiftUI

// MARK: - Botones en forma de pastilla

enum PillKind { case primary, secondary, outline, danger, ghost }

struct PillButtonStyle: ButtonStyle {
    var kind: PillKind = .primary
    var height: CGFloat = 48
    var full = true

    func makeBody(configuration: Configuration) -> some View {
        let (bg, fg): (Color, Color) = {
            switch kind {
            case .primary: return (C.accent, .white)
            case .secondary: return (C.surface2, C.text)
            case .outline: return (.clear, C.text)
            case .danger: return (C.dangerFill, .white)
            case .ghost: return (.clear, C.accentText)
            }
        }()
        return configuration.label
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(fg)
            .padding(.horizontal, 20)
            .frame(maxWidth: full ? .infinity : nil, minHeight: height)
            .background(bg, in: Capsule())
            .overlay(Capsule().stroke(kind == .outline ? C.line : .clear, lineWidth: 1))
            .opacity(configuration.isPressed ? 0.75 : 1)
            .contentShape(Capsule())
    }
}

extension ButtonStyle where Self == PillButtonStyle {
    static func pill(_ kind: PillKind = .primary, height: CGFloat = 48, full: Bool = true) -> PillButtonStyle {
        PillButtonStyle(kind: kind, height: height, full: full)
    }
}

/// Pastilla seleccionable (ejes, duración, filtros, visibilidad).
struct Chip: View {
    let label: String
    var symbol: String?
    var symbolColor: Color?
    let selected: Bool
    var expand = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let symbol {
                    Image(systemName: symbol).font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(selected ? .black : (symbolColor ?? C.text))
                }
                Text(label).font(.system(size: 13, weight: .semibold)).lineLimit(1)
            }
            .foregroundStyle(selected ? .black : C.text)
            .padding(.horizontal, 14)
            .frame(maxWidth: expand ? .infinity : nil, minHeight: 36)
            .background(selected ? Color.white : C.surface2, in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

// MARK: - Logo LiN

struct LockedInLogo: View {
    var size: CGFloat = 32
    var color: Color = .white

    var body: some View {
        Canvas { ctx, canvas in
            let u = canvas.width / 100
            var shackle = Path()
            shackle.move(to: CGPoint(x: 29 * u, y: 38 * u))
            shackle.addLine(to: CGPoint(x: 29 * u, y: 28 * u))
            shackle.addArc(center: CGPoint(x: 50 * u, y: 28 * u), radius: 21 * u, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
            shackle.addLine(to: CGPoint(x: 71 * u, y: 38 * u))
            ctx.stroke(shackle, with: .color(color), style: StrokeStyle(lineWidth: 6 * u, lineCap: .round))
            let body = Path(roundedRect: CGRect(x: 14 * u, y: 36 * u, width: 72 * u, height: 54 * u), cornerRadius: 12 * u)
            ctx.stroke(body, with: .color(color), lineWidth: 5.5 * u)
            for (letter, x, fontSize) in [("L", 31.0, 26.0), ("i", 49.0, 24.0), ("N", 68.0, 26.0)] {
                let text = ctx.resolve(Text(letter).font(.system(size: fontSize * u, weight: .black)).foregroundColor(color))
                ctx.draw(text, at: CGPoint(x: x * u, y: 70 * u), anchor: UnitPoint(x: 0.5, y: 0.82))
            }
        }
        .frame(width: size, height: size)
        .accessibilityLabel("Locked In")
    }
}

// MARK: - Avatar

private let avatarColors: [UInt32] = [0x3A4520, 0x2B3A5A, 0x4A3A22, 0x3B2A40, 0x223F3A, 0x4A2A2A]

func initials(_ name: String) -> String {
    let parts = name.split(separator: " ").filter { !$0.isEmpty }
    guard let first = parts.first?.first else { return "?" }
    let second = parts.count > 1 ? parts[1].first.map(String.init) ?? "" : ""
    return (String(first) + second).uppercased()
}

struct Avatar: View {
    let name: String
    var url: String = ""
    var size: CGFloat = 40

    var body: some View {
        let tint = avatarColors[name.unicodeScalars.reduce(0) { $0 + Int($1.value) } % avatarColors.count]
        ZStack {
            Circle().fill(Color(hex: tint))
            Text(initials(name)).font(.system(size: size * 0.38, weight: .bold)).foregroundStyle(.white)
            if let link = URL(string: url), !url.isEmpty {
                AsyncImage(url: link) { image in image.resizable().scaledToFill() } placeholder: { Color.clear }
                    .clipShape(Circle())
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

// MARK: - Progreso

struct ProgressBar: View {
    let percent: Int
    var color: Color = C.accentText
    var height: CGFloat = 6

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(C.line)
                Capsule().fill(color).frame(width: geo.size.width * CGFloat(min(max(percent, 0), 100)) / 100)
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

/// Anillo de progreso con el ícono del eje al centro.
struct AxisRing: View {
    let axis: Axis
    let percent: Int
    var size: CGFloat = 64

    var body: some View {
        ZStack {
            Circle().stroke(Color(hex: 0x2A2A2A), lineWidth: 3)
            Circle().trim(from: 0, to: CGFloat(percent) / 100)
                .stroke(axis.color, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Circle().fill(C.surface2).padding(7)
            Image(systemName: axis.symbol).font(.system(size: size * 0.3, weight: .medium)).foregroundStyle(axis.color)
        }
        .frame(width: size, height: size)
    }
}

/// Avatar al centro con los 6 ejes alrededor: cada segmento se llena según su %.
struct AxisWheel: View {
    let name: String
    var url: String = ""
    let percents: [Axis: Int]
    var size: CGFloat = 168
    var avatarSize: CGFloat = 104

    var body: some View {
        ZStack {
            ForEach(Array(Axis.allCases.enumerated()), id: \.element) { index, axis in
                let start = (Double(index) * 60 + 5) / 360
                let length = 50.0 / 360
                Circle().trim(from: start, to: start + length)
                    .stroke(C.line, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                Circle().trim(from: start, to: start + max(length * Double(percents[axis] ?? 0) / 100, 0.004))
                    .stroke(axis.color, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                    .opacity((percents[axis] ?? 0) > 0 ? 1 : 0)
            }
            .rotationEffect(.degrees(-90))
            .padding(6)
            Avatar(name: name, url: url, size: avatarSize)
        }
        .frame(width: size, height: size)
        .accessibilityElement()
        .accessibilityLabel("Progreso de los 6 ejes")
    }
}

struct AxisTag: View {
    let axis: Axis
    var body: some View {
        Label(axis.label, systemImage: axis.symbol)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(axis.color)
            .padding(.horizontal, 10)
            .frame(height: 26)
            .background(C.surface2, in: Capsule())
    }
}

// MARK: - Campos

struct FieldBox: View {
    let label: String
    @Binding var text: String
    var placeholder = ""
    var secure = false
    var multiline = false
    var minHeight: CGFloat = 48
    var limit: Int?
    var keyboard: UIKeyboardType = .default

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            if !label.isEmpty { Text(label).font(.system(size: 12, weight: .semibold)).foregroundStyle(C.muted) }
            Group {
                if secure {
                    SecureField(placeholder, text: $text)
                } else if multiline {
                    TextField(placeholder, text: $text, axis: .vertical).lineLimit(3...8)
                } else {
                    TextField(placeholder, text: $text).keyboardType(keyboard).textInputAutocapitalization(keyboard == .emailAddress ? .never : .sentences)
                }
            }
            .font(.system(size: 15))
            .foregroundStyle(C.text)
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(minHeight: minHeight, alignment: multiline ? .topLeading : .leading)
            .background(C.surface2, in: RoundedRectangle(cornerRadius: R.input, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: R.input, style: .continuous).stroke(C.line))
            .onChange(of: text) { value in
                if let limit, value.count > limit { text = String(value.prefix(limit)) }
            }
            if let limit, multiline {
                Text("\(text.count)/\(limit)").font(.system(size: 12)).foregroundStyle(C.faint).frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
    }
}

struct SearchBox: View {
    @Binding var text: String
    let placeholder: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(C.muted)
            TextField(placeholder, text: $text).foregroundStyle(C.text).textInputAutocapitalization(.never)
            if !text.isEmpty {
                Button { text = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(C.faint) }
                    .accessibilityLabel("Limpiar")
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 42)
        .background(C.surface2, in: Capsule())
    }
}

// MARK: - Pestañas

/// Pestañas de texto subrayadas (Inicio · Siguiendo · Descubrir, Explorar, Avances).
struct UnderlineTabs<T: Hashable>: View {
    let options: [T]
    @Binding var selection: T
    let title: (T) -> String

    var body: some View {
        HStack(spacing: 0) {
            ForEach(options, id: \.self) { option in
                let on = option == selection
                Button { selection = option } label: {
                    VStack(spacing: 0) {
                        Text(title(option))
                            .font(.system(size: 14, weight: on ? .bold : .medium))
                            .foregroundStyle(on ? C.text : C.faint)
                            .frame(maxWidth: .infinity, minHeight: 44)
                        Rectangle().fill(on ? C.text : .clear).frame(height: 1.5)
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .overlay(alignment: .bottom) { Rectangle().fill(C.line).frame(height: 1) }
    }
}

/// Pestañas en forma de pastilla (Activas · Completadas · Privadas, Logros · Retos · Metas).
struct ChipTabs<T: Hashable>: View {
    let options: [T]
    @Binding var selection: T
    let title: (T) -> String

    var body: some View {
        HStack(spacing: 8) {
            ForEach(options, id: \.self) { option in
                Chip(label: title(option), selected: option == selection) { selection = option }
            }
            Spacer(minLength: 0)
        }
    }
}

// MARK: - Bloques de texto

struct SectionTitle<Trailing: View>: View {
    let title: String
    var subtitle: String?
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 17, weight: .bold)).foregroundStyle(C.text)
                if let subtitle { Text(subtitle).font(.system(size: 13)).foregroundStyle(C.muted) }
            }
            Spacer()
            trailing()
        }
    }
}

extension SectionTitle where Trailing == EmptyView {
    init(_ title: String, subtitle: String? = nil) {
        self.init(title: title, subtitle: subtitle) { EmptyView() }
    }
}

struct ScreenTitle: View {
    let eyebrow: String
    let title: String
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(eyebrow).eyebrow(C.muted)
            Text(title).font(.display(28)).foregroundStyle(C.text)
        }
    }
}

struct EmptyCard: View {
    let symbol: String
    let title: String
    let text: String

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: symbol).font(.system(size: 28)).foregroundStyle(C.accentText)
            Text(title).font(.system(size: 15, weight: .bold)).foregroundStyle(C.text)
            Text(text).font(.system(size: 13)).foregroundStyle(C.muted).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .card(padding: 24)
    }
}

struct EmptyText: View {
    let text: String
    var body: some View {
        Text(text).font(.system(size: 14)).foregroundStyle(C.muted).multilineTextAlignment(.center)
            .frame(maxWidth: .infinity).padding(.horizontal, 28).padding(.vertical, 24)
    }
}

struct LoadingView: View {
    var body: some View {
        ProgressView().tint(C.accentText).frame(maxWidth: .infinity).padding(.top, 40)
    }
}

/// Casilla redonda de selección.
struct CheckCircle: View {
    let on: Bool
    var size: CGFloat = 24
    var body: some View {
        ZStack {
            if on {
                Circle().fill(C.accent)
                Image(systemName: "checkmark").font(.system(size: size * 0.5, weight: .bold)).foregroundStyle(.white)
            } else {
                Circle().stroke(Color(hex: 0x4A4A4A), lineWidth: 1.5)
            }
        }
        .frame(width: size, height: size)
    }
}

/// Botón flotante blanco ("Nueva meta", "Nuevo reto").
struct FloatingAddButton: View {
    let label: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Label(label, systemImage: "plus")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(.black)
                .padding(.horizontal, 18)
                .frame(height: 48)
                .background(Color.white, in: Capsule())
                .shadow(color: .black.opacity(0.5), radius: 12, y: 6)
        }
        .padding(.trailing, 16)
        .padding(.bottom, 96)
    }
}

/// Encabezado de hojas de formulario: eyebrow, título y cerrar.
struct SheetHeader: View {
    let eyebrow: String
    let title: String
    var onClose: (() -> Void)?

    var body: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 6) {
                Text(eyebrow).eyebrow()
                Text(title).font(.display(24)).foregroundStyle(C.text)
            }
            Spacer()
            if let onClose {
                Button(action: onClose) {
                    Image(systemName: "xmark").font(.system(size: 15, weight: .semibold)).foregroundStyle(C.text)
                        .frame(width: 36, height: 36).background(C.surface2, in: Circle())
                }
                .accessibilityLabel("Cerrar")
            }
        }
    }
}

struct FieldLabel: View {
    let text: String
    var body: some View { Text(text).font(.system(size: 12, weight: .semibold)).foregroundStyle(C.muted) }
}

/// Distribuye pastillas en varias filas.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0, maxX: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x + size.width > width, x > 0 {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            x += size.width + spacing
            maxX = max(maxX, x - spacing)
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: proposal.width ?? maxX, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowHeight: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x + size.width > bounds.maxX, x > bounds.minX {
                x = bounds.minX
                y += rowHeight + spacing
                rowHeight = 0
            }
            view.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}

/// Selector de eje con pastillas.
struct AxisPicker: View {
    @Binding var selection: Axis?
    var body: some View {
        FlowLayout {
            ForEach(Axis.allCases) { axis in
                Chip(label: axis.label, symbol: axis.symbol, symbolColor: axis.color, selected: selection == axis) { selection = axis }
            }
        }
    }
}
