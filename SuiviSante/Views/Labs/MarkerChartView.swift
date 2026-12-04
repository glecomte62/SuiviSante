import Charts
import SwiftUI

struct MarkerChartView: View {
    var marker: LabMarker

    var body: some View {
        let results = marker.sortedResults
        let last = results.last
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .firstTextBaseline) {
                    Text(marker.name).font(.title2.bold())
                    Text(marker.categoryLabel).foregroundStyle(.secondary)
                    Spacer()
                    if let last {
                        VStack(alignment: .trailing) {
                            Text("\(last.valueText) \(last.unit)").font(.title2.monospacedDigit().bold())
                                .foregroundStyle(last.status.isAbnormal ? last.status.color : .primary)
                            Text("Référence : \(last.referenceText)").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                Card(title: "Évolution", symbol: "chart.xyaxis.line", color: .red) {
                    chart(results).frame(height: 280)
                    HStack(spacing: 16) {
                        legend(color: .green.opacity(0.3), text: "Zone normale")
                        legend(color: .red, text: "Hors normes")
                        HStack(spacing: 4) {
                            Circle().strokeBorder(.blue, lineWidth: 2).frame(width: 10, height: 10)
                            Text("Valeur historique (antériorité)")
                        }
                    }
                    .font(.caption).foregroundStyle(.secondary)
                }
                Card(title: "Valeurs", symbol: "list.number", color: .blue) {
                    Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: 8) {
                        ForEach(results.reversed()) { r in
                            GridRow {
                                StatusDot(status: r.status)
                                Text(Fmt.day(r.date))
                                Text("\(r.valueText) \(r.unit)").monospacedDigit().bold()
                                Text(r.referenceText).foregroundStyle(.secondary)
                                Text(r.report?.fromHistory == true ? "historique" : "").font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            .padding()
        }
    }

    private func legend(color: Color, text: String) -> some View {
        HStack(spacing: 4) {
            RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 14, height: 10)
            Text(text)
        }
    }

    @ViewBuilder
    private func chart(_ results: [LabResult]) -> some View {
        let values = results.map(\.value)
        let range = results.last?.range
        let bounds = values + [range?.low, range?.high].compactMap { $0 }
        let minY = bounds.min() ?? 0
        let maxY = bounds.max() ?? 1
        let pad = max((maxY - minY) * 0.15, abs(maxY) * 0.05, 0.1)
        let yLow = max(minY - pad, minY >= 0 ? 0 : minY - pad)
        let yHigh = maxY + pad
        let first = results.first?.date ?? Date()
        let lastDate = results.last?.date ?? Date()
        let xStart = Calendar.current.date(byAdding: .day, value: -20, to: first) ?? first
        let xEnd = Calendar.current.date(byAdding: .day, value: 20, to: lastDate) ?? lastDate

        Chart {
            if let range {
                RectangleMark(xStart: .value("Début", xStart), xEnd: .value("Fin", xEnd),
                              yStart: .value("Bas", range.low ?? yLow), yEnd: .value("Haut", range.high ?? yHigh))
                    .foregroundStyle(LinearGradient(colors: [.green.opacity(0.22), .green.opacity(0.10)],
                                                    startPoint: .top, endPoint: .bottom))
            }
            ForEach(results) { r in
                LineMark(x: .value("Date", r.date), y: .value("Valeur", r.value))
                    .foregroundStyle(.blue.gradient)
                    .lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round))
                    .interpolationMethod(.monotone)
                PointMark(x: .value("Date", r.date), y: .value("Valeur", r.value))
                    .symbol {
                        let color = r.status.isAbnormal ? r.status.color : .blue
                        if r.report?.fromHistory == true {
                            Circle().strokeBorder(color, lineWidth: 2.5).background(Circle().fill(.background)).frame(width: 12, height: 12)
                        } else {
                            Circle().fill(color.gradient).frame(width: 12, height: 12).shadow(color: color.opacity(0.5), radius: 3, y: 1)
                        }
                    }
                    .annotation(position: .top, spacing: 6) {
                        Text(r.valueText).font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
                    }
            }
        }
        .chartXScale(domain: xStart...xEnd)
        .chartYScale(domain: yLow...yHigh)
        .chartYAxisLabel(marker.unit.isEmpty ? (results.last?.unit ?? "") : marker.unit)
    }
}
