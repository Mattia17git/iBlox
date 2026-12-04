import SwiftUI
import UIKit

enum Theme {
    static let appBackground   = Color(hex: 0x121214)
    static let sidebar         = Color(hex: 0x121214)
    static let sidebarDivider  = Color(hex: 0x26272B)
    static let card            = Color(hex: 0x1B1C1F)
    static let cardHover       = Color(hex: 0x232428)
    static let thumbPlaceholder = Color(hex: 0x26272B)
    static let pill            = Color(hex: 0x2C2D31)
    static let pillSelected    = Color(hex: 0xF2F2F2)
    static let searchField     = Color(hex: 0x16171A)
    static let searchBorder    = Color(hex: 0x3A3B40)

    static let menuBar         = Color(hex: 0x1B1C1F)
    static let ribbon          = Color(hex: 0x1F2023)
    static let ribbonTabActive = Color(hex: 0x37383D)
    static let panel           = Color(hex: 0x1E1F22)
    static let panelHeader     = Color(hex: 0x26272B)
    static let panelBorder     = Color(hex: 0x34353A)
    static let field           = Color(hex: 0x141518)
    static let docTabActive    = Color(hex: 0x2A2B2F)
    static let rowSelected     = Color(hex: 0x2B5DCD)
    static let rowHover        = Color(hex: 0x2A2B2F)

    static let textPrimary     = Color(hex: 0xFFFFFF)
    static let textSecondary   = Color(hex: 0xBCBEC3)
    static let textMuted       = Color(hex: 0x8A8C93)
    static let textOnPill      = Color(hex: 0x121214)

    static let accent          = Color(hex: 0x335FFF)
    static let play            = Color(hex: 0x3D7BFF)
    static let stop            = Color(hex: 0xD93B3B)
    static let warning         = Color(hex: 0xFF8E3C)
    static let error           = Color(hex: 0xFF5A5A)
    static let success         = Color(hex: 0x3FBF6F)
    static let scriptIcon      = Color(hex: 0xA77BF3)
    static let folderIcon      = Color(hex: 0xE8B64C)
    static let serviceIcon     = Color(hex: 0x5CB3FF)
    static let selection       = UIColor(red: 0.10, green: 0.64, blue: 1.0, alpha: 1)

    static let axisX = UIColor(red: 0.95, green: 0.25, blue: 0.25, alpha: 1)
    static let axisY = UIColor(red: 0.30, green: 0.85, blue: 0.30, alpha: 1)
    static let axisZ = UIColor(red: 0.25, green: 0.50, blue: 1.00, alpha: 1)
    static let resizeHandle = UIColor(red: 0.10, green: 0.55, blue: 1.0, alpha: 1)

    static let skyTop    = UIColor(red: 0.36, green: 0.62, blue: 0.93, alpha: 1)
    static let skyBottom = UIColor(red: 0.80, green: 0.89, blue: 0.97, alpha: 1)
}

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: alpha)
    }
}

extension Font {
    static func studio(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .default)
    }
    static let studioMono = Font.system(size: 13, weight: .regular, design: .monospaced)
}

struct PillStyle: ViewModifier {
    var selected: Bool
    func body(content: Content) -> some View {
        content
            .font(.studio(14, .medium))
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(Capsule().fill(selected ? Theme.pillSelected : Theme.pill))
            .foregroundStyle(selected ? Theme.textOnPill : Theme.textPrimary)
    }
}

extension View {
    func pill(selected: Bool = false) -> some View { modifier(PillStyle(selected: selected)) }
}
