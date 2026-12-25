import SwiftUI
import UIKit

struct HomeView: View {
    @EnvironmentObject var app: AppModel
    @State private var son: Bool = false
    @State private var selRow: Int = 0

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
                    .foregroundColor(Color(hex: 0xCFE2FF))
                    .offset(x: 615, y: 1080 - 110)
            }
            tabBar
        }
        .frame(width: 1920, height: 1080, alignment: .topLeading)
        .navigationSonore(alternance: son, menu: menuActions, onSelect: activateSelected,
                          onMove: { dir in move(dir) })
        .onExitCommand { app.back() }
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
            RoundedRectangle(cornerRadius: 15).fill(Color(hex: 0x08206E, alpha: 0.40))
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
        .overlay(RoundedRectangle(cornerRadius: 15).stroke(Color(hex: 0x5A96FF, alpha: 0.20), lineWidth: 1.5))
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
                Color(hex: 0x1B5FE3)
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
                .stroke(active ? Color.white : Color(hex: 0x3C82FF, alpha: 0.35),
                        lineWidth: active ? 3.5 : 1.5)
        )
    }

    // MARK: navigation télécommande

    private func move(_ dir: MoveCommandDirection) {
        let count = rows.count
        switch dir {
        case .left:
            switchSection(-1)
        case .right:
            switchSection(1)
        case .up:
            selRow = max(0, selRow - 1)
        case .down:
            selRow = min(max(0, count - 1), selRow + 1)
        default:
            break
        }
    }

    private func switchSection(_ dir: Int) {
        let list = AppModel.sections
        guard let i = list.firstIndex(of: app.section) else { return }
        let n = (i + dir + list.count) % list.count
        app.section = list[n]
        selRow = 0
        clampSel()
    }

    private func activateSelected() {
        let all = rows
        guard selRow >= 0, selRow < all.count else { return }
        let r = all[selRow]
        let sec = app.section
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
