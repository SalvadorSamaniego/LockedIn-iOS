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

/// Tokens del diseño Material 3 Expressive (claro, verde). Mismos valores que el canvas y que Android.
enum C {
    static let bg = Color(hex: 0xF7FBF1)
    static let surface = Color(hex: 0xF1F5EB)
    static let surface2 = Color(hex: 0xE5E9DF)
    static let sheet = Color(hex: 0xF7FBF1)
    static let line = Color(hex: 0xDDE3D6)
    static let text = Color(hex: 0x191D17)
    static let muted = Color(hex: 0x42493F)
    static let faint = Color(hex: 0x72796F)
    static let accent = Color(hex: 0x2C6A27)
    static let accentDeep = Color(hex: 0xD6E8CD)
    static let accentText = Color(hex: 0x2C6A27)
    static let primaryContainer = Color(hex: 0xADF49F)
    static let onPrimaryContainer = Color(hex: 0x002204)
    static let onSecondaryContainer = Color(hex: 0x121F0E)
    static let like = Color(hex: 0xE53935)
    static let flame = Color(hex: 0xE8710A)
    static let navyText = Color(hex: 0x3F5FA8)
    static let danger = Color(hex: 0xBA1A1A)
    static let dangerFill = Color(hex: 0xBA1A1A)
    static let checkOff = Color(hex: 0x72796F)
    /// Fondo oscuro para el aviso corto (toast).
    static let photo = Color(hex: 0x2E312D)
    static let peach = Color(hex: 0xFFDCC4)
}

/// Radios: todo muy redondeado (Material 3 Expressive).
enum R {
    static let tile: CGFloat = 22
    static let card: CGFloat = 28
    static let post: CGFloat = 32
    static let input: CGFloat = 20
    static let sheet: CGFloat = 32
}

extension Axis {
    /// Color del eje (íconos y texto) sobre fondo claro.
    var color: Color {
        switch self {
        case .fisico: return Color(hex: 0x2C6A27)
        case .mental: return Color(hex: 0x6750A4)
        case .social: return Color(hex: 0x006A6A)
        case .profesional: return Color(hex: 0x8B5000)
        case .financiero: return Color(hex: 0x7A5900)
        case .espiritual: return Color(hex: 0x3B6939)
        }
    }

    /// Fondo tonal del eje (formas expresivas y tarjetas).
    var container: Color {
        switch self {
        case .fisico: return Color(hex: 0xADF49F)
        case .mental: return Color(hex: 0xE8DDFF)
        case .social: return Color(hex: 0xBCEBEC)
        case .profesional: return Color(hex: 0xFFDCC4)
        case .financiero: return Color(hex: 0xFFE08A)
        case .espiritual: return Color(hex: 0xD6E8CD)
        }
    }

    /// Forma expresiva del eje (las mismas del canvas).
    var shape: ExpressiveShape {
        switch self {
        case .fisico: return ExpressiveShape(.cookie)
        case .mental: return ExpressiveShape(.flower)
        case .social: return ExpressiveShape(.clover)
        case .profesional: return ExpressiveShape(.gem)
        case .financiero: return ExpressiveShape(.sunny)
        case .espiritual: return ExpressiveShape(.puffy)
        }
    }
}

extension Font {
    static func display(_ size: CGFloat, _ weight: Font.Weight = .heavy) -> Font {
        .system(size: size, weight: weight, design: .default)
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
        self.font(.system(size: 12, weight: .bold)).tracking(0.6).foregroundStyle(color)
    }
}

extension QuoteCategory {
    var color: Color { axis?.color ?? C.accentText }
    var symbol: String { axis?.symbol ?? "scope" }
}
