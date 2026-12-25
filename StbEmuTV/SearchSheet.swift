import SwiftUI

struct SearchSheet: View {
    @EnvironmentObject var app: AppModel
    let section: String
    let onPick: (CatalogItem) -> Void

    @State private var query: String = ""
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 27) {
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
                .onChange(of: query) { q in
                    app.search(section: section, query: q)
                }

            ScrollView(.vertical) {
                LazyVStack(spacing: 12) {
                    ForEach(app.searchResults) { it in
                        Button {
                            onPick(it)
                        } label: {
                            RowView(title: it.name, showCat: false, showStar: false,
                                    selected: false, width: 930, height: 75, fontSize: 24)
                        }
                        .buttonStyle(PlainButtonStyle())
                    }
                    if app.searchResults.isEmpty && !query.isEmpty {
                        Text("Aucun résultat")
                            .font(.system(size: 25.5, weight: .semibold))
                            .foregroundColor(.white)
                    }
                }
            }
            .frame(maxHeight: 570)

            Text("Échap pour fermer")
                .font(.system(size: 19.5, weight: .semibold))
                .foregroundColor(Color(hex: 0xB9CDF5))
        }
        .padding(60)
        .frame(width: 1080)
        .background(Color(hex: 0x061A52).ignoresSafeArea())
        .onExitCommand { dismiss() }
    }
}
