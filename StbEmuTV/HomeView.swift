import SwiftUI
import UIKit

struct HomeView: View {
    @EnvironmentObject var app: AppModel
    @State private var son: Bool = false
    @State private var selRow: Int = 0
    @State private var sidebar: Bool = false
    @State private var sideIdx: Int = 0
    @State private var accelerateur = Accelerateur()
    /// Anti-rebond des changements d'onglet : un balayage du trackpad peut
    /// produire deux mouvements d'affilée, ce qui sautait un onglet.
    @State private var dernierChangementOnglet = Date.distantPast

    private var rows: [HomeRow] { app.homeRows() }

    private var showStars: Bool {
        app.section == "live" || app.section == "vod" || app.section == "series" || app.section == "sources"
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear
                .frame(width: 1920, height: 1080)
                .contentShape(Rectangle())
            listPanel
            if app.section == "reglages" {
                Text("OK : changer la valeur")
                    .font(.system(size: 21, weight: .semibold))
                    .foregroundColor(Color(hex: 0xC9D2DF))
                    .offset(x: 615, y: 1080 - 110)
            }
            if app.favFilterActive {
                Text("FAVORITE : FILTRE ACTIF — Rouvrir le menu (Retour) puis OK sur FAVORITE pour l'enlever")
                    .font(.system(size: 21, weight: .bold))
                    .foregroundColor(Color(hex: 0xE3B45C))
                    .offset(x: 615, y: 1080 - 110)
            }
            tabBar
            if sidebar { sidebarPanel }
        }
        .frame(width: 1920, height: 1080, alignment: .topLeading)
        .navigationSonore(alternance: son, menu: menuActions, onSelect: activateSelected,
                          onMove: { dir in move(dir) })
        .onExitCommand {
            if sidebar { sidebar = false } else { sidebar = true; sideIdx = 0 }
        }
        .onAppear {
            clampSel()
        }
        .onChange(of: app.section) { _ in
            selRow = 0
            clampSel()
        }
        .onChange(of: rows.count) { _ in
            clampSel()
        }
    }

    private func clampSel() {
        let count = rows.count
        if count == 0 { selRow = 0 } else { selRow = min(max(0, selRow), count - 1) }
    }

    /// Menu d'appui long sur une catégorie : déplacer ou supprimer.
    private var menuActions: [TVMenuAction] {
        let all = rows
        guard selRow >= 0, selRow < all.count else { return [] }
        let r = all[selRow]
        let sec = app.section
        if r.id.hasPrefix("reprise:") {
            let key = String(r.id.dropFirst("reprise:".count))
            return [
                TVMenuAction(title: "Reprendre", symbol: "play.fill") {
                    app.reprendre(key)
                },
                TVMenuAction(title: "Retirer de la liste", symbol: "xmark", destructive: true) {
                    app.oublierReprise(key)
                }
            ]
        }
        guard r.isCat, sec == "live" || sec == "vod" || sec == "series" else { return [] }
        return [
            TVMenuAction(title: "Déplacer en haut", symbol: "arrow.up.to.line") {
                app.moveCategory(section: sec, id: r.id, toTop: true)
            },
            TVMenuAction(title: "Déplacer en bas", symbol: "arrow.down.to.line") {
                app.moveCategory(section: sec, id: r.id, toTop: false)
            },
            TVMenuAction(title: "Supprimer la catégorie", symbol: "trash", destructive: true) {
                app.hideCategory(section: sec, id: r.id)
            }
        ]
    }

    // MARK: liste (fenêtre glissante : fluide même avec des milliers de lignes)

    private var listPanel: some View {
        let all = rows
        let total = all.count
        let visibleCount = 7
        let start = total <= visibleCount ? 0 : min(max(0, selRow - 3), total - visibleCount)
        let end = min(total, start + visibleCount)
        let slice: [HomeRow] = start < end ? Array(all[start..<end]) : []
        return ZStack(alignment: .top) {
            RoundedRectangle(cornerRadius: 15).fill(Color(hex: 0x12151A, alpha: 0.40))
            VStack(spacing: 15) {
                ForEach(Array(slice.enumerated()), id: \.element.id) { off, r in
                    let idx = start + off
                    RowView(title: r.title,
                            showCat: r.isCat,
                            showStar: showStars,
                            isFav: rowIsFav(r),
                            selected: idx == selRow,
                            value: r.value)
                }
                Spacer(minLength: 0)
            }
            .padding(15)
        }
        .frame(width: 690, height: 696, alignment: .top)
        .overlay(RoundedRectangle(cornerRadius: 15).stroke(Color(hex: 0x6F93BC, alpha: 0.14), lineWidth: 1.5))
        .offset(x: 615, y: 66)
    }

    private func rowIsFav(_ r: HomeRow) -> Bool {
        if app.section == "sources" {
            return r.id == "src:" + app.activeSourceId
        }
        if app.section == "reglages" { return false }
        return app.isFavCat(app.section, r.id)
    }

    // MARK: carrousel d'onglets (l'onglet actif vient au centre, rotation 360°)

    private var tabBar: some View {
        let list = AppModel.sections
        let n = list.count
        let idx = list.firstIndex(of: app.section) ?? 0
        let prev = list[(idx - 1 + n) % n]
        let next = list[(idx + 1) % n]
        let tileW: CGFloat = 450
        let tileH: CGFloat = 177
        let gap: CGFloat = 39
        return ZStack {
            tabTile(prev, active: false)
                .scaleEffect(0.88)
                .opacity(0.55)
                .offset(x: -(tileW + gap))
            tabTile(list[idx], active: true)
                .offset(x: 0)
            tabTile(next, active: false)
                .scaleEffect(0.88)
                .opacity(0.55)
                .offset(x: tileW + gap)
        }
        .frame(width: 1920, height: tileH)
        .offset(y: 1080 - 45 - tileH)
        .animation(.easeOut(duration: 0.12), value: app.section)
    }

    private func tabTile(_ id: String, active: Bool) -> some View {
        let label = AppModel.tileLabel(id)
        let imgName = AppModel.tileImage(id)
        let fontSize: CGFloat = label.count > 6 ? 33 : (label.count > 4 ? 40.5 : 48)
        return ZStack {
            if let ui = UIImage(named: imgName) ?? loadBundleImage(imgName, ext: "png") {
                Image(uiImage: ui).resizable().scaledToFill().frame(width: 450, height: 177).clipped()
            } else {
                Color(hex: 0x1D222A)
            }
            Color.black.opacity(active ? 0.10 : 0.40)
            Text(label)
                .font(.system(size: fontSize, weight: .bold))
                .kerning(1)
                .foregroundColor(.white)
                .shadow(color: .black.opacity(0.7), radius: 5, x: 0, y: 2)
        }
        .frame(width: 450, height: 177)
        .clipShape(RoundedRectangle(cornerRadius: 15))
        .overlay(
            RoundedRectangle(cornerRadius: 15)
                .stroke(active ? Color.white : Color(hex: 0x4C86BE, alpha: 0.35),
                        lineWidth: active ? 3.5 : 1.5)
        )
    }

    // MARK: navigation télécommande

    private func move(_ dir: MoveCommandDirection) {
        if sidebar {
            switch dir {
            case .up: sideIdx = max(0, sideIdx - 1)
            case .down: sideIdx = min(sideItems.count - 1, sideIdx + 1)
            case .left, .right: sidebar = false
            default: break
            }
            return
        }
        let count = rows.count
        switch dir {
        case .left:
            accelerateur.reset()
            switchSection(-1)
        case .right:
            accelerateur.reset()
            switchSection(1)
        case .up:
            let pas = accelerateur.pas(dir)
            selRow = max(0, selRow - pas)
        case .down:
            let pas = accelerateur.pas(dir)
            selRow = min(max(0, count - 1), selRow + pas)
        default:
            break
        }
    }

    private func switchSection(_ dir: Int) {
        let maintenant = Date()
        guard maintenant.timeIntervalSince(dernierChangementOnglet) > 0.35 else { return }
        dernierChangementOnglet = maintenant
        let list = AppModel.sections
        guard let i = list.firstIndex(of: app.section) else { return }
        let n = (i + dir + list.count) % list.count
        app.section = list[n]
        selRow = 0
        clampSel()
    }

    // MARK: menu de gauche (touche Retour depuis le menu principal)

    private struct SideItem {
        let id: String
        let title: String
        let sub: String
        let symbol: String
    }

    private var sideItems: [SideItem] {
        [
            SideItem(id: "recherche", title: "RECHERCHE GLOBALE", sub: "FILMS · SÉRIES · CHAÎNES", symbol: "magnifyingglass"),
            SideItem(id: "portals", title: "PORTAILS", sub: "GÉRER VOS PROFILS", symbol: "rectangle.stack.fill"),
            SideItem(id: "favfilter", title: "FAVORITE",
                     sub: app.favFilterActive ? "FILTRE ACTIF — OK POUR LE COUPER" : "FILTRER LES CATÉGORIES FAVORITES",
                     symbol: "star.fill"),
            SideItem(id: "favgenres", title: "FAVORITE GENRES", sub: "MARQUER VOS CATÉGORIES FAVORITES", symbol: "star.square.fill"),
            SideItem(id: "delgenres", title: "DELETE GENRES", sub: "SUPPRIMER LES CATÉGORIES INUTILES", symbol: "trash.fill"),
            SideItem(id: "settings", title: "RÉGLAGES", sub: "PRÉFÉRENCES DE L'APPLICATION", symbol: "gearshape.fill"),
            SideItem(id: "backup", title: "BACKUP", sub: "SAUVEGARDER / RESTAURER LES PROFILS", symbol: "arrow.up.arrow.down.circle.fill"),
            SideItem(id: "exit", title: "EXIT", sub: "FERMER L'APPLICATION", symbol: "xmark.circle.fill")
        ]
    }

    private var sidebarPanel: some View {
        let all = sideItems
        return VStack(alignment: .leading, spacing: 12) {
            ForEach(Array(all.enumerated()), id: \.offset) { idx, it in
                sideRow(it, selected: idx == sideIdx)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .frame(width: 480, height: 760, alignment: .top)
        .background(RoundedRectangle(cornerRadius: 15).fill(Color(hex: 0x12151A, alpha: 0.86)))
        .overlay(RoundedRectangle(cornerRadius: 15).stroke(Color(hex: 0x6F93BC, alpha: 0.18), lineWidth: 1.5))
        .offset(x: 120, y: 96)
    }

    private func sideRow(_ it: SideItem, selected: Bool) -> some View {
        HStack(spacing: 15) {
            Image(systemName: it.symbol)
                .font(.system(size: 24, weight: .semibold))
                .frame(width: 34)
            VStack(alignment: .leading, spacing: 2) {
                Text(it.title)
                    .font(.system(size: 24, weight: .bold))
                    .lineLimit(1)
                Text(it.sub)
                    .font(.system(size: 12.5, weight: .semibold))
                    .lineLimit(1)
                    .opacity(0.85)
            }
            Spacer(minLength: 0)
        }
        .foregroundColor(selected ? Color(hex: 0x14171C) : .white)
        .padding(.horizontal, 16)
        .frame(width: 452, height: 82)
        .background(RoundedRectangle(cornerRadius: 10).fill(selected ? Color.white : Color(hex: 0x1F242D, alpha: 0.55)))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color(hex: 0x86A2C6, alpha: selected ? 0 : 0.18), lineWidth: 1))
    }

    private func runSideItem() {
        guard sideIdx >= 0, sideIdx < sideItems.count else { return }
        switch sideItems[sideIdx].id {
        case "recherche": app.go(.recherche)
        case "portals": app.go(.portals)
        case "favfilter": app.toggleFavFilter()
        case "favgenres": app.go(.favGenres)
        case "delgenres": app.go(.deleteGenres)
        case "settings": app.go(.settings)
        case "backup": app.go(.backup)
        case "exit": exit(0)
        default: break
        }
    }

    private func activateSelected() {
        if sidebar { runSideItem(); return }
        accelerateur.reset()
        let all = rows
        guard selRow >= 0, selRow < all.count else { return }
        let r = all[selRow]
        let sec = app.section
        if r.id.hasPrefix("reprise:") {
            app.reprendre(String(r.id.dropFirst("reprise:".count)))
            return
        }
        if r.id == "recherche" {
            app.go(.recherche)
            return
        }
        switch sec {
        case "sources":
            if r.id == "add" {
                app.go(.sourceForm(id: ""))
            } else if r.id == "options" {
                app.go(.sourcesOptions)
            } else if r.id.hasPrefix("src:") {
                let id = String(r.id.dropFirst(4))
                if let s = app.sources.first(where: { $0.id == id }) {
                    app.activateSource(s)
                }
            }
        case "reglages":
            switch r.id {
            case "apropos":
                app.go(.info(view: "apropos"))
            case "support":
                app.go(.info(view: "support"))
            case "clear":
                app.clearFavorites()
            case "uncat":
                app.unhideAllCategories()
            default:
                if r.id.hasPrefix("reg_") { app.cycleSetting(r.id) }
            }
        case "live":
            app.go(.tv(catId: r.id, title: r.title))
        default:
            app.openGrid(section: sec, catId: r.id, title: r.title)
        }
    }
}
