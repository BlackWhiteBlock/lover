import CoreText
import SwiftUI

/// 对齐 `android/.../core/design/LoverTheme.kt` 的 Couple / Soleil 色板。
struct MoodPalette: Equatable {
    var solo: Bool
    var accent: Color
    var soft: Color
    var blush: Color
    var peach: Color
    var stone: Color
    var background: Color
    var softOutline: Color
    var softSurface: Color
    var ink: Color
    var appName: String
    var tagline: String
    var appNameColor: Color
    var error: Color

    static let couple = MoodPalette(
        solo: false,
        accent: Color(hex: 0xB84F66),
        soft: Color(hex: 0xE88998),
        blush: Color(hex: 0xFFE9E6),
        peach: Color(hex: 0xFFDCC8),
        stone: Color(hex: 0x857A78),
        background: Color(hex: 0xFFFCFB),
        softOutline: Color(hex: 0xE9DAD6),
        softSurface: Color(hex: 0xFFF7F5),
        ink: Color(hex: 0x3A2C2A),
        appName: "lover.",
        tagline: "TWO HEARTS · ONE WORLD",
        appNameColor: Color(hex: 0x9F1239).opacity(0.5),
        error: Color(hex: 0xC45C5C)
    )

    static let soleil = MoodPalette(
        solo: true,
        accent: Color(hex: 0x6B5B80),
        soft: Color(hex: 0xB8A9C4),
        blush: Color(hex: 0xE8E0D6),
        peach: Color(hex: 0xD9CFC3),
        stone: Color(hex: 0x7A7168),
        background: Color(hex: 0xF2EDE6),
        softOutline: Color(hex: 0xD8D0C6),
        softSurface: Color(hex: 0xF7F3ED),
        ink: Color(hex: 0x3A342E),
        appName: "lover.",
        tagline: "One heart · One day · One step",
        appNameColor: Color(hex: 0x6B5B80).opacity(0.72),
        error: Color(hex: 0xB05A5A)
    )
}

private struct MoodKey: EnvironmentKey {
    static let defaultValue = MoodPalette.couple
}

extension EnvironmentValues {
    var mood: MoodPalette {
        get { self[MoodKey.self] }
        set { self[MoodKey.self] = newValue }
    }
}

struct LoverTheme<Content: View>: View {
    var solo: Bool
    @ViewBuilder var content: () -> Content

    var body: some View {
        let mood = solo ? MoodPalette.soleil : MoodPalette.couple
        content()
            .environment(\.mood, mood)
            .tint(mood.accent)
            .foregroundStyle(mood.ink)
    }
}

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        let red = Double((hex >> 16) & 0xFF) / 255
        let green = Double((hex >> 8) & 0xFF) / 255
        let blue = Double(hex & 0xFF) / 255
        self.init(.sRGB, red: red, green: green, blue: blue, opacity: alpha)
    }
}

enum LoverFont {
    static func register() {
        let names = [
            "pinyon_script_regular",
            "eb_garamond_regular",
            "eb_garamond_italic",
            "lato_regular",
            "lato_light",
        ]
        for name in names {
            let url = Bundle.main.url(forResource: name, withExtension: "ttf", subdirectory: "Fonts")
                ?? Bundle.main.url(forResource: name, withExtension: "ttf")
            guard let url else { continue }
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
    }

    static func appName(_ size: CGFloat) -> Font {
        .custom("Pinyon Script", size: size)
    }

    static func garamond(_ size: CGFloat) -> Font {
        .custom("EB Garamond", size: size)
    }

    static func garamondItalic(_ size: CGFloat) -> Font {
        .custom("EB Garamond", size: size).italic()
    }

    static func lato(_ size: CGFloat, light: Bool = false) -> Font {
        .custom(light ? "Lato Light" : "Lato", size: size)
    }
}
