import AppKit
import SwiftUI

public enum ThemeMode: String, CaseIterable, Identifiable, Sendable {
    case light
    case dark

    public var id: String { rawValue }
    public var label: String { self == .light ? "Light" : "Dark" }
}

/// Pixel-exact reverse-engineered Dream (`dreaminbox.ai`) Light + Dark design tokens.
/// Source: DESIGN.md extracted from Dream's shipped renderer/src/styles.css + App.css.
public struct DreamPalette: Sendable {
    public let isDark: Bool

    // Surfaces
    public let paper: Color
    public let appBg: Color
    public let appSurface: Color
    public let appRaised: Color
    public let appSelected: Color

    // Hairlines & washes
    public let line: Color
    public let lineSubtle: Color
    public let lineStrong: Color
    public let wash: Color
    public let washStrong: Color
    public let sidebarActive: Color
    public let rowHover: Color
    public let rowSelected: Color

    // Typography hierarchy
    public let text: Color
    public let dim: Color
    public let faint: Color

    // Semantic accents
    public let accent: Color
    public let accentSoft: Color
    public let accentText: Color
    public let success: Color
    public let successSoft: Color
    public let danger: Color
    public let dangerSoft: Color

    // Primary solid button
    public let primaryButtonBg: Color
    public let primaryButtonFg: Color

    // Brand glyph colors (strictly kept to icon marks)
    public let brandClaude: Color
    public let brandTeams: Color
    public let brandOutlook: Color
    public let brandOrca: Color
    public let brandWhatsApp: Color
    public let brandGmail: Color

    // Priority bar colors
    public let barTrack: Color
    public let barActive: Color

    // Surface shadow
    public let cardShadow: Color
    public let paletteShadow: Color

    // Window backing NSColor for seamless traffic-light chrome
    public let windowSurfaceNSColor: NSColor

    public static let light = DreamPalette(
        isDark: false,
        paper: Color(hex: 0xF7F5F0),
        appBg: Color(hex: 0xFEFEFE),
        appSurface: Color(hex: 0xF8F8FA),
        appRaised: Color(hex: 0xFFFFFF),
        appSelected: Color(hex: 0xEAEEF7),
        line: Color(red: 17 / 255, green: 25 / 255, blue: 48 / 255, opacity: 0.08),
        lineSubtle: Color(red: 17 / 255, green: 25 / 255, blue: 48 / 255, opacity: 0.045),
        lineStrong: Color(red: 17 / 255, green: 25 / 255, blue: 48 / 255, opacity: 0.14),
        wash: Color(red: 17 / 255, green: 25 / 255, blue: 48 / 255, opacity: 0.04),
        washStrong: Color(red: 17 / 255, green: 25 / 255, blue: 48 / 255, opacity: 0.08),
        sidebarActive: Color(red: 22 / 255, green: 23 / 255, blue: 27 / 255, opacity: 0.055),
        rowHover: Color(red: 22 / 255, green: 23 / 255, blue: 27 / 255, opacity: 0.032),
        rowSelected: Color(red: 22 / 255, green: 23 / 255, blue: 27 / 255, opacity: 0.05),
        text: Color(hex: 0x12182A),
        dim: Color(hex: 0x454D62),
        faint: Color(hex: 0x616883),
        accent: Color(hex: 0xEE6018),
        accentSoft: Color(red: 238 / 255, green: 96 / 255, blue: 24 / 255, opacity: 0.10),
        accentText: Color(hex: 0xB8470F),
        success: Color(hex: 0x2E8540),
        successSoft: Color(red: 46 / 255, green: 133 / 255, blue: 64 / 255, opacity: 0.10),
        danger: Color(hex: 0xA63D2A),
        dangerSoft: Color(red: 200 / 255, green: 70 / 255, blue: 50 / 255, opacity: 0.08),
        primaryButtonBg: Color(hex: 0x16171B),
        primaryButtonFg: Color.white,
        brandClaude: Color(hex: 0xD97757),
        brandTeams: Color(hex: 0x5B5FC7),
        brandOutlook: Color(hex: 0x0F6CBD),
        brandOrca: Color(hex: 0x12182A),
        brandWhatsApp: Color(hex: 0x1F9D55),
        brandGmail: Color(hex: 0xD93025),
        barTrack: Color(red: 22 / 255, green: 23 / 255, blue: 27 / 255, opacity: 0.16),
        barActive: Color(hex: 0x4F5159),
        cardShadow: Color(red: 16 / 255, green: 18 / 255, blue: 27 / 255, opacity: 0.10),
        paletteShadow: Color(red: 40 / 255, green: 20 / 255, blue: 10 / 255, opacity: 0.22),
        windowSurfaceNSColor: NSColor(calibratedRed: 0.973, green: 0.973, blue: 0.980, alpha: 1.0)
    )

