import SwiftUI

/// Палитра повторяет иконку: тёмная «кожа», кремовые наушники, красные амбушюры.
enum Theme {
    static let cream = Color(red: 0.97, green: 0.89, blue: 0.75)
    static let creamDim = Color(red: 0.78, green: 0.71, blue: 0.62)
    static let red = Color(red: 0.83, green: 0.15, blue: 0.11)
    static let redBright = Color(red: 0.95, green: 0.30, blue: 0.24)
    static let redDeep = Color(red: 0.45, green: 0.06, blue: 0.05)
    static let steel = Color(red: 0.70, green: 0.68, blue: 0.66)
    static let ink = Color(red: 0.067, green: 0.067, blue: 0.075)
    static let surface = Color(red: 0.12, green: 0.115, blue: 0.12)
    static let surfaceHigh = Color(red: 0.17, green: 0.16, blue: 0.165)
    static let hairline = Color.white.opacity(0.08)

    static var redGradient: LinearGradient {
        LinearGradient(colors: [redBright, red, redDeep], startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    static var creamGradient: LinearGradient {
        LinearGradient(colors: [cream, Color(red: 0.88, green: 0.76, blue: 0.58)], startPoint: .top, endPoint: .bottom)
    }
}

/// Фон экранов: тёмный с тёплым красным свечением сверху.
struct AppBackground: View {
    var body: some View {
        ZStack {
            Theme.ink
            RadialGradient(
                colors: [Theme.red.opacity(0.22), .clear],
                center: .topLeading, startRadius: 0, endRadius: 520
            )
            RadialGradient(
                colors: [Theme.cream.opacity(0.06), .clear],
                center: .bottomTrailing, startRadius: 0, endRadius: 600
            )
        }
        .ignoresSafeArea()
    }
}

/// Карточка-подложка в стиле приложения.
struct CardBackground: ViewModifier {
    var radius: CGFloat = 20
    func body(content: Content) -> some View {
        content
            .background(Theme.surface.opacity(0.85), in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(Theme.hairline))
    }
}

extension View {
    func card(radius: CGFloat = 20) -> some View { modifier(CardBackground(radius: radius)) }
}

/// Кнопка-«пилюля» (скорость, таймер и т.п.)
struct PillButtonStyle: ButtonStyle {
    var active = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(active ? Theme.ink : Theme.cream)
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(
                Capsule().fill(active ? AnyShapeStyle(Theme.creamGradient) : AnyShapeStyle(Theme.surfaceHigh))
            )
            .overlay(Capsule().strokeBorder(Theme.hairline))
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

/// Круглая кнопка управления воспроизведением.
struct TransportButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(Theme.cream)
            .contentShape(Circle())
            .scaleEffect(configuration.isPressed ? 0.86 : 1)
            .opacity(configuration.isPressed ? 0.7 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.6), value: configuration.isPressed)
    }
}
