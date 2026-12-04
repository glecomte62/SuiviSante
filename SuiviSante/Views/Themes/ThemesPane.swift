import Charts
import SwiftData
import SwiftUI

extension LabTheme {
    func markers(in all: [LabMarker]) -> [LabMarker] {
        all.filter { !$0.results.isEmpty && contains(markerKey: $0.key) }.sorted { $0.name < $1.name }
    }
}

extension TrendDirection {
    var color: Color {
        switch self {
        case .improving: .green
        case .worsening: .red
        case .stable, .changed: .secondary
        }
    }

    var label: String {
        switch self {
        case .improving: "s'améliore"
        case .worsening: "se dégrade"
        case .stable: "stable"
        case .changed: "évolue"
        }
    }
}

/// Évolution d'un marqueur entre son premier et son dernier résultat.
struct MarkerTrend {
    var first: LabResult
    var last: LabResult
    var direction: TrendDirection
    var delta: Double { last.value - first.value }

    init?(_ marker: LabMarker) {
        let sorted = marker.sortedResults
        guard sorted.count >= 2, let f = sorted.first, let l = sorted.last else { return nil }
        first = f
        last = l
        direction = TrendEvaluator.direction(first: f.value, last: l.value, range: l.range)
    }

    var deltaText: String {
        let sign = delta > 0 ? "+" : (delta < 0 ? "−" : "")
        return "\(sign)\(Fmt.number(abs(delta))) \(last.unit) depuis le \(Fmt.day(first.date))"
    }

    var arrow: String { delta > 0 ? "arrow.up.right" : (delta < 0 ? "arrow.down.right" : "arrow.right") }
}

struct ThemesPane: View {
    @Query(sort: \LabMarker.name) private var markers: [LabMarker]
    @State private var selected: LabTheme?

    var body: some View {
        if let selected {
            ThemeDetailView(theme: selected, markers: selected.markers(in: markers)) { self.selected = nil }
        } else {
            let themes = LabTheme.all.filter { !$0.markers(in: markers).isEmpty }
            if themes.isEmpty {
                EmptyHint(text: "Importez un bilan pour voir vos suivis", symbol: "square.grid.3x3.square")
            } else {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 280), spacing: 16, alignment: .top)], spacing: 16) {
                        ForEach(themes) { theme in
                            Button { selected = theme } label: { ThemeCard(theme: theme, markers: theme.markers(in: markers)) }
                                .buttonStyle(.plain)
                        }
                    }
                    .padding(4)
                }
            }
        }
    }
}

struct ThemeCard: View {
    var theme: LabTheme
    var markers: [LabMarker]

    var body: some View {
        let abnormal = markers.filter { $0.latest?.status.isAbnormal ?? false }
        let trends = markers.compactMap(MarkerTrend.init)
        let better = trends.filter { $0.direction == .improving }.count
        let worse = trends.filter { $0.direction == .worsening }.count
        Card(title: theme.title, symbol: theme.symbol, color: .named(theme.colorName)) {
            HStack {
                if abnormal.isEmpty {
                    Label("Tout est dans les normes", systemImage: "checkmark.seal.fill").foregroundStyle(.green)
                } else {
                    Label("\(abnormal.count) hors normes", systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red)
                }
                Spacer()
                Text(markers.count == 1 ? "1 analyse" : "\(markers.count) analyses").foregroundStyle(.secondary)
            }
            if !abnormal.isEmpty {
                Text(abnormal.map(\.name).joined(separator: ", ")).font(.caption).foregroundStyle(.secondary).lineLimit(2)
            }
            if !trends.isEmpty {
                HStack(spacing: 14) {
                    Label("\(better) en mieux", systemImage: "arrow.up.heart.fill").foregroundStyle(.green)
                    Label("\(worse) en moins bien", systemImage: "arrow.down.heart.fill").foregroundStyle(worse > 0 ? .red : .secondary)
                }
                .font(.callout)
            }
        }
    }
}

