import SwiftUI

struct TvView: View {
    @EnvironmentObject var app: AppModel
    @StateObject private var previewEngine = VLCEngine()

    @State private var mode: Mode = .channels
    @State private var catId: String
    @State private var catTitle: String
    @State private var sel: Int = 0
    @State private var area: Area = .list
    @State private var toolIdx: Int = 0
    @State private var sortMode: Int = 0
    @State private var showSearch = false
    @State private var showCatchup = false
    @State private var previewKey: String = ""

    @FocusState private var focused: Bool

    enum Mode { case cats, channels }
    enum Area { case list, tools }

    let tools: [(String, String, String)] = [
        ("arrow.left", "Back", "back"),
        ("magnifyingglass", "Search", "search"),
        ("star", "Favorite", "fav"),
        ("arrow.up.arrow.down", "Sort", "sort"),
        ("clock.arrow.circlepath", "Catchup", "catchup"),
    ]

    init(catId: String, title: String) {
        _catId = State(initialValue: catId)
        _catTitle = State(initialValue: title)
    }

    private var cats: [HomeRow] { app.tvCatRows() }
    private var channels: [TVChannel] {
        let base = app.channelsFor(catId)
        if sortMode == 1 { return base.sorted { $0.name < $1.name } }
        if sortMode == 2 { return base.sorted { $0.name > $1.name } }
        return base
    }

    private var listCount: Int {
        mode == .channels ? channels.count : cats.count
    }

    private var headerTitle: String {
        if mode == .cats, sel >= 0, sel < cats.count { return cats[sel].title }
        return catTitle
    }

