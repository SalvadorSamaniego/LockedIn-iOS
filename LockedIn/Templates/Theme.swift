import SwiftUI

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: alpha)
    }
}

/// Tokens del rediseño: negro profundo, grises neutros y el olivo de la marca como acento.
enum C {
    static let bg = Color.black
    static let surface = Color(hex: 0x121212)
    static let surface2 = Color(hex: 0x1C1C1E)
    static let sheet = Color(hex: 0x161616)
    static let line = Color(hex: 0x262626)
    static let text = Color(hex: 0xF5F5F5)
    static let muted = Color(hex: 0xA8A8A8)
    static let faint = Color(hex: 0x8A8A8A)
    static let accent = Color(hex: 0x6B7A38)
    static let accentDeep = Color(hex: 0x1E2412)
    static let accentText = Color(hex: 0xC9D39A)
    static let like = Color(hex: 0xFF3B4E)
    static let flame = Color(hex: 0xF2A541)
    static let navyText = Color(hex: 0x9DB0D8)
    static let danger = Color(hex: 0xFF6B6B)
    static let dangerFill = Color(hex: 0x8E2A33)
}

/// Radios: todo redondeado, botones en forma de pastilla.
enum R {
    static let tile: CGFloat = 18
    static let card: CGFloat = 22
    static let post: CGFloat = 26
    static let input: CGFloat = 16
    static let sheet: CGFloat = 28
}

extension Axis {
    var color: Color { Color(hex: hex) }
}

extension Font {
    static func display(_ size: CGFloat, _ weight: Font.Weight = .bold) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }
}

extension View {
    /// Superficie base: fondo, borde fino y esquinas amplias.
    func card(_ radius: CGFloat = R.card, background: Color = C.surface, border: Color = C.line, padding: CGFloat = 16) -> some View {
        self.padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(background, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).stroke(border, lineWidth: 1))
    }

    func eyebrow(_ color: Color = C.accentText) -> some View {
        self.font(.system(size: 11, weight: .bold)).tracking(1.3).foregroundStyle(color).textCase(.uppercase)
    }
}

extension QuoteCategory {
    var color: Color { axis?.color ?? C.accentText }
    var symbol: String { axis?.symbol ?? "scope" }
}
