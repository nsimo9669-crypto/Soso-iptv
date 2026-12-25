import SwiftUI

struct SearchSheet: View {
    @EnvironmentObject var app: AppModel
    let section: String
    let onPick: (CatalogItem) -> Void

    @State private var query: String = ""
    @FocusState private var focusId: String?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            Text("RECHERCHER")
                .font(.system(size: 36, weight: .semibold))
                .foregroundColor(.white)

            TextField("Nom…", text: $query)
                .textFieldStyle(PlainTextFieldStyle())
                .font(.system(size: 36, weight: .semibold))
                .foregroundColor(.white)
                .padding(21)
                .background(RoundedRectangle(cornerRadius: 12).fill(Color(hex: 0x08206E)))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.white.opacity(0.6), lineWidth: 3))
                .onChange(of: query) { _, q in
                    app.search(section: section, query: q)
                }

            ScrollView(.vertical) {
                LazyVStack(spacing: 12) {
                    ForEach(app.searchResults) { it in
                        resultatRow(it)
                    }
                    if app.searchResults.isEmpty && !query.isEmpty {
                        Text("Aucun résultat")
                            .font(.system(size: 25.5, weight: .semibold))
                            .foregroundColor(.white)
                    }
                }
            }
            .frame(maxHeight: 560)

            Text("▲▼ résultats   ·   OK ouvrir   ·   Échap pour fermer")
                .font(.system(size: 19.5, weight: .semibold))
                .foregroundColor(Color(hex: 0xB9CDF5))
        }
        .padding(60)
        .frame(width: 1080)
        .background(Color(hex: 0x061A52).ignoresSafeArea())
        .onExitCommand { dismiss() }
    }

    /// Une ligne de résultat : blanche avec un liseré doré quand elle a le
    /// focus (le curseur est toujours visible), bleue sinon.
    private func resultatRow(_ it: CatalogItem) -> some View {
        let choisi = focusId == it.id
        let texte = choisi ? Color(hex: 0x0A2A6B) : Color.white
        return Button {
            onPick(it)
        } label: {
            HStack(spacing: 14) {
                Image(systemName: "play.fill")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(choisi ? Color(hex: 0x0A2A6B) : Color(hex: 0x7CE0FF))
                Text(it.name)
                    .font(.system(size: 24, weight: choisi ? .bold : .semibold))
                    .foregroundColor(texte)
                    .lineLimit(1)
                Spacer(minLength: 0)
                if let y = it.year {
                    Text(String(y))
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(choisi ? Color(hex: 0x0A2A6B).opacity(0.75) : Color.white.opacity(0.7))
                }
            }
            .padding(.horizontal, 18)
            .frame(width: 930, height: 75)
            .background(
                RoundedRectangle(cornerRadius: 9).fill(
                    LinearGradient(colors: choisi
                                   ? [Color.white, Color(hex: 0xEEF4FF)]
                                   : [Color(hex: 0x1E63E8, alpha: 0.8), Color(hex: 0x123EA8, alpha: 0.8)],
                                   startPoint: .leading, endPoint: .trailing))
            )
            .overlay(RoundedRectangle(cornerRadius: 9)
                .stroke(choisi ? Color(hex: 0xFFD700) : Color(hex: 0x82B9FF, alpha: 0.25),
                        lineWidth: choisi ? 4 : 1.5))
        }
        .buttonStyle(BoutonSansEffet())
        .focused($focusId, equals: it.id)
    }
}