    public static let dark = DreamPalette(
        isDark: true,
        paper: Color(hex: 0x24262A),
        appBg: Color(hex: 0x1A1C1F),
        appSurface: Color(hex: 0x222428),
        appRaised: Color(hex: 0x2B2E33),
        appSelected: Color(hex: 0x30333A),
        line: Color.white.opacity(0.10),
        lineSubtle: Color.white.opacity(0.06),
        lineStrong: Color.white.opacity(0.19),
        wash: Color.white.opacity(0.065),
        washStrong: Color.white.opacity(0.13),
        sidebarActive: Color.white.opacity(0.08),
        rowHover: Color.white.opacity(0.04),
        rowSelected: Color.white.opacity(0.065),
        text: Color(hex: 0xEDEEF0),
        dim: Color(hex: 0xC1C5CC),
        faint: Color(hex: 0x969BA4),
        accent: Color(hex: 0xEE6018),
        accentSoft: Color(red: 238 / 255, green: 96 / 255, blue: 24 / 255, opacity: 0.15),
        accentText: Color(hex: 0xF49260),
        success: Color(hex: 0x7BC47F),
        successSoft: Color(red: 123 / 255, green: 196 / 255, blue: 127 / 255, opacity: 0.12),
        danger: Color(hex: 0xF0705A),
        dangerSoft: Color(red: 238 / 255, green: 96 / 255, blue: 24 / 255, opacity: 0.12),
        primaryButtonBg: Color(hex: 0xEDEEF0),
        primaryButtonFg: Color(hex: 0x1A1C1F),
        brandClaude: Color(hex: 0xD97757),
        brandTeams: Color(hex: 0x7B83EB),
        brandOutlook: Color(hex: 0x4BA0E8),
        brandOrca: Color(hex: 0xEDEEF0),
        brandWhatsApp: Color(hex: 0x4ADE80),
        brandGmail: Color(hex: 0xF87171),
        barTrack: Color.white.opacity(0.19),
        barActive: Color(hex: 0xEDEEF0),
        cardShadow: Color.black.opacity(0.38),
        paletteShadow: Color.black.opacity(0.55),
        windowSurfaceNSColor: NSColor(calibratedRed: 0.133, green: 0.141, blue: 0.157, alpha: 1.0)
    )

    public static func forMode(_ mode: ThemeMode) -> DreamPalette {
        mode == .dark ? .dark : .light
    }
}

public enum DreamFont {
    public static func sans(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        Font.custom("Geist", size: size).weight(weight)
    }

    public static func mono(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        Font.custom("Geist Mono", size: size).weight(weight)
    }
}

public enum DreamMotion {
    /// Emil Kowalski strong exponential ease-out: cubic-bezier(0.23, 1, 0.32, 1)
    public static let smooth = Animation.timingCurve(0.23, 1.0, 0.32, 1.0, duration: 0.18)
    /// Snappy reveal for interactive popovers, pills, and chevrons
    public static let snappy = Animation.timingCurve(0.23, 1.0, 0.32, 1.0, duration: 0.14)
    /// Asymmetric modal entrance (180ms) & faster exit (120ms)
    public static let modalEnter = Animation.timingCurve(0.23, 1.0, 0.32, 1.0, duration: 0.18)
    public static let modalExit = Animation.timingCurve(0.23, 1.0, 0.32, 1.0, duration: 0.12)
    /// Sonner-inspired toast entrance
    public static let toastEnter = Animation.timingCurve(0.23, 1.0, 0.32, 1.0, duration: 0.24)
    /// Micro hover / tactile press release
    public static let micro = Animation.timingCurve(0.23, 1.0, 0.32, 1.0, duration: 0.12)
}

public extension Color {
    init(hex: UInt32, opacity: Double = 1.0) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(red: r, green: g, blue: b, opacity: opacity)
    }
}

private struct DreamPaletteKey: EnvironmentKey {
    static let defaultValue: DreamPalette = .light
}

public extension EnvironmentValues {
    var dream: DreamPalette {
        get { self[DreamPaletteKey.self] }
        set { self[DreamPaletteKey.self] = newValue }
    }
}
