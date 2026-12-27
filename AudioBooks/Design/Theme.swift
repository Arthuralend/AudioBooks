import SwiftUI
#if os(iOS)
import UIKit
#else
import AppKit
#endif

/// Тёплая «бумажная» палитра: слоновая кость, мягкий уголь, терракотовый акцент,
/// заголовки с засечками. Работает в светлой и тёмной теме.
enum Theme {
    // Акцент — терракота
    static let accent = Color(hex: 0xD97757)
    static let accentDeep = Color(hex: 0xC6613F)
    static let onAccent = Color(hex: 0xFAF9F5)

    // Фон и поверхности
    static let background = Color(light: Color(hex: 0xF5F4ED), dark: Color(hex: 0x262624))
    static let surface = Color(light: Color(hex: 0xFAF9F5), dark: Color(hex: 0x30302E))
    static let surfaceHigh = Color(light: Color(hex: 0xEDEBE3), dark: Color(hex: 0x3B3A37))

    // Текст
    static let text = Color(light: Color(hex: 0x1F1E1D), dark: Color(hex: 0xF5F4EE))
    static let textSecondary = Color(light: Color(hex: 0x6F6D66), dark: Color(hex: 0xA6A39A))

    // Линии, дорожки, тени
    static let hairline = Color(light: Color(hex: 0x1F1E1D, opacity: 0.10), dark: Color(hex: 0xF5F4EE, opacity: 0.10))
    static let track = Color(light: Color(hex: 0x1F1E1D, opacity: 0.12), dark: Color(hex: 0xF5F4EE, opacity: 0.16))
    static let shadow = Color(light: Color(hex: 0x3D3929, opacity: 0.14), dark: Color.black.opacity(0.40))
    // Деревянная полка
    static let plankEdge = Color(light: Color(hex: 0xF3E6D2), dark: Color(hex: 0x7A6A55))
    static let plankTop = Color(light: Color(hex: 0xE4D3B8), dark: Color(hex: 0x65573F))
    static let plankBottom = Color(light: Color(hex: 0xCDB896), dark: Color(hex: 0x4C4130))
    static let steel = Color(hex: 0x8A8780)

    static var accentGradient: LinearGradient {
        LinearGradient(colors: [accent, accentDeep], startPoint: .top, endPoint: .bottom)
    }

    /// Шрифт с засечками (New York) для заголовков.
    static func serif(_ style: Font.TextStyle, weight: Font.Weight = .regular) -> Font {
        .system(style, design: .serif).weight(weight)
    }
}

// MARK: - Colors

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }

    /// Цвет, меняющийся вместе со светлой/тёмной темой.
    init(light: Color, dark: Color) {
        #if os(iOS)
        let l = UIColor(light), d = UIColor(dark)
        self.init(uiColor: UIColor { $0.userInterfaceStyle == .dark ? d : l })
        #else
        let l = NSColor(light), d = NSColor(dark)
        self.init(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? d : l
        })
        #endif
    }
}

/// Тема оформления, выбранная в настройках.
enum AppearanceMode: Int, CaseIterable, Identifiable {
    case system, light, dark
    var id: Int { rawValue }
    var title: String {
        switch self {
        case .system: "Как в системе"
        case .light: "Светлая"
        case .dark: "Тёмная"
        }
    }
    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

// MARK: - Backgrounds

/// Фон экранов: ровная слоновая кость / тёплый уголь.
struct AppBackground: View {
    var body: some View {
        Theme.background.ignoresSafeArea()
    }
}

/// Карточка: светлая поверхность с тонкой рамкой.
struct CardBackground: ViewModifier {
    var radius: CGFloat = 20
    func body(content: Content) -> some View {
        content
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(Theme.hairline))
    }
}

extension View {
    func card(radius: CGFloat = 20) -> some View { modifier(CardBackground(radius: radius)) }
}

// MARK: - Button styles

/// Кнопка-«пилюля» (скорость, таймер и т.п.). Активная — инвертированная.
struct PillButtonStyle: ButtonStyle {
    var active = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.medium))
            .foregroundStyle(active ? Theme.background : Theme.text)
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(Capsule().fill(active ? Theme.text : Theme.surface))
            .overlay(Capsule().strokeBorder(active ? Color.clear : Theme.hairline))
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

/// Кнопка управления воспроизведением.
struct TransportButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(Theme.text)
            .contentShape(Circle())
            .scaleEffect(configuration.isPressed ? 0.88 : 1)
            .opacity(configuration.isPressed ? 0.6 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

// MARK: - Navigation bar fonts (iOS)

enum NavigationAppearance {
    /// Крупные заголовки навигации — шрифтом с засечками.
    static func apply() {
        #if os(iOS)
        let large = UIFont.preferredFont(forTextStyle: .largeTitle)
        let inline = UIFont.preferredFont(forTextStyle: .headline)
        let ink = UIColor(Theme.text)
        func serif(_ font: UIFont, _ weight: UIFont.Weight) -> UIFont {
            let base = UIFont.systemFont(ofSize: font.pointSize, weight: weight)
            guard let d = base.fontDescriptor.withDesign(.serif) else { return base }
            return UIFont(descriptor: d, size: font.pointSize)
        }
        let appearance = UINavigationBar.appearance()
        appearance.largeTitleTextAttributes = [.font: serif(large, .medium), .foregroundColor: ink]
        appearance.titleTextAttributes = [.font: serif(inline, .semibold), .foregroundColor: ink]
        #endif
    }
}
