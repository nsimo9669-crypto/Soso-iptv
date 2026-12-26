import SwiftUI

struct GridView: View {
    @EnvironmentObject var app: AppModel
    let section: String
    let catId: String
    let title: String

    @State private var viewMode: ViewMode = .grid
    @State private var sel: Int = 0
    @State private var area: Area = .list
    @State private var toolIdx: Int = 0
    @State private var favOnly: Bool = false
    @State private var sortMode: Int = 0
    @State private var showSearch = false
    @State private var detailItem: CatalogItem? = nil
    @State private var son: Bool = false
    @State private var accelerateur = Accelerateur()

    enum ViewMode { case grid, list }
    enum Area { case list, tools }

    private let cols = 4

    private var items: [CatalogItem] { app.gridItems }

    private var tools: [(String, String, String)] {
        [
            ("arrow.left", "Back", "back"),
            ("magnifyingglass", "Search", "search"),
            ("star", "Favorite", "fav"),
            ("arrow.up.arrow.down", "Sorting", "sort"),
            ("list.bullet", viewMode == .grid ? "LIST" : "GRID", "view"),
        ]
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear
                .frame(width: 1920, height: 1080)
                .contentShape(Rectangle())
            detailBackground
            HeaderView(section: section == "vod" ? "VOD" : "SERIES", title: headerTitle)
            toolbar
            content
            counter
            detailPanel
        }
        .frame(width: 1920, height: 1080, alignment: .topLeading)
        .navigationSonore(alternance: son, menu: menuActions, onSelect: activateSelected,
                          onMove: { dir in move(dir) })
        .onExitCommand { app.back() }
        .sheet(isPresented: $showSearch, onDismiss: { refocus() }) {
            SearchSheet(section: section) { item in
                showSearch = false
                if let i = items.firstIndex(where: { $0.id == item.id }) {
                    sel = i
                    detailItem = item
                    app.ensureGrid(sel)
                } else {
                    // Grille paginée : le titre trouvé côté portail n'est pas
                    // encore dans les pages chargées — on l'ouvre directement.
                    detailItem = item
                    openItem(item)
                }
            }
        }
        .onAppear {
            clampSelection()
            app.ensureGrid(sel)
        }
        .onChange(of: app.player?.id) { nouveau in
            if nouveau == nil { son.toggle() }
        }
        .onChange(of: app.gridItems.count) { _ in
            // Les pages suivantes arrivent : on ne déplace pas le curseur, on
            // prévient seulement le pagineur de ce qui est regardé.
            app.ensureGrid(sel)
            if sel >= app.gridItems.count { clampSelection() }
            detailItem = app.gridItems.indices.contains(sel) ? app.gridItems[sel] : detailItem
        }
    }

    private func refocus() {
        son.toggle()
    }

    private func clampSelection() {
        let count = items.count
        if count == 0 { sel = 0; detailItem = nil } else { sel = min(max(0, sel), count - 1); detailItem = items[sel] }
        app.ensureGrid(sel)
    }

    private func selectIndex(_ newIndex: Int) {
        let count = items.count
        guard count > 0 else { sel = 0; detailItem = nil; return }
        sel = min(max(0, newIndex), count - 1)
        detailItem = items[sel]
        app.ensureGrid(sel)
    }

    private var headerTitle: String {
        var t = title
        if favOnly { t = "FAVORITE" }
        if sortMode == 1 { t += " · A→Z" }
        if sortMode == 2 { t += " · Z→A" }
        return t
    }

    private var detailBackground: some View {
        let d = (items.indices.contains(sel) ? items[sel] : nil) ?? detailItem ?? items.first
        let c = paletteColors(d?.name ?? "StbEmuTV")
        return LinearGradient(colors: [c[0].opacity(0.0), c[1].opacity(0.82), c[2].opacity(0.9)],
                              startPoint: .leading, endPoint: .trailing)
            .frame(width: 1200, height: 1080)
            .offset(x: 720, y: 0)
    }

    private var toolbar: some View {
        VStack(spacing: 39) {
            ForEach(Array(tools.enumerated()), id: \.offset) { idx, it in
                ToolTile(symbol: it.0, label: it.1, focused: area == .tools && toolIdx == idx)
            }
        }
        .offset(x: 57, y: 138)
    }

    private var counter: some View {
        let total = app.gridTotal > 0 ? app.gridTotal : items.count
        return Text("\(items.isEmpty ? 0 : sel + 1) / \(total)")
            .font(.system(size: 22.5, weight: .semibold))
            .foregroundColor(Color(hex: 0xD8DFE9))
            .offset(x: 225, y: 1080 - 75)
    }

    @ViewBuilder private var content: some View {
        if viewMode == .grid {
            gridContent
        } else {
            listContent
        }
    }

    private var gridContent: some View {
        let all = items
        let total = all.count
        let totalRows = total == 0 ? 0 : Int(ceil(Double(total) / Double(cols)))
        let currentRow = sel / max(1, cols)
        let startRow = totalRows <= 3 ? 0 : min(max(0, currentRow - 1), totalRows - 3)
        let endRow = min(totalRows, startRow + 3)
        let startIdx = startRow * cols
        let endIdx = min(total, endRow * cols)
        let slice: [CatalogItem] = startIdx < endIdx ? Array(all[startIdx..<endIdx]) : []
        let gridCols = Array(repeating: GridItem(.fixed(198), spacing: 22.5, alignment: .top), count: cols)
        return ZStack(alignment: .topLeading) {
            if total > 0 {
                LazyVGrid(columns: gridCols, spacing: 27) {
                    ForEach(Array(slice.enumerated()), id: \.element.id) { off, it in
                        let idx = startIdx + off
                        PosterView(item: it,
                                   selected: idx == sel,
                                   favorite: app.isFav(section, it.id),
                                   progress: progression(it))
                    }
                }
            } else {
                Text("Aucun élément")
                    .font(.system(size: 25.5, weight: .semibold))
                    .foregroundColor(.white)
                    .frame(width: 861, height: 120, alignment: .leading)
            }
        }
        .frame(width: 861, height: 855, alignment: .topLeading)
        .offset(x: 225, y: 150)
    }

    private var listContent: some View {
        let all = items
        let total = all.count
        let visibleCount = 7
        let start = total <= visibleCount ? 0 : min(max(0, sel - 3), total - visibleCount)
        let end = min(total, start + visibleCount)
        let slice: [CatalogItem] = start < end ? Array(all[start..<end]) : []
        return ZStack(alignment: .topLeading) {
            VStack(spacing: 15) {
                ForEach(Array(slice.enumerated()), id: \.element.id) { off, it in
                    let idx = start + off
                    listRow(it, selected: idx == sel)
                }
                if total == 0 {
                    Text("Aucun élément")
                        .font(.system(size: 25.5, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(width: 861, height: 120, alignment: .leading)
                }
            }
        }
        .frame(width: 861, height: 855, alignment: .topLeading)
        .offset(x: 225, y: 150)
    }

    private func listRow(_ it: CatalogItem, selected isSel: Bool) -> some View {
        let fav = app.isFav(section, it.id)
        return HStack(spacing: 21) {
            PosterView(item: it, selected: false, favorite: false, showBadge: false, width: 54, height: 78, corner: 4.5)
            Text(it.name)
                .font(.system(size: 25.5, weight: .semibold))
                .foregroundColor(isSel ? Theme.selText : .white)
                .lineLimit(1)
            Spacer(minLength: 0)
            Text(subtitle(it))
                .font(.system(size: 21, weight: .semibold))
                .foregroundColor(isSel ? Theme.selText.opacity(0.75) : Color.white.opacity(0.75))
                .lineLimit(1)
            Image(systemName: fav ? "star.fill" : "star")
                .font(.system(size: 24, weight: .medium))
                .foregroundColor(fav ? Theme.gold : (isSel ? Theme.selText : .white))
        }
        .padding(.horizontal, 18)
        .frame(width: 861, height: 105)
        .background(
            RoundedRectangle(cornerRadius: 9).fill(
                LinearGradient(colors: isSel ? [Color.white, Color(hex: 0xE4E8EE)] : [Color(hex: 0x4078B4, alpha: 0.78), Color(hex: 0x20252E, alpha: 0.78)],
                               startPoint: .leading, endPoint: .trailing))
        )
    }

    /// Avancement de lecture d'un film (0 à 1) quand sa durée est connue.
    private func progression(_ it: CatalogItem) -> Double? {
        let r = app.resumePosition(for: it.id)
        guard r > 10 else { return nil }
        guard let minutes = it.duration, minutes > 0 else { return nil }
        return min(1, r / (Double(minutes) * 60))
    }

    private func timeString(_ s: Double) -> String {
        let total = max(0, Int(s))
        let h = total / 3600
        let m = (total % 3600) / 60
        let sec = total % 60
        if h > 0 { return String(format: "%d:%02d:%02d", h, m, sec) }
        return String(format: "%02d:%02d", m, sec)
    }

    private func subtitle(_ it: CatalogItem) -> String {
        var parts: [String] = []
        if let y = it.year { parts.append(String(y)) }
        if !it.genres.isEmpty { parts.append(it.genres.joined(separator: ", ")) }
        return parts.joined(separator: " · ")
    }

    private var detailPanel: some View {
        let d = (items.indices.contains(sel) ? items[sel] : nil) ?? detailItem ?? items.first
        return VStack(alignment: .leading, spacing: 15) {
            if let d = d {
                Text(d.name + (d.year != nil ? " (\(String(d.year ?? 0)))" : ""))
                    .font(.system(size: 51, weight: .semibold))
                    .foregroundColor(.white)
                    .lineLimit(2)
                    .padding(.bottom, 6)
                HStack(alignment: .top, spacing: 21) {
                    // La jaquette complète du film, à côté de la fiche.
                    PosterView(item: d, selected: false, favorite: false, showBadge: false,
                               width: 240, height: 360, corner: 12)
                    VStack(alignment: .leading, spacing: 12) {
                        let metaParts = [d.age, d.genres.prefix(3).joined(separator: ", ")].filter { !$0.isEmpty }
                        if !metaParts.isEmpty {
                            Text(metaParts.joined(separator: " · "))
                                .font(.system(size: 22, weight: .semibold))
                                .foregroundColor(Color(hex: 0xE0E5EC))
                        }
                        if let r = d.rating, !r.isEmpty {
                            Text("★ " + r)
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundColor(.white)
                                .padding(.horizontal, 13.5)
                                .padding(.vertical, 6)
                                .background(RoundedRectangle(cornerRadius: 4.5).fill(Color.white.opacity(0.14)))
                        }
                        if !d.director.isEmpty {
                            line("Director: ", d.director)
                        }
                        if !d.cast.isEmpty {
                            line("Cast: ", d.cast)
                        }
                        if !d.desc.isEmpty {
                            line("Description: ", d.desc)
                        }
                        if app.resumePosition(for: d.id) > 10 {
                            HStack(spacing: 9) {
                                Image(systemName: "play.fill")
                                    .font(.system(size: 18, weight: .bold))
                                Text("Reprendre à " + timeString(app.resumePosition(for: d.id)))
                                    .font(.system(size: 22, weight: .bold))
                            }
                            .foregroundColor(Color(hex: 0xE0A94A))
                        }
                    }
                    .frame(width: 496, alignment: .leading)
                }
            }
            Spacer(minLength: 0)
        }
        .frame(width: 757.5, alignment: .leading)
        .offset(x: 1102.5, y: 99)
    }

    private func line(_ key: String, _ value: String) -> some View {
        (Text(key).foregroundColor(Color(hex: 0xB6C1D2)) + Text(value).foregroundColor(.white))
            .font(.system(size: 21, weight: .semibold))
            .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: actions

    /// Menu d'appui long sur une affiche : favori et lecture.
    private var menuActions: [TVMenuAction] {
        let all = items
        guard sel >= 0, sel < all.count else { return [] }
        let it = all[sel]
        let fav = app.isFav(section, it.id)
        return [
            TVMenuAction(title: fav ? "Retirer des favoris" : "Ajouter aux favoris",
                         symbol: fav ? "star.slash" : "star") {
                app.toggleFavItem(section, it)
            },
            TVMenuAction(title: section == "series" ? "Ouvrir la série" : "Regarder",
                         symbol: "play.rectangle.fill") {
                openItem(it)
            }
        ]
    }

    private func openItem(_ it: CatalogItem) {
        if section == "series" {
            app.openEpisodes(it)
        } else {
            app.playVod(it)
        }
    }

    private func move(_ dir: MoveCommandDirection) {
        let toolCount = tools.count
        let count = items.count
        switch dir {
        case .left:
            accelerateur.reset()
            if area == .tools {
                toolIdx = (toolIdx - 1 + toolCount) % toolCount
            } else if viewMode == .grid && sel % cols != 0 {
                selectIndex(sel - 1)
            } else {
                area = .tools
                toolIdx = 0
            }
        case .right:
            accelerateur.reset()
            if area == .tools {
                area = .list
            } else if viewMode == .grid && sel % cols != cols - 1 && sel + 1 < count {
                selectIndex(sel + 1)
            } else if viewMode == .list && sel + 1 < count {
                selectIndex(sel + 1)
            }
        case .up:
            if area == .tools {
                toolIdx = (toolIdx - 1 + toolCount) % toolCount
            } else if viewMode == .grid {
                let pas = accelerateur.pas(dir)
                if sel - cols * pas >= 0 { selectIndex(sel - cols * pas) }
            } else {
                let pas = accelerateur.pas(dir)
                selectIndex(sel - pas)
            }
        case .down:
            if area == .tools {
                toolIdx = (toolIdx + 1) % toolCount
            } else if viewMode == .grid {
                let pas = accelerateur.pas(dir)
                if sel + cols * pas < count { selectIndex(sel + cols * pas) }
            } else {
                let pas = accelerateur.pas(dir)
                selectIndex(sel + pas)
            }
        default:
            break
        }
    }

    private func activateSelected() {
        if area == .tools {
            let t = tools[toolIdx]
            area = .list
            toolAction(t.2)
            return
        }
        let all = items
        if sel >= 0, sel < all.count {
            openItem(all[sel])
        }
    }

    private func toolAction(_ id: String) {
        switch id {
        case "back":
            app.back()
        case "search":
            showSearch = true
        case "fav":
            favOnly.toggle()
            app.loadGrid(section: section, catId: favOnly ? "fav" : catId)
            sel = 0
            clampSelection()
        case "sort":
            sortMode = (sortMode + 1) % 3
            if app.gridPaged {
                app.sortPagedGrid(sortMode)
            } else {
                let base = app.gridItems
                if sortMode == 1 {
                    app.gridItems = base.sorted { $0.name < $1.name }
                } else if sortMode == 2 {
                    app.gridItems = base.sorted { $0.name > $1.name }
                } else {
                    app.loadGrid(section: section, catId: favOnly ? "fav" : catId)
                }
            }
            sel = 0
            clampSelection()
        case "view":
            viewMode = viewMode == .grid ? .list : .grid
            clampSelection()
        default:
            break
        }
    }
}
