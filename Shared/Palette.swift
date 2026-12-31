import SwiftUI
import UIKit

/// Colours for light and dark, each with a stronger version for Increase Contrast.
nonisolated enum Palette {
    static let background = dynamic(light: 0xF3F4EF, dark: 0x090A0C)
    static let surface = dynamic(light: 0xFFFFFF, dark: 0x17191D)
    static let raised = dynamic(light: 0xE7E9E1, dark: 0x262930)
    static let line = dynamic(light: 0xD3D6CB, dark: 0x33373F, lightHigh: 0x6B6F64, darkHigh: 0x9AA0AB)

    static let ink = dynamic(light: 0x12140F, dark: 0xF7F8F4, lightHigh: 0x000000, darkHigh: 0xFFFFFF)
    static let secondary = dynamic(light: 0x555A4F, dark: 0xA9AEB8, lightHigh: 0x33372E, darkHigh: 0xD8DBE1)

    /// Accent for text, icons and chart marks.
    static let accent = dynamic(light: 0x466600, dark: 0xC6FF3D, lightHigh: 0x2E4400, darkHigh: 0xDBFF85)
    static let rest = dynamic(light: 0x0A628F, dark: 0x6CCBFF, lightHigh: 0x064468, darkHigh: 0xA5DFFF)
    static let ready = dynamic(light: 0x8F4A00, dark: 0xFFB454, lightHigh: 0x663300, darkHigh: 0xFFD08F)
    static let danger = dynamic(light: 0xB3261E, dark: 0xFF8A80, lightHigh: 0x8C1009, darkHigh: 0xFFB3AC)

    /// Machines and benches, and the arm and leg on the far side, in exercise drawings.
    static let drawnGear = dynamic(light: 0xA3A899, dark: 0x5F656F, lightHigh: 0x6B6F64, darkHigh: 0x9AA0AB)
    static let drawnFar = dynamic(light: 0x7B8073, dark: 0x8D929C, lightHigh: 0x555A4F, darkHigh: 0xB9BEC8)

    /// The main button: lime on dark, ink on light, so it always stands out from the page.
    static let action = dynamic(light: 0x12140F, dark: 0xC6FF3D, lightHigh: 0x000000, darkHigh: 0xDBFF85)
    static let onAction = dynamic(light: 0xD3FF66, dark: 0x12140F, lightHigh: 0xFFFFFF, darkHigh: 0x000000)

    /// Lime panel used for the one most important thing on a screen. Dark text in both modes.
    static let lime = Color(uiColor: hex(0xC6FF3D))
    static let onLime = Color(uiColor: hex(0x12140F))
    static let onLimeSecondary = Color(uiColor: hex(0x34401A))

    private static func dynamic(light: UInt32, dark: UInt32, lightHigh: UInt32? = nil, darkHigh: UInt32? = nil) -> Color {
        Color(uiColor: UIColor { traits in
            let high = traits.accessibilityContrast == .high
            return traits.userInterfaceStyle == .dark ? hex(high ? darkHigh ?? dark : dark) : hex(high ? lightHigh ?? light : light)
        })
    }

    private static func hex(_ value: UInt32) -> UIColor {
        UIColor(red: CGFloat(value >> 16 & 0xFF) / 255, green: CGFloat(value >> 8 & 0xFF) / 255, blue: CGFloat(value & 0xFF) / 255, alpha: 1)
    }
}
