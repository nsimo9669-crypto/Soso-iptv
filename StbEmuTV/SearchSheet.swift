import SwiftUI

struct SearchSheet: View {
    @EnvironmentObject var app: AppModel
    let section: String
    let onPick: (CatalogItem) -> Void

    @State private var query: String = ""
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("RECHERCHER")
                .font(.system(size: 24, weight: .semibold))
                .foregroundColor(.white)

            TextField("Nom…", text: $query)
                .textFieldStyle(PlainTextFieldStyle())
                .font(.system(size: 24, weight: .semibold))
                .foregroundColor(.white)
                .padding(14)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color(hex: 0x08206E)))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.white.opacity(0.6), lineWidth: 2))
                .onChange(of: query) { q in
                    app.search(section: section, query: q)
                }

            ScrollView(.vertical) {
                VStack(spacing: 8) {
                    ForEach(app.searchResults) { it in
                        Button {
                            onPick(it)
                        } label: {
                            RowView(title: it.name, showCat: false, showStar: false,
                                    selected: false, width: 620, height: 50, fontSize: 16)
                        }
                        .buttonStyle(PlainButtonStyle())
                    }
                    if app.searchResults.isEmpty && !query.isEmpty {
                        Text("Aucun résultat")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundColor(.white)
                    }
                }
            }
            .frame(maxHeight: 380)

            Text("Échap pour fermer")
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(Color(hex: 0xB9CDF5))
        }
        .padding(40)
        .frame(width: 720)
        .background(Color(hex: 0x061A52).ignoresSafeArea())
        .onExitCommand { dismiss() }
    }
}
