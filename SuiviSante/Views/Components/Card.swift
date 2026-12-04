import SwiftUI

/// Carte en relief avec titre et pastille.
struct Card<Content: View>: View {
    var title: String
    var symbol: String
    var color: Color
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                ReliefIcon(symbol, color: color, size: 30)
                Text(title).font(.headline)
                Spacer()
            }
            content
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(.background)
                .overlay {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(LinearGradient(colors: [color.opacity(0.10), color.opacity(0.02)], startPoint: .top, endPoint: .bottom))
                }
                .overlay {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(LinearGradient(colors: [.white.opacity(0.7), color.opacity(0.25)],
                                                     startPoint: .top, endPoint: .bottom), lineWidth: 1)
                }
                .shadow(color: .black.opacity(0.12), radius: 8, y: 4)
        }
    }
}

/// En-tête de page : grande pastille + titre + sous-titre.
struct PageHeader: View {
    var title: String
    var subtitle: String?
    var symbol: String
    var color: Color

    var body: some View {
        HStack(spacing: 14) {
            ReliefIcon(symbol, color: color, size: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.title.bold())
                if let subtitle { Text(subtitle).foregroundStyle(.secondary) }
            }
            Spacer()
        }
    }
}

struct EmptyHint: View {
    var text: String
    var symbol: String = "tray"
    var body: some View {
        ContentUnavailableView(text, systemImage: symbol)
    }
}

enum Fmt {
    static func day(_ d: Date) -> String { d.formatted(date: .abbreviated, time: .omitted) }
    static func dayTime(_ d: Date) -> String { d.formatted(date: .abbreviated, time: .shortened) }
    static func number(_ v: Double) -> String { v.formatted(.number.precision(.fractionLength(0...2))) }

    static func range(_ low: Double?, _ high: Double?) -> String {
        switch (low, high) {
        case let (l?, h?): "\(number(l)) – \(number(h))"
        case let (nil, h?): "< \(number(h))"
        case let (l?, nil): "> \(number(l))"
        default: ""
        }
    }
}
