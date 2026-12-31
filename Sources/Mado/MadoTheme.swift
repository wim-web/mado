import AppKit
import SwiftUI

// MARK: - Palette

enum MadoTheme {
    static let accent = Color.adaptive(
        light: NSColor(srgbRed: 0.18, green: 0.52, blue: 1.0, alpha: 1),
        dark: NSColor(srgbRed: 0.36, green: 0.66, blue: 1.0, alpha: 1))
    static let accentSoft = Color.adaptive(
        light: NSColor(srgbRed: 0.86, green: 0.93, blue: 1.0, alpha: 1),
        dark: NSColor(srgbRed: 0.16, green: 0.30, blue: 0.48, alpha: 1))
    static let panel = Color.adaptive(
        light: NSColor(srgbRed: 0.94, green: 0.97, blue: 1.0, alpha: 0.78),
        dark: NSColor(srgbRed: 0.13, green: 0.16, blue: 0.20, alpha: 0.78))
    static let panelSolid = Color.adaptive(
        light: NSColor(srgbRed: 0.95, green: 0.98, blue: 1.0, alpha: 1),
        dark: NSColor(srgbRed: 0.12, green: 0.14, blue: 0.18, alpha: 1))
    static let card = Color.adaptive(
        light: NSColor(white: 1.0, alpha: 0.62),
        dark: NSColor(white: 1.0, alpha: 0.08))
    static let rowSelected = Color.adaptive(
        light: NSColor(white: 0.45, alpha: 0.14),
        dark: NSColor(white: 1.0, alpha: 0.14))
    static let rowHover = Color.adaptive(
        light: NSColor(white: 0.45, alpha: 0.07),
        dark: NSColor(white: 1.0, alpha: 0.06))
    static let hairline = Color.adaptive(
        light: NSColor(white: 1.0, alpha: 0.85),
        dark: NSColor(white: 1.0, alpha: 0.16))
    static let textPrimary = Color.adaptive(
        light: NSColor(srgbRed: 0.10, green: 0.12, blue: 0.16, alpha: 1),
        dark: NSColor(white: 0.96, alpha: 1))
    static let textSecondary = Color.adaptive(
        light: NSColor(srgbRed: 0.42, green: 0.46, blue: 0.54, alpha: 1),
        dark: NSColor(white: 0.72, alpha: 1))
    static let textTertiary = Color.adaptive(
        light: NSColor(srgbRed: 0.56, green: 0.60, blue: 0.68, alpha: 1),
        dark: NSColor(white: 0.55, alpha: 1))
    static let skyTop = Color.adaptive(
        light: NSColor(srgbRed: 0.78, green: 0.90, blue: 1.0, alpha: 1),
        dark: NSColor(srgbRed: 0.20, green: 0.33, blue: 0.48, alpha: 1))
    static let skyBottom = Color.adaptive(
        light: NSColor(srgbRed: 0.91, green: 0.95, blue: 1.0, alpha: 1),
        dark: NSColor(srgbRed: 0.11, green: 0.16, blue: 0.24, alpha: 1))
    static let keyCap = Color.adaptive(
        light: NSColor(white: 1.0, alpha: 0.85),
        dark: NSColor(white: 1.0, alpha: 0.12))
    static let danger = Color.adaptive(
        light: NSColor(srgbRed: 0.93, green: 0.45, blue: 0.20, alpha: 1),
        dark: NSColor(srgbRed: 1.0, green: 0.62, blue: 0.36, alpha: 1))
    static let success = Color.adaptive(
        light: NSColor(srgbRed: 0.16, green: 0.62, blue: 0.42, alpha: 1),
        dark: NSColor(srgbRed: 0.36, green: 0.82, blue: 0.60, alpha: 1))
}

extension Color {
    static func adaptive(light: NSColor, dark: NSColor) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
        })
    }
}
