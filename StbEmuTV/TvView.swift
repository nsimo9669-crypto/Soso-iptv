import SwiftUI
import AVFoundation

struct TvView: View {
    @EnvironmentObject var app: AppModel

    @State private var mode: Mode = .channels
    @State private var catId: String
    @State private var catTitle: String
    @State private var sel: Int = 0
    @State private var catIdx: Int = 0
    @State private var toolIdx: Int = 0
    @State private var sortMode: Int = 0
    @State private var showSearch = false
    @State private var showCatchup = false
    @State private var previewPlayer: AVPlayer? = nil
    @State private var previewKey: String = ""

    @FocusState private var focus: TVFocus?

    enum Mode { case cats, channels }
    enum TVFocus: Hashable {
        case tool(Int)
        case cat(Int)
        case chan(Int)
    }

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

    private var headerTitle: String {
        if mode == .channels { return catTitle }
        if catIdx >= 0 && catIdx < cats.count { return cats[catIdx].title }
        return catTitle
    }

    private var panelChannel: TVChannel? {
        if mode == .channels {
            let list = channels
            if sel >= 0 && sel < list.count { return list[sel] }
            return nil
        }
        if catIdx >= 0 && catIdx < cats.count {
            return app.channelsFor(cats[catIdx].id).first
        }
        return nil
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            HeaderView(section: "TV", title: headerTitle)
            toolbar
            leftColumn
            rightPanel
            footer
        }
        .onExitCommand { goBack() }
        .sheet(isPresented: $showSearch) {
            SearchSheet(section: "tv") { item in
                showSearch = false
                pickChannel(item)
            }
        }
        .sheet(isPresented: $showCatchup) {
            CatchupSheet(channel: panelChannel, programs: panelPrograms)
        }
        .onAppear { preview(panelChannel) }
        .onDisappear {
            previewPlayer?.pause()
            previewPlayer = nil
        }
        .onChange(of: focus) { f in
            switch f {
            case .chan(let i):
                mode = .channels
                sel = i
                let list = self.channels
                preview(i >= 0 && i < list.count ? list[i] : nil)
                loadPanelEpg()
            case .cat(let i):
                catIdx = i
                let c = self.panelChannel
                preview(c)
                loadPanelEpg()
            default:
                break
            }
        }
    }

    // Aperçu vidéo (petit écran) de la chaîne sélectionnée
    private func preview(_ ch: TVChannel?) {
        let key = ch?.id ?? ""
        if key == previewKey { return }
        previewKey = key
        previewPlayer?.pause()
        previewPlayer = nil
        guard let c = ch, app.connected, !app.loading else { return }
        let wanted = key
        let payload = CatalogItem(id: c.id, name: c.name, cmd: c.cmd)
        Task {
            let url = await app.resolveLink(section: "tv", item: payload)
            DispatchQueue.main.async {
                guard self.previewKey == wanted else { return }
                guard let u = url else { return }
                let p = AVPlayer(url: u)
                p.isMuted = true
                p.play()
                self.previewPlayer = p
            }
        }
    }

    private var toolbar: some View {
        let items: [(String, String, String)] = [
            ("arrow.left", "Back", "back"),
            ("magnifyingglass", "Search", "search"),
            ("star", "Favorite", "fav"),
            ("arrow.up.arrow.down", "Sort", "sort"),
            ("clock.arrow.circlepath", "Catchup", "catchup"),
        ]
        return VStack(spacing: 26) {
            ForEach(Array(items.enumerated()), id: \.offset) { idx, it in
                ToolButton(symbol: it.0, label: it.1, focused: focus == .tool(idx)) {
                    toolAction(it.2)
                }
                .focused($focus, equals: .tool(idx))
            }
        }
        .offset(x: 38, y: 92)
    }

    private var leftColumn: some View {
        Group {
            if mode == .cats {
                ScrollViewReader { proxy in
                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(spacing: 8) {
                            ForEach(Array(cats.enumerated()), id: \.element.id) { i, c in
                                Button {
                                    catIdx = i
                                    openChannels(c.id, c.title)
                                } label: {
                                    RowView(title: c.title, showCat: c.isCat, showStar: true,
                                            isFav: app.isFavCat("tv", c.id),
                                            selected: focus == .cat(i),
                                            width: 332, height: 50, fontSize: 16)
                                }
                                .buttonStyle(PlainButtonStyle())
                                .focused($focus, equals: .cat(i))
                                .id(i)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                    .frame(width: 352, height: 520, alignment: .top)
                    .onChange(of: focus) { f in
                        if case .cat(let i) = f {
                            withAnimation(.easeOut(duration: 0.15)) { proxy.scrollTo(i, anchor: .center) }
                        }
                    }
                }
                .offset(x: 150, y: 94)
            } else {
                ScrollViewReader { proxy in
                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(spacing: 8) {
                            if catTitle != "ALL" && catTitle != "FAVORITE" {
                                channelHeaderRow
                            }
                            ForEach(Array(channels.enumerated()), id: \.element.id) { i, c in
                                chanRow(i, c)
                            }
                            if channels.isEmpty {
                                Text("Aucune chaîne")
                                    .font(.system(size: 17, weight: .semibold))
                                    .foregroundColor(.white)
                                    .frame(width: 352, height: 54)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                    .frame(width: 352, height: 520, alignment: .top)
                    .onChange(of: focus) { f in
                        if case .chan(let i) = f {
                            withAnimation(.easeOut(duration: 0.15)) { proxy.scrollTo(i, anchor: .center) }
                        }
                    }
                }
                .offset(x: 150, y: 94)
            }
        }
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

    private func chanRow(_ i: Int, _ c: TVChannel) -> some View {
        let isSel = focus == .chan(i)
        return Button {
            sel = i
            app.playChannel(channels, index: i)
        } label: {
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
        .buttonStyle(PlainButtonStyle())
        .focused($focus, equals: .chan(i))
        .id(i)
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
            // aperçu vidéo du flux
            ZStack {
                Color(hex: 0x061A52)
                if let p = previewPlayer {
                    PlayerLayerView(player: p)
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
    }

    private func pickChannel(_ item: CatalogItem) {
        if let c = app.channels.first(where: { $0.id == item.id }) {
            let genre = c.genreId
            let title = app.tvGenres.first { $0.id == genre }?.title ?? "ALL"
            catId = genre
            catTitle = title
            mode = .channels
            if let i = channels.firstIndex(where: { $0.id == c.id }) { sel = i }
            loadPanelEpg()
        }
    }

    private func goBack() {
        if mode == .channels {
            mode = .cats
            if let i = cats.firstIndex(where: { $0.id == catId }) { catIdx = i }
            loadPanelEpg()
        } else {
            app.back()
        }
    }

    private func toolAction(_ id: String) {
        switch id {
        case "back": goBack()
        case "search": showSearch = true
        case "fav":
            if mode == .channels {
                if sel >= 0 && sel < channels.count {
                    let c = channels[sel]
                    app.toggleFav("tv", c.id)
                }
            } else if catIdx >= 0 && catIdx < cats.count {
                app.toggleFavCat("tv", cats[catIdx].id)
            }
        case "sort":
            sortMode = (sortMode + 1) % 3
            sel = 0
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
