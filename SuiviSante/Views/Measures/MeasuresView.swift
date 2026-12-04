import Charts
import SwiftData
import SwiftUI

struct MeasuresView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \MeasureType.sortOrder) private var types: [MeasureType]
    @State private var selection: MeasureType.ID?
    @State private var addingMeasure = false
    @State private var editingType: MeasureType?
    @State private var creatingType = false

    var body: some View {
        let selected = types.first { $0.id == selection } ?? types.first
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                PageHeader(title: "Mesures", subtitle: "Poids, tension, fréquence cardiaque…", symbol: "scalemass.fill", color: .orange)
                Button { addingMeasure = true } label: { Label("Nouvelle mesure", systemImage: "plus.circle.fill") }
                    .disabled(selected == nil)
            }
            HSplitView {
                List(selection: $selection) {
                    ForEach(types) { t in
                        HStack {
                            ReliefIcon(t.symbol, color: .named(t.colorName), size: 26)
                            Text(t.name)
                            Spacer()
                            if let last = t.measures.max(by: { $0.date < $1.date }) {
                                Text("\(Fmt.number(last.value)) \(t.unit)").monospacedDigit().foregroundStyle(.secondary)
                            }
                        }
                        .tag(t.id)
                        .contextMenu { Button("Modifier le type…") { editingType = t } }
                    }
                }
                .safeAreaInset(edge: .bottom) {
                    Button { creatingType = true } label: { Label("Nouveau type de mesure", systemImage: "plus") }
                        .buttonStyle(.borderless).padding(8)
                }
                .frame(minWidth: 240, idealWidth: 270)
                Group {
                    if let selected { MeasureDetail(type: selected) } else { EmptyHint(text: "Aucun type de mesure") }
                }
                .frame(minWidth: 420, maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .padding()
        .sheet(isPresented: $addingMeasure) { if let selected { MeasureEditor(type: selected, measure: nil) } }
        .sheet(isPresented: $creatingType) { MeasureTypeEditor(type: nil, nextOrder: (types.map(\.sortOrder).max() ?? 0) + 1) }
        .sheet(item: $editingType) { MeasureTypeEditor(type: $0, nextOrder: 0) }
    }
}

private struct MeasureDetail: View {
    var type: MeasureType
    @State private var editing: Measure?

    var body: some View {
        let measures = type.measures.sorted { $0.date < $1.date }
        let color = Color.named(type.colorName)
        ScrollView {
            VStack(spacing: 16) {
                Card(title: type.name, symbol: type.symbol, color: color) {
                    if measures.isEmpty {
                        Text("Aucune mesure pour l'instant.").foregroundStyle(.secondary)
                    } else {
                        Chart(measures) { m in
                            AreaMark(x: .value("Date", m.date), y: .value(type.unit, m.value))
                                .foregroundStyle(LinearGradient(colors: [color.opacity(0.3), color.opacity(0.02)],
                                                                startPoint: .top, endPoint: .bottom))
                                .interpolationMethod(.monotone)
                            LineMark(x: .value("Date", m.date), y: .value(type.unit, m.value))
                                .foregroundStyle(color.gradient).lineStyle(StrokeStyle(lineWidth: 3))
                                .interpolationMethod(.monotone)
                            PointMark(x: .value("Date", m.date), y: .value(type.unit, m.value)).foregroundStyle(color)
                        }
                        .chartYScale(domain: .automatic(includesZero: false))
                        .chartYAxisLabel(type.unit)
                        .frame(height: 260)
                    }
                }
                if !measures.isEmpty {
                    Card(title: "Historique", symbol: "list.bullet", color: .gray) {
                        ForEach(measures.reversed()) { m in
                            Button { editing = m } label: {
                                HStack {
                                    Text(Fmt.dayTime(m.date))
                                    Spacer()
                                    if !m.note.isEmpty { Text(m.note).foregroundStyle(.secondary).lineLimit(1) }
                                    Text("\(Fmt.number(m.value)) \(type.unit)").monospacedDigit().bold()
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            Divider()
                        }
                    }
                }
            }
            .padding(.leading, 8)
        }
        .sheet(item: $editing) { MeasureEditor(type: type, measure: $0) }
    }
}

struct MeasureEditor: View {
    var type: MeasureType
    var measure: Measure?
    @Environment(\.modelContext) private var context
    @State private var date = Date()
    @State private var valueText = ""
    @State private var note = ""

    var body: some View {
        EditorSheet(title: type.name, symbol: type.symbol, color: .named(type.colorName),
                    canSave: NumberParsing.double(valueText) != nil, onSave: save,
                    onDelete: measure.map { m in { context.delete(m); try? context.save() } }) {
            DatePicker("Date", selection: $date)
            TextField("Valeur (\(type.unit))", text: $valueText)
            TextField("Note", text: $note)
        }
        .onAppear {
            guard let m = measure else { return }
            date = m.date; valueText = Fmt.number(m.value); note = m.note
        }
    }

    private func save() {
        guard let value = NumberParsing.double(valueText) else { return }
        let m = measure ?? Measure(date: date, value: value, type: type)
        if measure == nil { context.insert(m) }
        m.date = date; m.value = value; m.note = note
        try? context.save()
    }
}

struct MeasureTypeEditor: View {
    var type: MeasureType?
    var nextOrder: Int
    @Environment(\.modelContext) private var context
    @State private var name = ""
    @State private var unit = ""
    @State private var symbol = "heart.fill"
    @State private var colorName = "blue"

    private let symbols = ["scalemass.fill", "heart.fill", "heart.text.square.fill", "waveform.path.ecg", "lungs.fill",
                           "thermometer.medium", "drop.fill", "bed.double.fill", "figure.walk", "flame.fill", "ruler.fill",
                           "moon.zzz.fill"]

    var body: some View {
        EditorSheet(title: type == nil ? "Nouveau type de mesure" : "Type de mesure", symbol: symbol, color: .named(colorName),
                    canSave: !name.isEmpty, onSave: save,
                    onDelete: type.map { t in { context.delete(t); try? context.save() } }) {
            TextField("Nom", text: $name, prompt: Text("ex. Glycémie capillaire"))
            TextField("Unité", text: $unit, prompt: Text("ex. mg/dL"))
            Picker("Symbole", selection: $symbol) {
                ForEach(symbols, id: \.self) { Label($0, systemImage: $0).labelStyle(.iconOnly).tag($0) }
            }
            Picker("Couleur", selection: $colorName) {
                ForEach(Color.paletteNames, id: \.self) { Text($0.capitalized).tag($0) }
            }
        }
        .onAppear {
            guard let t = type else { return }
            name = t.name; unit = t.unit; symbol = t.symbol; colorName = t.colorName
        }
    }

    private func save() {
        let t = type ?? MeasureType(name: name, unit: unit, symbol: symbol, colorName: colorName, sortOrder: nextOrder)
        if type == nil { context.insert(t) }
        t.name = name; t.unit = unit; t.symbol = symbol; t.colorName = colorName
        try? context.save()
    }
}
