import SwiftUI

/// ScrubPony design tokens, matched to scrubpony.app and the sibling apps:
/// near-black background, a warm lavender accent, off-white ink. Dark only.
/// Values mirror the Android Theme.kt token block.
enum Palette {
    static let background   = Color(hex: 0x0B0A0F)
    static let panel        = Color(hex: 0x16141D)
    static let panelHigh    = Color(hex: 0x1C1926)
    static let field        = Color(hex: 0x201D2A)
    static let line         = Color(hex: 0x2A2636)
    static let ink          = Color(hex: 0xF1ECFA)
    static let dim          = Color(hex: 0x948EA6)
    static let accent       = Color(hex: 0xA878E6)
    static let accentBright = Color(hex: 0xCBB2F6)
    static let accentDeep   = Color(hex: 0x7A56A8)
    static let onAccent     = Color(hex: 0x130F1E)
    static let success      = Color(hex: 0x4CC38A)
    static let danger       = Color(hex: 0xEB5757)
}

extension Color {
    /// 0xRRGGBB.
    init(hex: UInt32) {
        self.init(
            .sRGB,
            red:   Double((hex >> 16) & 0xFF) / 255.0,
            green: Double((hex >> 8) & 0xFF) / 255.0,
            blue:  Double(hex & 0xFF) / 255.0,
            opacity: 1.0
        )
    }
}

/// Shared type styles. Full typography (serif wordmark, monospace labels) is
/// finished in the theme step; these are the ones the Scrub screen needs.
extension Font {
    static let spDisplay  = Font.system(.largeTitle, design: .serif).weight(.semibold)
    static let spHeadline = Font.system(.title, design: .serif).weight(.semibold)
    static let spTitle    = Font.system(.title2, design: .serif).weight(.semibold)
    static let spLabel    = Font.system(.caption, design: .monospaced).weight(.medium)
}
