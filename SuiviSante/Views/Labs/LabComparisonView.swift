import SwiftData
import SwiftUI

/// Tableau comparatif : marqueurs en lignes, bilans en colonnes (du plus récent au plus ancien).
struct LabComparisonView: View {
    @Query(sort: \LabReport.date, order: .reverse) private var reports: [LabReport]
    @Query(sort: \LabMarker.name) private var markers: [LabMarker]

    var body: some View {
        let shown = markers.filter { !$0.results.isEmpty }
            .sorted { ($0.categoryLabel, $0.name) < ($1.categoryLabel, $1.name) }
        let cells: [String: [PersistentIdentifier: LabResult]] = Dictionary(
            shown.map { m in
                (m.key, Dictionary(m.results.compactMap { r in r.report.map { ($0.persistentModelID, r) } },
                                   uniquingKeysWith: { a, _ in a }))
            }, uniquingKeysWith: { a, _ in a })

        if reports.isEmpty {
            EmptyHint(text: "Aucun bilan", symbol: "tablecells")
        } else {
            ScrollView([.horizontal, .vertical]) {
                Grid(alignment: .leading, horizontalSpacing: 0, verticalSpacing: 0) {
                    GridRow {
                        Text("Analyse").bold().frame(width: 230, alignment: .leading).padding(6)
                        ForEach(reports) { r in
                            VStack(spacing: 2) {
                                Text(Fmt.day(r.date)).bold()
                                if r.fromHistory { Text("historique").font(.caption2).foregroundStyle(.secondary) }
                            }
                            .frame(width: 110).padding(6)
                        }
                    }
                    .background(.red.opacity(0.12))
                    ForEach(Array(shown.enumerated()), id: \.element.id) { index, m in
                        if index == 0 || shown[index - 1].categoryLabel != m.categoryLabel {
                            GridRow {
                                Text(m.categoryLabel).font(.caption.bold()).foregroundStyle(.secondary)
                                    .padding(.top, 10).padding(.horizontal, 6)
                                    .gridCellColumns(reports.count + 1)
                            }
                        }
                        GridRow {
                            Text(m.name).lineLimit(1).frame(width: 230, alignment: .leading).padding(6)
                            ForEach(reports) { r in
                                let cell = cells[m.key]?[r.persistentModelID]
                                Text(cell.map { "\($0.valueText)" } ?? "")
                                    .monospacedDigit()
                                    .fontWeight(cell?.status.isAbnormal == true ? .bold : .regular)
                                    .foregroundStyle(cell?.status.isAbnormal == true ? cell!.status.color : .primary)
                                    .frame(width: 110).padding(6)
                                    .background(cell?.status.isAbnormal == true ? cell!.status.color.opacity(0.10) : .clear)
                            }
                        }
                        .background(index.isMultiple(of: 2) ? Color.primary.opacity(0.03) : .clear)
                    }
                }
            }
            .background(RoundedRectangle(cornerRadius: 12).fill(.background).shadow(color: .black.opacity(0.08), radius: 6, y: 3))
        }
    }
}
