import SwiftUI

struct GridView: View {
    @EnvironmentObject var app: AppModel
    let section: String
    let catId: String
    let title: String

    @State private var viewMode: ViewMode = .grid
    @State private var sel: Int = 0
    @State private var toolIdx: Int = 0
    @State private var favOnly: Bool = false
    @State private var sortMode: Int = 0
    @State private var showSearch = false
    @FocusState private var focus: GridFocus?

    enum ViewMode { case grid, list }
    enum GridFocus: Hashable {
        case tool(Int)
        case poster(Int)
    }

    private var items: [CatalogItem] { app.gridItems }

    var body: some View {
        ZStack(alignment: .topLeading) {
            detailBackground
            HeaderView(section: section == "vod" ? "VOD" : "SERIES", title: headerTitle)
            toolbar
            content
            counter
            detailPanel
        }
        .onExitCommand { app.back() }
        .sheet(isPresented: $showSearch) {
            SearchSheet(section: section) { item in
                showSearch = false
                if let i = items.firstIndex(where: { $0.id == item.id }) {
                    sel = i
                    app.selectItem(item)
                }
            }
        }
        .onChange(of: focus) { f in
            if case .poster(let i) = f {
                sel = i
                if i >= 0 && i < items.count { app.selectItem(items[i]) }
            } else if case .tool(let t) = f {
                toolIdx = t
            }
        }
    }

    private var headerTitle: String {
        var t = title
        if favOnly { t = "FAVORITE" }
        if sortMode == 1 { t += " · A→Z" }
        if sortMode == 2 { t += " · Z→A" }
        return t
    }

    private var detailBackground: some View {
        let d = app.detail ?? items.first
        let c = paletteColors(d?.name ?? "StbEmuTV")
        return LinearGradient(colors: [c[0].opacity(0.0), c[1].opacity(0.82), c[2].opacity(0.9)],
                              startPoint: .leading, endPoint: .trailing)
            .frame(width: 800, height: 720)
            .offset(x: 480, y: 0)
    }

    private var toolbar: some View {
        let itemsDef: [(String, String, String)] = [
            ("arrow.left", "Back", "back"),
            ("magnifyingglass", "Search", "search"),
            ("star", "Favorite", "fav"),
            ("arrow.up.arrow.down", "Sorting", "sort"),
            ("list.bullet", viewMode == .grid ? "LIST" : "GRID", "view"),
        ]
        return VStack(spacing: 26) {
            ForEach(Array(itemsDef.enumerated()), id: \.offset) { idx, it in
                ToolButton(symbol: it.0, label: it.1, focused: focus == .tool(idx)) {
                    toolAction(it.2)
                }
                .focused($focus, equals: .tool(idx))
            }
        }
        .offset(x: 38, y: 92)
    }

    private var counter: some View {
        Text("\(items.isEmpty ? 0 : sel + 1) / \(app.gridTotal > 0 ? app.gridTotal : items.count)")
            .font(.system(size: 15, weight: .semibold))
            .foregroundColor(Color(hex: 0xDBE8FF))
            .offset(x: 150, y: 720 - 50)
    }

    @ViewBuilder private var content: some View {
        if viewMode == .grid {
            gridContent
        } else {
            listContent
        }
    }

    private var gridContent: some View {
        let cols = Array(repeating: GridItem(.fixed(132), spacing: 15, alignment: .top), count: 4)
        return ScrollViewReader { proxy in
            ScrollView(.vertical, showsIndicators: false) {
                LazyVGrid(columns: cols, spacing: 18) {
                    ForEach(Array(items.enumerated()), id: \.element.id) { i, it in
                        Button {
                            sel = i
                            openItem(it)
                        } label: {
                            PosterView(item: it,
                                       selected: focus == .poster(i),
                                       favorite: app.isFav(section, it.id))
                        }
                        .buttonStyle(PlainButtonStyle())
                        .focused($focus, equals: .poster(i))
                        .id(i)
                    }
                }
                .padding(.vertical, 4)
            }
            .frame(width: 574, height: 570, alignment: .topLeading)
            .offset(x: 150, y: 100)
            .onChange(of: focus) { f in
                if case .poster(let i) = f {
                    withAnimation(.easeOut(duration: 0.12)) { proxy.scrollTo(i, anchor: .center) }
                }
            }
        }
    }