struct ThemeDetailView: View {
    var theme: LabTheme
    var markers: [LabMarker]
    var onBack: () -> Void
    @Query(sort: \LabReport.date) private var reports: [LabReport]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Button(action: onBack) { Label("Tous les suivis", systemImage: "chevron.left") }
                    Spacer()
                }
                PageHeader(title: theme.title, subtitle: markers.count == 1 ? "1 analyse suivie" : "\(markers.count) analyses suivies", symbol: theme.symbol,
                           color: .named(theme.colorName))
                if theme.combinedChart { combined }
                if theme.id == "lipides" { ratioCard }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 340), spacing: 16, alignment: .top)], spacing: 16) {
                    ForEach(markers) { MarkerMiniCard(marker: $0) }
                }
            }
            .padding(4)
        }
    }

    private var combined: some View {
        Card(title: "Vue d'ensemble", symbol: "chart.xyaxis.line", color: .named(theme.colorName)) {
            Chart {
                ForEach(markers) { m in
                    ForEach(m.sortedResults) { r in
                        LineMark(x: .value("Date", r.date), y: .value("Valeur", r.value))
                            .foregroundStyle(by: .value("Analyse", m.name))
                            .lineStyle(StrokeStyle(lineWidth: 3))
                            .symbol(by: .value("Analyse", m.name))
                    }
                }
            }
            .chartYAxisLabel(markers.first?.latest?.unit ?? "")
            .frame(height: 260)
        }
    }

    /// Rapport cholestérol total / HDL par bilan.
    private var ratioCard: some View {
        let total = markers.first { $0.key.hasPrefix("cholesterol total") }
        let hdl = markers.first { $0.key.split(separator: " ").first == "hdl" }
        let rows: [(Date, Double)] = reports.compactMap { report in
            guard let t = report.results.first(where: { $0.marker === total })?.value,
                  let h = report.results.first(where: { $0.marker === hdl })?.value, h > 0 else { return nil }
            return (report.date, t / h)
        }
        return Group {
            if !rows.isEmpty {
                Card(title: "Rapport cholestérol total / HDL", symbol: "divide.circle.fill", color: .orange) {
                    ForEach(rows, id: \.0) { row in
                        HStack {
                            Text(Fmt.day(row.0))
                            Spacer()
                            Text(row.1.formatted(.number.precision(.fractionLength(1))))
                                .font(.title3.monospacedDigit().bold())
                                .foregroundStyle(row.1 < 5 ? .green : .red)
                        }
                    }
                    Text("Repère indicatif couramment utilisé : moins de 5. À interpréter avec votre médecin.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }
}

struct MarkerMiniCard: View {
    var marker: LabMarker

    var body: some View {
        let results = marker.sortedResults
        let last = results.last
        let trend = MarkerTrend(marker)
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                StatusDot(status: last?.status ?? .unknown)
                Text(marker.name).font(.headline).lineLimit(1)
                Spacer()
                if let last {
                    Text("\(last.valueText) \(last.unit)").font(.headline.monospacedDigit())
                        .foregroundStyle(last.status.isAbnormal ? last.status.color : .primary)
                }
            }
            if let trend {
                Label(trend.deltaText, systemImage: trend.arrow)
                    .font(.caption).foregroundStyle(trend.direction.color)
            }
            Chart {
                if let range = last?.range, let first = results.first?.date, let end = results.last?.date {
                    let lo = range.low ?? min(results.map(\.value).min() ?? 0, range.high ?? 0) * 0.8
                    let hi = range.high ?? max(results.map(\.value).max() ?? 0, range.low ?? 0) * 1.2
                    RectangleMark(xStart: .value("", first.addingTimeInterval(-86400 * 15)),
                                  xEnd: .value("", end.addingTimeInterval(86400 * 15)),
                                  yStart: .value("", lo), yEnd: .value("", hi))
                        .foregroundStyle(.green.opacity(0.15))
                }
                ForEach(results) { r in
                    LineMark(x: .value("Date", r.date), y: .value("Valeur", r.value)).foregroundStyle(.blue)
                    PointMark(x: .value("Date", r.date), y: .value("Valeur", r.value))
                        .foregroundStyle(r.status.isAbnormal ? r.status.color : .blue)
                }
            }
            .chartYScale(domain: .automatic(includesZero: false))
            .chartXAxis(.hidden)
            .frame(height: 110)
            if let last { Text("Référence : \(last.referenceText)").font(.caption2).foregroundStyle(.secondary) }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 14).fill(.background).shadow(color: .black.opacity(0.10), radius: 6, y: 3))
    }
}
