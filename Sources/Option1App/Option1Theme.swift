import AppKit
import SwiftUI
import Option1Core

enum Option1Theme {
    private static func dynamic(dark: UInt32, light: UInt32, darkAlpha: CGFloat = 1, lightAlpha: CGFloat = 1) -> NSColor {
        NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return color(hex: isDark ? dark : light, alpha: isDark ? darkAlpha : lightAlpha)
        }
    }

    private static func color(hex: UInt32, alpha: CGFloat = 1) -> NSColor {
        let r = CGFloat((hex >> 16) & 0xFF) / 255.0
        let g = CGFloat((hex >> 8) & 0xFF) / 255.0
        let b = CGFloat(hex & 0xFF) / 255.0
        return NSColor(srgbRed: r, green: g, blue: b, alpha: alpha)
    }

    static let sidebarBackground = Color(nsColor: dynamic(dark: 0x1B1B1E, light: 0xF3F4F6))
    static let mainBackground = Color(nsColor: dynamic(dark: 0x131315, light: 0xFAFAFC))
    static let cardBackground = Color(nsColor: dynamic(dark: 0x222225, light: 0xFFFFFF))
    static let cardHover = Color(nsColor: dynamic(dark: 0x29292D, light: 0xF5F6F9))
    static let controlBackground = Color(nsColor: dynamic(dark: 0x303035, light: 0xECEEF2))
    static let controlHover = Color(nsColor: dynamic(dark: 0x3A3A40, light: 0xE2E5EC))
    static let navActive = Color(nsColor: dynamic(dark: 0x2E2E33, light: 0xE4E7EE))
    static let navHover = Color(nsColor: dynamic(dark: 0xFFFFFF, light: 0x111827, darkAlpha: 0.05, lightAlpha: 0.045))
    static let previewBackground = Color(nsColor: dynamic(dark: 0x17171A, light: 0xF1F3F7))

    static let border = Color(nsColor: dynamic(dark: 0xFFFFFF, light: 0x111827, darkAlpha: 0.07, lightAlpha: 0.08))
    static let borderStrong = Color(nsColor: dynamic(dark: 0xFFFFFF, light: 0x111827, darkAlpha: 0.13, lightAlpha: 0.15))
    static let divider = Color(nsColor: dynamic(dark: 0xFFFFFF, light: 0x111827, darkAlpha: 0.06, lightAlpha: 0.07))

    static let textPrimary = Color(nsColor: dynamic(dark: 0xF2F2F5, light: 0x141518))
    static let textSecondary = Color(nsColor: dynamic(dark: 0xA6A6B0, light: 0x50545F))
    static let textTertiary = Color(nsColor: dynamic(dark: 0x8F8F9B, light: 0x636875))

    static let accentFill = Color(nsColor: dynamic(dark: 0x2563EB, light: 0x1D4ED8))
    static let accentText = Color(nsColor: dynamic(dark: 0x82B1FF, light: 0x1D4ED8))
    static let accentSoft = Color(nsColor: dynamic(dark: 0x2563EB, light: 0x1D4ED8, darkAlpha: 0.20, lightAlpha: 0.10))
    static let accentBorder = Color(nsColor: dynamic(dark: 0x82B1FF, light: 0x1D4ED8, darkAlpha: 0.42, lightAlpha: 0.38))

    static let statusGreenNS = dynamic(dark: 0x32D583, light: 0x166534)
    static let statusGreen = Color(nsColor: statusGreenNS)
    static let statusGreenFill = Color(nsColor: dynamic(dark: 0x15803D, light: 0x15803D))
    static let statusGreenSoft = Color(nsColor: dynamic(dark: 0x32D583, light: 0x15803D, darkAlpha: 0.14, lightAlpha: 0.12))
    static let statusAmber = Color(nsColor: dynamic(dark: 0xF59E0B, light: 0xB45309))
    static let statusAmberSoft = Color(nsColor: dynamic(dark: 0xF59E0B, light: 0xB45309, darkAlpha: 0.16, lightAlpha: 0.12))
    static let statusRed = Color(nsColor: dynamic(dark: 0xF87171, light: 0xDC2626))

    static let hudBackgroundNS = color(hex: 0x0D0D10, alpha: 0.94)
    static let hudBorderNS = color(hex: 0xFFFFFF, alpha: 0.13)
    static let hudAccentNS = color(hex: 0x82B1FF, alpha: 1.0)
    static let hudTextNS = color(hex: 0xF2F2F5, alpha: 1.0)

    static let cardRadius: CGFloat = 13
    static let controlRadius: CGFloat = 8

    @MainActor
    private static var lastAppliedAppearance: AppAppearance?

    @MainActor
    static func applyApplicationAppearance(_ appearance: AppAppearance) {
        guard lastAppliedAppearance != appearance else { return }
        lastAppliedAppearance = appearance
        switch appearance {
        case .dark:
            NSApp.appearance = NSAppearance(named: .darkAqua)
        case .light:
            NSApp.appearance = NSAppearance(named: .aqua)
        case .system:
            NSApp.appearance = nil
        }
    }
}
