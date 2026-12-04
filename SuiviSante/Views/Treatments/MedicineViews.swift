import SwiftUI

/// Pastille de statut d'un médicament retiré ou suspendu.
struct MedicineStatusBadge: View {
    var status: MedicineStatus

    var body: some View {
        if status != .authorized {
            Label(status.label, systemImage: status == .revoked ? "xmark.octagon.fill" : "pause.circle.fill")
                .font(.caption.bold())
                .padding(.horizontal, 8).padding(.vertical, 3)
                .background(Capsule().fill((status == .revoked ? Color.red : .orange).opacity(0.15)))
                .foregroundStyle(status == .revoked ? .red : .orange)
        }
    }
}

/// Une suggestion de la liste des médicaments.
struct MedicineSuggestionRow: View {
    var entry: MedicineEntry

    var body: some View {
        HStack(spacing: 10) {
            ReliefIcon("pills.fill", color: entry.status == .authorized ? .teal : .gray, size: 24)
            VStack(alignment: .leading, spacing: 1) {
                Text(entry.fullName).lineLimit(1)
                Text([entry.substancesText, entry.company].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            MedicineStatusBadge(status: entry.status)
        }
        .contentShape(Rectangle())
    }
}

/// Fiche d'information d'un médicament de la liste officielle.
struct MedicineInfoView: View {
    var entry: MedicineEntry
    var onUnlink: (() -> Void)?
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(entry.fullName).font(.headline)
                Spacer()
                MedicineStatusBadge(status: entry.status)
            }
            Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 12, verticalSpacing: 4) {
                if !entry.substances.isEmpty {
                    GridRow {
                        Text("Principe actif").foregroundStyle(.secondary)
                        Text(entry.substances.map { [$0.name, $0.strength].filter { !$0.isEmpty }.joined(separator: " ") }
                            .joined(separator: "\n"))
                    }
                }
                if !entry.form.isEmpty {
                    GridRow {
                        Text("Forme").foregroundStyle(.secondary)
                        Text([entry.form, entry.route.lowercased()].filter { !$0.isEmpty }.joined(separator: ", "))
                    }
                }
                if !entry.atc.isEmpty {
                    GridRow { Text("Code ATC").foregroundStyle(.secondary); Text(entry.atc).monospaced() }
                }
                if !entry.company.isEmpty {
                    GridRow { Text("Laboratoire").foregroundStyle(.secondary); Text(entry.company) }
                }
            }
            .font(.callout)
            HStack {
                if let url = URL(string: entry.leaflet), !entry.leaflet.isEmpty {
                    Button { openURL(url) } label: { Label("Notice", systemImage: "doc.text.fill") }
                }
                if let url = URL(string: entry.spc), !entry.spc.isEmpty {
                    Button { openURL(url) } label: { Label("RCP", systemImage: "doc.richtext.fill") }
                }
                if entry.leaflet.isEmpty && entry.spc.isEmpty {
                    Text("Pas de notice en ligne pour ce médicament.").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                if let onUnlink {
                    Button("Délier", action: onUnlink).buttonStyle(.link)
                        .help("Ne plus relier ce traitement à la liste officielle")
                }
            }
        }
    }
}

/// Avertissement « même molécule » (traitements en cours partageant un principe actif).
struct SubstanceOverlapWarning: View {
    var substances: [String]
    var others: [String]

    var body: some View {
        Label {
            Text("Même principe actif (\(substances.joined(separator: ", ").lowercased())) que : \(others.joined(separator: ", "))")
        } icon: {
            Image(systemName: "exclamationmark.triangle.fill")
        }
        .font(.callout)
        .foregroundStyle(.orange)
    }
}

/// État et mise à jour de la liste des médicaments (Réglages et page Traitements).
struct MedicineCatalogPanel: View {
    @State private var store = MedicineCatalogStore.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                ReliefIcon("cross.vial.fill", color: .teal, size: 36)
                VStack(alignment: .leading) {
                    Text("Liste des médicaments belges").font(.title3.bold())
                    Text("Source : base officielle SAM (AFMPS, INAMI, CBIP), données ouvertes")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            if let file = store.catalog?.file {
                let authorized = file.entries.lazy.filter { $0.status == .authorized }.count
                Text("Base du \(MedicineCatalogStore.displayDate(file.exportDate)) — \(file.entries.count) médicaments, dont \(authorized) autorisés")
            } else if let error = store.loadError {
                Label(error, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            } else {
                ProgressView().controlSize(.small)
            }
            switch store.updateState {
            case .idle: EmptyView()
            case .downloading(let p):
                ProgressView(value: p) { Text("Téléchargement de la base officielle (environ 120 Mo)…") }
            case .reading(let n):
                ProgressView { Text("Lecture de la base… \(n) médicaments") }.progressViewStyle(.linear)
            case .done(let msg): Label("Liste mise à jour : \(msg)", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
            case .failed(let msg): Label("Échec de la mise à jour : \(msg)", systemImage: "xmark.octagon.fill").foregroundStyle(.red)
            }
            HStack {
                Spacer()
                Button { store.update() } label: { Label("Mettre à jour la liste", systemImage: "arrow.down.circle.fill") }
                    .disabled(store.updateState.isRunning)
            }
            Text("La mise à jour prend une à deux minutes. Elle ne transmet aucune donnée personnelle.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .padding(20)
        .frame(width: 480)
        .onAppear { store.loadIfNeeded() }
    }
}