    private var listContent: some View {
        ScrollViewReader { proxy in
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 10) {
                    ForEach(Array(items.enumerated()), id: \.element.id) { i, it in
                        Button {
                            sel = i
                            openItem(it)
                        } label: {
                            listRow(i, it)
                        }
                        .buttonStyle(PlainButtonStyle())
                        .focused($focus, equals: .poster(i))
                        .id(i)
                    }
                }
                .padding(.vertical, 4)
            }
            .frame(width: 574, height: 570, alignment: .topLeading)
            .offset(x: 150, y: 100)
            .onChange(of: focus) { f in
                if case .poster(let i) = f {
                    withAnimation(.easeOut(duration: 0.12)) { proxy.scrollTo(i, anchor: .center) }
                }
            }
        }
    }

    private func listRow(_ i: Int, _ it: CatalogItem) -> some View {
        let isSel = focus == .poster(i)
        let fav = app.isFav(section, it.id)
        return HStack(spacing: 14) {
            PosterView(item: it, selected: false, favorite: false, showBadge: false, width: 36, height: 52, corner: 3)
            Text(it.name)
                .font(.system(size: 17, weight: .semibold))
                .foregroundColor(isSel ? Theme.selText : .white)
                .lineLimit(1)
            Spacer(minLength: 0)
            Text(subtitle(it))
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(isSel ? Theme.selText.opacity(0.75) : Color.white.opacity(0.75))
                .lineLimit(1)
            Image(systemName: fav ? "star.fill" : "star")
                .font(.system(size: 16, weight: .medium))
                .foregroundColor(fav ? Theme.gold : (isSel ? Theme.selText : .white))
        }
        .padding(.horizontal, 12)
        .frame(width: 574, height: 70)
        .background(
            RoundedRectangle(cornerRadius: 6).fill(
                LinearGradient(colors: isSel ? [Color.white, Color(hex: 0xEEF4FF)] : [Color(hex: 0x236EF0, alpha: 0.78), Color(hex: 0x1036A0, alpha: 0.78)],
                               startPoint: .leading, endPoint: .trailing))
        )
    }

    private func subtitle(_ it: CatalogItem) -> String {
        var parts: [String] = []
        if let y = it.year { parts.append(String(y)) }
        if !it.genres.isEmpty { parts.append(it.genres.joined(separator: ", ")) }
        return parts.joined(separator: " · ")
    }

    private var detailPanel: some View {
        let d = app.detail ?? items.first
        return VStack(alignment: .leading, spacing: 10) {
            if let d = d {
                Text(d.name + (d.year != nil ? " (\(String(d.year ?? 0)))" : ""))
                    .font(.system(size: 40, weight: .semibold))
                    .foregroundColor(.white)
                    .lineLimit(2)
                    .padding(.bottom, 6)
                let metaParts = [d.age, d.genres.prefix(3).joined(separator: ", ")].filter { !$0.isEmpty }
                if !metaParts.isEmpty {
                    Text(metaParts.joined(separator: " · "))
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(Color(hex: 0xE6EEFF))
                        .padding(.bottom, 4)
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
                if let r = d.rating, !r.isEmpty {
                    Text("★ " + r)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(RoundedRectangle(cornerRadius: 3).fill(Color.white.opacity(0.14)))
                        .padding(.top, 6)
                }
            }
            Spacer(minLength: 0)
        }
        .frame(width: 505, alignment: .leading)
        .offset(x: 735, y: 66)
    }

    private func line(_ key: String, _ value: String) -> some View {
        (Text(key).foregroundColor(Color(hex: 0xB9CDF5)) + Text(value).foregroundColor(.white))
            .font(.system(size: 16, weight: .semibold))
            .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: actions

    private func openItem(_ it: CatalogItem) {
        if section == "series" {
            app.openEpisodes(it)
        } else {
            app.playVod(it)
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
        case "sort":
            sortMode = (sortMode + 1) % 3
            if sortMode == 1 {
                app.gridItems = items.sorted { $0.name < $1.name }
            } else if sortMode == 2 {
                app.gridItems = items.sorted { $0.name > $1.name }
            } else {
                app.loadGrid(section: section, catId: favOnly ? "fav" : catId)
            }
            sel = 0
        case "view":
            viewMode = viewMode == .grid ? .list : .grid
        default:
            break
        }
    }
}
