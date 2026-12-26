import SwiftUI

/// FAVORITE GENRES / DELETE GENRES : marque les catégories favorites ou
/// supprime (masque) les catégories inutiles. Gauche/droite : LIVE / VOD / SÉRIE.
struct GenresPickerView: View {
    @EnvironmentObject var app: AppModel
    let mode: String   // "fav" ou "del"

    @State private var section: String = "live"
    @State private var sel: Int = 0
    @State private var son: Bool = false
    @State private var accelerateur = Accelerateur()

    private var genres: [Genre] { app.allCatGenres(section) }

    private var titre: String {
        (mode == "fav" ? "FAVORITE GENRES" : "DELETE GENRES") + " — " + AppModel.tileLabel(section)
    }

    private var menuActions: [TVMenuAction] {
        let list = genres
        guard sel >= 0, sel < list.count else { return [] }
        let g = list[sel]
        var acts: [TVMenuAction] = []
        if mode == "fav" {
            let fav = app.isFavCat(section, g.id)
            acts.append(TVMenuAction(title: fav ? "Retirer des favoris" : "Ajouter aux favoris",
                                     symbol: fav ? "star.slash" : "star") {
                app.toggleFavCat(section, g.id)
            })
        } else {
            let cache = app.isHiddenCategory(section, g.id)
            acts.append(TVMenuAction(title: cache ? "Réafficher la catégorie" : "Supprimer la catégorie",
                                     symbol: cache ? "eye" : "trash", destructive: !cache) {
                app.toggleHiddenCategory(section, g.id)
            })
        }
        acts.append(TVMenuAction(title: "Déplacer en haut", symbol: "arrow.up.to.line") {
            app.moveCategory(section: section, id: g.id, toTop: true)
        })
        acts.append(TVMenuAction(title: "Déplacer en bas", symbol: "arrow.down.to.line") {
            app.moveCategory(section: section, id: g.id, toTop: false)
        })
        if mode == "del" {
            acts.append(TVMenuAction(title: "Tout réafficher", symbol: "arrow.counterclockwise") {
                app.unhideAllCategories()
            })
        }
        return acts
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear
                .frame(width: 1920, height: 1080)
                .contentShape(Rectangle())
            HeaderView(section: mode == "fav" ? "FAVORITE GENRES" : "DELETE GENRES", title: AppModel.tileLabel(section))
            listPanel
            footer
        }
        .frame(width: 1920, height: 1080, alignment: .topLeading)
        .navigationSonore(alternance: son, menu: menuActions, onSelect: activerSelection,
                          onMove: { dir in move(dir) })
        .onExitCommand { app.back() }
        .onAppear {
            if app.section == "vod" || app.section == "series" { section = app.section }
            clampSel()
        }
        .onChange(of: section) { _ in sel = 0; clampSel() }
        .onChange(of: genres.count) { _ in clampSel() }
    }

    private func clampSel() {
        let n = genres.count
        sel = n == 0 ? 0 : min(max(0, sel), n - 1)
    }

    private var listPanel: some View {
        let all = genres
        let total = all.count
        let visibleCount = 7
        let start = total <= visibleCount ? 0 : min(max(0, sel - 3), total - visibleCount)
        let end = min(total, start + visibleCount)
        let slice: [Genre] = start < end ? Array(all[start..<end]) : []
        return ZStack(alignment: .top) {
            RoundedRectangle(cornerRadius: 15).fill(Color(hex: 0x1A1E26, alpha: 0.40))
            VStack(spacing: 15) {
                ForEach(Array(slice.enumerated()), id: \.element.id) { off, g in
                    let idx = start + off
                    let cache = app.isHiddenCategory(section, g.id)
                    RowView(title: g.title,
                            showCat: false,
                            showStar: mode == "fav",
                            isFav: app.isFavCat(section, g.id),
                            selected: idx == sel,
                            width: 900,
                            height: 81,
                            fontSize: 24,
                            value: mode == "del" ? (cache ? "SUPPRIMÉ" : "") : "")
                }
                if total == 0 {
                    Text("Aucune catégorie")
                        .font(.system(size: 25.5, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(width: 900, height: 81)
                }
                Spacer(minLength: 0)
            }
            .padding(15)
        }
        .frame(width: 930, height: 696, alignment: .top)
        .overlay(RoundedRectangle(cornerRadius: 15).stroke(Color(hex: 0x6F93BC, alpha: 0.20), lineWidth: 1.5))
        .offset(x: 495, y: 120)
    }

    private var footer: some View {
        Text("OK : basculer · maintenir OK : options · ◀ ▶ LIVE / VOD / SÉRIE · Échap : retour")
            .font(.system(size: 21, weight: .semibold))
            .foregroundColor(Color(hex: 0xC9D2DF))
            .offset(x: 225, y: 1080 - 90)
    }

    private func move(_ dir: MoveCommandDirection) {
        switch dir {
        case .up:
            let pas = accelerateur.pas(dir)
            sel = max(0, sel - pas)
        case .down:
            let pas = accelerateur.pas(dir)
            sel = min(max(0, genres.count - 1), sel + pas)
        case .left, .right:
            accelerateur.reset()
            let ordre = ["live", "vod", "series"]
            let i = ordre.firstIndex(of: section) ?? 0
            let n = (i + (dir == .right ? 1 : -1) + ordre.count) % ordre.count
            section = ordre[n]
        default:
            break
        }
    }

    private func activerSelection() {
        accelerateur.reset()
        let list = genres
        guard sel >= 0, sel < list.count else { return }
        let g = list[sel]
        if mode == "fav" {
            app.toggleFavCat(section, g.id)
        } else {
            app.toggleHiddenCategory(section, g.id)
        }
    }
}