    private var panelChannel: TVChannel? {
        if mode == .channels {
            let list = channels
            if sel >= 0, sel < list.count { return list[sel] }
            return nil
        }
        if sel >= 0, sel < cats.count {
            return app.channelsFor(cats[sel].id).first
        }
        return nil
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Button {
                activateSelected()
            } label: {
                ZStack(alignment: .topLeading) {
                    Color.clear
                        .frame(width: 1280, height: 720)
                        .contentShape(Rectangle())
                    HeaderView(section: "TV", title: headerTitle)
                    toolbar
                    leftColumn
                    rightPanel
                    footer
                }
                .frame(width: 1280, height: 720, alignment: .topLeading)
                .contentShape(Rectangle())
            }
            .buttonStyle(PlainButtonStyle())
            .focused($focused)
            .focusEffectDisabled()
            .onMoveCommand { dir in move(dir) }
        }
        .frame(width: 1280, height: 720, alignment: .topLeading)
        .onExitCommand { goBack() }
        .sheet(isPresented: $showSearch, onDismiss: { refocus() }) {
            SearchSheet(section: "tv") { item in
                showSearch = false
                pickChannel(item)
            }
        }
        .sheet(isPresented: $showCatchup, onDismiss: { refocus() }) {
            CatchupSheet(channel: panelChannel, programs: panelPrograms)
        }
        .onAppear {
            DispatchQueue.main.async { focused = true }
            refreshSelection()
        }
        .onDisappear {
            previewEngine.stop()
            previewKey = ""
        }
        .onChange(of: app.channels.count) { _ in
            if sel >= listCount { sel = max(0, listCount - 1) }
            refreshSelection()
        }
    }

    private func refocus() {
        DispatchQueue.main.async { focused = true }
    }

    // MARK: aperçu vidéo (libVLC dans le petit écran)

    private func preview(_ ch: TVChannel?) {
        let key = ch?.id ?? ""
        if key == previewKey { return }
        previewKey = key
        previewEngine.stop()
        guard let c = ch, app.connected else { return }
        let wanted = key
        let payload = CatalogItem(id: c.id, name: c.name, cmd: c.cmd)
        Task {
            let stream = await app.resolveStream(section: "tv", item: payload)
            DispatchQueue.main.async {
                guard self.previewKey == wanted else { return }
                guard let s = stream else { return }
                self.previewEngine.open(url: s.url, headers: s.headers, live: true)
            }
        }
    }

    private func refreshSelection() {
        preview(panelChannel)
        loadPanelEpg()
    }

    private var toolbar: some View {
        VStack(spacing: 26) {
            ForEach(Array(tools.enumerated()), id: \.offset) { idx, it in
                ToolTile(symbol: it.0, label: it.1, focused: area == .tools && toolIdx == idx)
            }
        }
        .offset(x: 38, y: 92)
    }

    private var leftColumn: some View {
        Group {
            if mode == .cats {
                catsList
            } else {
                channelsList
            }
        }
    }

    private var catsList: some View {
        let all = cats
        let total = all.count
        let visibleCount = 8
        let start = total <= visibleCount ? 0 : min(max(0, sel - 3), total - visibleCount)
        let end = min(total, start + visibleCount)
        let slice: [HomeRow] = start < end ? Array(all[start..<end]) : []
        return ZStack(alignment: .top) {
            VStack(spacing: 8) {
                ForEach(Array(slice.enumerated()), id: \.element.id) { off, c in
                    let idx = start + off
                    RowView(title: c.title, showCat: c.isCat, showStar: true,
                            isFav: app.isFavCat("tv", c.id),
                            selected: idx == sel,
                            width: 332, height: 50, fontSize: 16)
                }
                if total == 0 {
                    Text("Aucune catégorie")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(width: 332, height: 54)
                }
                Spacer(minLength: 0)
            }
            .padding(.vertical, 4)
        }
        .frame(width: 352, height: 520, alignment: .top)
        .offset(x: 150, y: 94)
    }

    private var channelsList: some View {
        let all = channels
        let total = all.count
        let visibleCount = 6
        let start = total <= visibleCount ? 0 : min(max(0, sel - 3), total - visibleCount)
        let end = min(total, start + visibleCount)
        let slice: [TVChannel] = start < end ? Array(all[start..<end]) : []
        return ZStack(alignment: .top) {
            VStack(spacing: 8) {
                if catTitle != "ALL" && catTitle != "FAVORITE" {
                    channelHeaderRow
                }
                ForEach(Array(slice.enumerated()), id: \.element.id) { off, c in
                    let idx = start + off
                    chanRow(c, selected: idx == sel)
                }
                if total == 0 {
                    Text("Aucune chaîne")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(width: 352, height: 54)
                }
                Spacer(minLength: 0)
            }
            .padding(.vertical, 4)
        }
        .frame(width: 352, height: 520, alignment: .top)
        .offset(x: 150, y: 94)
    }

    private var channelHeaderRow: some View {
        HStack(spacing: 8) {
            Text("🇫🇷").font(.system(size: 19))
            Text(catTitle)
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(.white)
                .lineLimit(1)
            Spacer(minLength: 0)
            Circle().fill(Color.white).frame(width: 8, height: 8)
        }
        .padding(.horizontal, 12)
        .frame(width: 352, height: 54)
        .background(RoundedRectangle(cornerRadius: 5).fill(Color(hex: 0x092678, alpha: 0.55)))
        .overlay(RoundedRectangle(cornerRadius: 5).stroke(Color(hex: 0x6EA0FF, alpha: 0.30), lineWidth: 1))
    }

    private func chanRow(_ c: TVChannel, selected isSel: Bool) -> some View {
        HStack(spacing: 10) {
            ZStack {
                Color.white
                Text(c.logoText.isEmpty ? "TV" : c.logoText)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(Color(hex: 0x0A2A6B))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .padding(2)
            }
            .frame(width: 44, height: 44)
            .clipShape(RoundedRectangle(cornerRadius: 4))

            VStack(alignment: .leading, spacing: 2) {
                Text(c.name)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(.white)
                    .lineLimit(1)
                if let now = c.epgNow {
                    HStack(spacing: 5) {
                        Image(systemName: "clock").font(.system(size: 11, weight: .semibold))
                        Text(epgClock(now.start) + " " + now.title)
                            .font(.system(size: 12, weight: .semibold))
                            .lineLimit(1)
                    }
                    .foregroundColor(isSel ? Color(hex: 0xF2F7FF) : Color(hex: 0xD7E5FF))
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .frame(width: 352, height: 64)
        .background(
            RoundedRectangle(cornerRadius: 5).fill(
                LinearGradient(colors: isSel ? [Color(hex: 0x6EA3FF), Color(hex: 0x2A63DC)] : [Color(hex: 0x1E63E8), Color(hex: 0x123EA8)],
                               startPoint: .leading, endPoint: .trailing))
        )
        .overlay(RoundedRectangle(cornerRadius: 5).stroke(isSel ? Color.white : Color(hex: 0x82B9FF, alpha: 0.22), lineWidth: isSel ? 2 : 1))
    }

    private var footer: some View {
        let count = mode == .channels ? channels.count : app.channelsFor(catId).count
        return Text("\(count) RECORDS.")
            .font(.system(size: 15, weight: .semibold))
            .foregroundColor(Color(hex: 0xE2ECFF))
            .offset(x: 150, y: 720 - 76)
    }

    private var panelPrograms: [EPGProgram] {
        guard let ch = panelChannel else { return [] }
        let now = Date().timeIntervalSince1970
        return Array(app.epgFor(ch).filter { $0.stop > now }.prefix(6))
    }

    private var rightPanel: some View {
        let ch = panelChannel
        let programs = panelPrograms
        let now = Date().timeIntervalSince1970
        return VStack(alignment: .leading, spacing: 0) {
            ZStack {
                Color(hex: 0x061A52)
                if !previewKey.isEmpty {
                    VLCSurface(engine: previewEngine)
                    if !previewEngine.started {
                        if let f = previewEngine.failure {
                            Text(f)
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundColor(.white)
                                .padding(12)
                                .background(RoundedRectangle(cornerRadius: 8).fill(Color.black.opacity(0.55)))
                        } else {
                            ProgressView()
                        }
                    }
                } else if let ui = loadBundleImage("banner", ext: "jpg") {
                    Image(uiImage: ui).resizable().scaledToFill()
                }
            }
            .frame(width: 706, height: 398)
            .clipped()
            .clipShape(RoundedRectangle(cornerRadius: 4))

            if let c = ch {
                Text(c.name)
                    .font(.system(size: 30, weight: .semibold))
                    .foregroundColor(.white)
                    .lineLimit(1)
                    .padding(.top, 14)
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(Array(programs.enumerated()), id: \.offset) { _, p in
                        EpgRow(program: p, live: p.start <= now && now < p.stop)
                    }
                    if programs.isEmpty {
                        Text("Aucun programme disponible")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundColor(.white)
                    }
                }
                .padding(.top, 12)
            }
            Spacer(minLength: 0)
        }
        .frame(width: 706, alignment: .leading)
        .offset(x: 536, y: 64)
    }

    // MARK: actions

    private func loadPanelEpg() {
        if let ch = panelChannel { app.loadEpgIfNeeded(ch) }
    }

    private func openChannels(_ id: String, _ title: String) {
        catId = id
        catTitle = title
        mode = .channels
        sel = 0
        area = .list
        refreshSelection()
    }

    private func pickChannel(_ item: CatalogItem) {
        if let c = app.channels.first(where: { $0.id == item.id }) {
            let genre = c.genreId
            let title = app.tvGenres.first { $0.id == genre }?.title ?? "ALL"
            catId = genre
            catTitle = title
            mode = .channels
            let list = channels
            if let i = list.firstIndex(where: { $0.id == c.id }) { sel = i } else { sel = 0 }
            area = .list
            refreshSelection()
        }
    }

    private func goBack() {
        if mode == .channels {
            mode = .cats
            let list = cats
            if let i = list.firstIndex(where: { $0.id == catId }) { sel = i } else { sel = 0 }
            area = .list
            refreshSelection()
        } else {
            app.back()
        }
    }

    private func move(_ dir: MoveCommandDirection) {
        let toolCount = tools.count
        switch dir {
        case .left:
            if area == .list {
                area = .tools
                toolIdx = 0
            } else {
                toolIdx = (toolIdx - 1 + toolCount) % toolCount
            }
        case .right:
            if area == .tools {
                area = .list
            }
        case .up:
            if area == .tools {
                toolIdx = (toolIdx - 1 + toolCount) % toolCount
            } else {
                sel = max(0, sel - 1)
                area = .list
                refreshSelection()
            }
        case .down:
            if area == .tools {
                toolIdx = (toolIdx + 1) % toolCount
            } else {
                sel = min(max(0, listCount - 1), sel + 1)
                area = .list
                refreshSelection()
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
        if mode == .cats {
            let list = cats
            if sel >= 0, sel < list.count {
                openChannels(list[sel].id, list[sel].title)
            }
        } else {
            let list = channels
            if sel >= 0, sel < list.count {
                app.playChannel(list, index: sel)
            }
        }
    }

    private func toolAction(_ id: String) {
        switch id {
        case "back": goBack()
        case "search": showSearch = true
        case "fav":
            if mode == .channels {
                let list = channels
                if sel >= 0, sel < list.count { app.toggleFav("tv", list[sel].id) }
            } else {
                let list = cats
                if sel >= 0, sel < list.count { app.toggleFavCat("tv", list[sel].id) }
            }
        case "sort":
            sortMode = (sortMode + 1) % 3
            sel = 0
            refreshSelection()
        case "catchup":
            showCatchup = true
        default: break
        }
    }
}

struct CatchupSheet: View {
    let channel: TVChannel?
    let programs: [EPGProgram]
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("CATCHUP — " + (channel?.name ?? ""))
                .font(.system(size: 24, weight: .semibold))
                .foregroundColor(.white)
            ScrollView(.vertical) {
                VStack(spacing: 8) {
                    ForEach(Array(programs.enumerated()), id: \.offset) { _, p in
                        Button {
                            dismiss()
                        } label: {
                            RowView(title: epgClock(p.start) + "  " + p.title, showCat: false, showStar: false, width: 600, height: 50, fontSize: 16)
                        }
                        .buttonStyle(PlainButtonStyle())
                    }
                }
            }
            Text("Échap pour fermer")
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(Color(hex: 0xB9CDF5))
        }
        .padding(40)
        .background(Color(hex: 0x08206E).ignoresSafeArea())
        .onExitCommand { dismiss() }
    }
}
