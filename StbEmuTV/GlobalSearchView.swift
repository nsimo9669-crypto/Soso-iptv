import SwiftUI

/// Recherche globale : un seul champ pour les chaînes, les films et les séries.
/// Les lignes de résultat sont des boutons focusables avec un curseur visible
/// (blanc, liseré doré) pour savoir ce qu'on sélectionne avant d'appuyer sur OK.
struct GlobalSearchView: View {
    @EnvironmentObject var app: AppModel
    @State private var query: String = ""
    @FocusState private var focusId: String?

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear
                .frame(width: 1920, height: 1080)
                .contentShape(Rectangle())
            HeaderView(section: "RECHERCHE", title: "FILMS · SÉRIES · CHAÎNES")
            VStack(alignment: .leading, spacing: 22) {
                champRecherche
                ScrollView(.vertical) {
                    LazyVStack(alignment: .leading, spacing: 20) {
                        if !app.rechercheChaines.isEmpty {
                            titreSection("CHAÎNES TV (\(app.rechercheChaines.count))")
                            ForEach(app.rechercheChaines) { it in
                                ligne(it, badge: "TV", cle: "tv-\(it.id)") { ouvrirChaine(it) }
                            }
                        }
                        if !app.rechercheVod.isEmpty {
                            titreSection("FILMS (\(app.rechercheVod.count))")
                            ForEach(app.rechercheVod) { it in
                                ligne(it, badge: "FILM", cle: "vod-\(it.id)") { app.playVod(it) }
                            }
                        }
                        if !app.rechercheSeries.isEmpty {
                            titreSection("SÉRIES (\(app.rechercheSeries.count))")
                            ForEach(app.rechercheSeries) { it in
                                ligne(it, badge: "SÉRIE", cle: "serie-\(it.id)") { app.openEpisodes(it) }
                            }
                        }
                        if !query.isEmpty && app.rechercheChaines.isEmpty
                            && app.rechercheVod.isEmpty && app.rechercheSeries.isEmpty {
                            Text("Aucun résultat")
                                .font(.system(size: 25.5, weight: .semibold))
                                .foregroundColor(.white)
                        }
                    }
                    .padding(.bottom, 40)
                }
                .frame(width: 1150, height: 660, alignment: .topLeading)
                Text("▲▼ résultats   ·   OK ouvrir   ·   Échap retour")
                    .font(.system(size: 19.5, weight: .semibold))
                    .foregroundColor(Color(hex: 0xB6C1D2))
            }
            .offset(x: 225, y: 130)
        }
        .frame(width: 1920, height: 1080, alignment: .topLeading)
        .onExitCommand { app.back() }
        .onDisappear { app.rechercherTout("") }
    }

    private var champRecherche: some View {
        TextField("Nom d'un film, d'une série ou d'une chaîne…", text: $query)
            .textFieldStyle(PlainTextFieldStyle())
            .font(.system(size: 30, weight: .semibold))
            .foregroundColor(.white)
            .padding(18)
            .frame(width: 1100)
            .background(RoundedRectangle(cornerRadius: 12).fill(Color(hex: 0x1A1E26)))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.white.opacity(0.6), lineWidth: 3))
            .onChange(of: query) { _, q in
                app.rechercherTout(q)
            }
    }

    private func titreSection(_ t: String) -> some View {
        Text(t)
            .font(.system(size: 22, weight: .heavy))
            .foregroundColor(Color(hex: 0x9CC4D8))
    }

    private func ligne(_ it: CatalogItem, badge: String, cle: String, action: @escaping () -> Void) -> some View {
        let choisi = focusId == cle
        let texte = choisi ? Color(hex: 0x14171C) : Color.white
        let badgeFond = choisi ? Color(hex: 0x3E76B0) : Color(hex: 0x74AFC9)
        return Button(action: action) {
            HStack(spacing: 16) {
                Text(badge)
                    .font(.system(size: 15, weight: .heavy))
                    .foregroundColor(choisi ? Color.white : Color(hex: 0x14171C))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .frame(width: 84, alignment: .center)
                    .background(Capsule().fill(badgeFond))
                Text(it.name)
                    .font(.system(size: 24, weight: choisi ? .bold : .semibold))
                    .foregroundColor(texte)
                    .lineLimit(1)
                Spacer(minLength: 0)
                if let y = it.year {
                    Text(String(y))
                        .font(.system(size: 19, weight: .semibold))
                        .foregroundColor(choisi ? Color(hex: 0x14171C).opacity(0.75) : Color.white.opacity(0.7))
                }
                Image(systemName: "chevron.right")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundColor(choisi ? Color(hex: 0x14171C).opacity(0.7) : Color.white.opacity(0.35))
            }
            .padding(.horizontal, 18)
            .frame(width: 1100, height: 72)
            .background(
                RoundedRectangle(cornerRadius: 9).fill(
                    LinearGradient(colors: choisi
                                   ? [Color.white, Color(hex: 0xE4E8EE)]
                                   : [Color(hex: 0x3E76B0), Color(hex: 0x212630)],
                                   startPoint: .leading, endPoint: .trailing))
            )
            .overlay(RoundedRectangle(cornerRadius: 9)
                .stroke(choisi ? Color(hex: 0xE0A94A) : Color(hex: 0x8FAACB, alpha: 0.25),
                        lineWidth: choisi ? 4 : 1.5))
            .scaleEffect(choisi ? 1.015 : 1.0)
        }
        .buttonStyle(BoutonSansEffet())
        .focused($focusId, equals: cle)
    }

    private func ouvrirChaine(_ it: CatalogItem) {
        guard let ch = app.channels.first(where: { $0.id == it.id }) else { return }
        let list = app.channelsFor(ch.genreId)
        if let i = list.firstIndex(where: { $0.id == ch.id }) {
            app.playChannel(list, index: i)
        } else {
            app.playChannel([ch], index: 0)
        }
    }
}
