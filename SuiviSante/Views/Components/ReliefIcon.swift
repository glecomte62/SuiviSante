import SwiftUI

extension Color {
    static let paletteNames = ["red", "orange", "yellow", "green", "mint", "teal", "cyan", "blue", "indigo", "purple",
                               "pink", "brown", "gray"]

    static func named(_ name: String) -> Color {
        switch name {
        case "red": .red
        case "orange": .orange
        case "yellow": .yellow
        case "green": .green
        case "mint": .mint
        case "teal": .teal
        case "cyan": .cyan
        case "blue": .blue
        case "indigo": .indigo
        case "purple": .purple
        case "pink": .pink
        case "brown": .brown
        default: .gray
        }
    }
}

/// Pastille « en relief » : dégradé, reflet, liseré et ombre portée, symbole blanc.
struct ReliefIcon: View {
    var symbol: String
    var color: Color
    var size: CGFloat = 28

    init(_ symbol: String, color: Color, size: CGFloat = 28) {
        self.symbol = symbol
        self.color = color
        self.size = size
    }

    init(_ style: CategoryStyle, size: CGFloat = 28) {
        self.init(style.symbol, color: .named(style.colorName), size: size)
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.27, style: .continuous)
        ZStack {
            shape.fill(LinearGradient(colors: [color.mix(with: .white, by: 0.25), color, color.mix(with: .black, by: 0.25)],
                                      startPoint: .top, endPoint: .bottom))
            shape.fill(LinearGradient(colors: [.white.opacity(0.45), .white.opacity(0)], startPoint: .top, endPoint: .center))
                .padding(size * 0.06)
                .mask(shape.padding(size * 0.06))
            shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.6), .black.opacity(0.2)],
                                              startPoint: .top, endPoint: .bottom), lineWidth: max(0.5, size * 0.03))
            Image(systemName: symbol)
                .font(.system(size: size * 0.5, weight: .semibold))
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.35), radius: size * 0.03, y: size * 0.03)
        }
        .frame(width: size, height: size)
        .shadow(color: color.opacity(0.45), radius: size * 0.12, y: size * 0.07)
    }
}

/// Pastille d'état d'un résultat d'analyse.
struct StatusDot: View {
    var status: LabStatus
    var body: some View {
        Circle()
            .fill(LinearGradient(colors: [status.color.mix(with: .white, by: 0.3), status.color],
                                 startPoint: .top, endPoint: .bottom))
            .frame(width: 10, height: 10)
            .shadow(color: status.color.opacity(0.5), radius: 2, y: 1)
    }
}

extension LabStatus {
    var color: Color {
        switch self {
        case .normal: .green
        case .low: .orange
        case .high: .red
        case .unknown: .gray
        }
    }

    var label: String {
        switch self {
        case .normal: "Normal"
        case .low: "Bas"
        case .high: "Élevé"
        case .unknown: "—"
        }
    }

    var isAbnormal: Bool { self == .low || self == .high }
}
