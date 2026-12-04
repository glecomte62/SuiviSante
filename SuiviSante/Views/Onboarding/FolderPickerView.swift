import SwiftUI

struct FolderPickerView: View {
    var previousPath: String?
    var onChoose: () -> Void

    var body: some View {
        VStack(spacing: 22) {
            ReliefIcon("heart.text.square.fill", color: .red, size: 110)
            Text("Bienvenue dans SuiviSanté").font(.largeTitle.bold())
            if let previousPath {
                Text("Le dossier médical est introuvable :\n\(previousPath)\nVérifiez qu'iCloud Drive est synchronisé, ou choisissez-le à nouveau.")
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.orange)
            } else {
                Text("Choisissez le dossier où sont rangés vos documents médicaux.\nChaque sous-dossier (Dentiste, Prise de sang, ORL…) devient une catégorie.\nVos données restent dans ce dossier, sur votre Mac et votre iCloud Drive.")
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
            }
            Button(action: onChoose) {
                Label("Choisir le dossier médical…", systemImage: "folder.badge.plus")
                    .padding(.horizontal, 8)
            }
            .controlSize(.large)
            .buttonStyle(.borderedProminent)
        }
        .padding(40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(LinearGradient(colors: [.red.opacity(0.08), .blue.opacity(0.06)], startPoint: .top, endPoint: .bottom))
    }
}
