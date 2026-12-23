import SwiftUI

// MARK: - Formas expresivas (Material 3 Expressive)

/// Las formas del canvas: cada eje tiene la suya y los avatares usan "cookie".
enum ExpressiveKind { case cookie, flower, sunny, clover, gem, puffy, circle }

/// Forma polar: el radio cambia con el ángulo para dar bordes ondulados, pétalos o lóbulos.
struct ExpressiveShape: Shape {
    let kind: ExpressiveKind
    init(_ kind: ExpressiveKind) { self.kind = kind }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let c = CGPoint(x: rect.midX, y: rect.midY)
        let rx = rect.width / 2, ry = rect.height / 2
        let n = 240
        for k in 0...n {
            let t = 2 * Double.pi * Double(k) / Double(n)
            let r = radius(t)
            let a = t - Double.pi / 2
            let p = CGPoint(x: c.x + CGFloat(Double(rx) * r * cos(a)), y: c.y + CGFloat(Double(ry) * r * sin(a)))
            if k == 0 { path.move(to: p) } else { path.addLine(to: p) }
        }
        path.closeSubpath()
        return path
    }

    private func radius(_ t: Double) -> Double {
        switch kind {
        case .cookie: return 0.92 - 0.08 * (0.5 - 0.5 * cos(9 * t))
        case .flower: return 0.82 + 0.18 * pow(abs(cos(4 * t)), 0.7)
        case .sunny: return 0.9 + 0.1 * cos(8 * t)
        case .clover: return 0.72 + 0.28 * pow(abs(cos(2 * t)), 0.9)
        case .gem: return 0.9 + 0.1 * cos(5 * t)
        case .puffy: return 0.86 + 0.14 * pow(cos(6 * t), 2)
        case .circle: return 1
        }
    }
}

// MARK: - Movimiento

extension Animation {
    /// Resorte con rebote, el mismo de las animaciones del canvas.
    static let springy = Animation.spring(response: 0.45, dampingFraction: 0.55)
}

/// Botón que se hunde al presionar y regresa rebotando.
struct SpringPress: ButtonStyle {
    var scale: CGFloat = 0.93
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1)
            .animation(.spring(response: 0.3, dampingFraction: 0.5), value: configuration.isPressed)
    }
}

extension ButtonStyle where Self == SpringPress {
    static var spring: SpringPress { SpringPress() }
}

/// Giro lento e infinito (avatares y formas de los ejes).
private struct SlowSpin: ViewModifier {
    let duration: Double
    let reverse: Bool
    @State private var on = false
    func body(content: Content) -> some View {
        content
            .rotationEffect(.degrees(on ? (reverse ? -360 : 360) : 0))
            .onAppear {
                withAnimation(.linear(duration: duration).repeatForever(autoreverses: false)) { on = true }
            }
    }
}

/// Flota de arriba abajo, suave.
private struct Floating: ViewModifier {
    let delay: Double
    @State private var up = false
    func body(content: Content) -> some View {
        content
            .offset(y: up ? -8 : 0)
            .onAppear {
                withAnimation(.easeInOut(duration: 2).repeatForever(autoreverses: true).delay(delay)) { up = true }
            }
    }
}

/// Entrada escalonada: aparece subiendo con resorte.
private struct SpringIn: ViewModifier {
    let index: Int
    let fromScale: CGFloat
    @State private var shown = false
    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .scaleEffect(shown ? 1 : fromScale)
            .offset(y: shown ? 0 : 18)
            .onAppear {
                withAnimation(.spring(response: 0.55, dampingFraction: 0.62).delay(Double(index) * 0.05)) { shown = true }
            }
    }
}

/// Rebota cuando cambia `key` y `enabled` es verdadero (corazón, chip elegido, palomita).
private struct PopOnChange<Key: Equatable>: ViewModifier {
    let key: Key
    let peak: CGFloat
    let enabled: Bool
    @State private var scale: CGFloat = 1
    func body(content: Content) -> some View {
        content
            .scaleEffect(scale)
            .onChange(of: key) { _ in
                guard enabled else { return }
                withAnimation(.easeOut(duration: 0.12)) { scale = peak }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.4)) { scale = 1 }
                }
            }
    }
}

/// Gira `degrees` cada vez que cambia `key` (engranaje, ícono de visibilidad).
private struct TurnOnChange<Key: Equatable>: ViewModifier {
    let key: Key
    let degrees: Double
    @State private var angle: Double = 0
    func body(content: Content) -> some View {
        content
            .rotationEffect(.degrees(angle))
            .onChange(of: key) { _ in
                withAnimation(.spring(response: 0.5, dampingFraction: 0.6)) { angle += degrees }
            }
    }
}

extension View {
    func slowSpin(_ duration: Double = 18, reverse: Bool = false) -> some View { modifier(SlowSpin(duration: duration, reverse: reverse)) }
    func floating(delay: Double = 0) -> some View { modifier(Floating(delay: delay)) }
    func springIn(_ index: Int = 0, from scale: CGFloat = 0.92) -> some View { modifier(SpringIn(index: index, fromScale: scale)) }
    func popOnChange<K: Equatable>(_ key: K, peak: CGFloat = 1.3, enabled: Bool = true) -> some View {
        modifier(PopOnChange(key: key, peak: peak, enabled: enabled))
    }
    func turnOnChange<K: Equatable>(_ key: K, degrees: Double = 180) -> some View { modifier(TurnOnChange(key: key, degrees: degrees)) }
}
