import SwiftUI

struct TvView: View {
    @EnvironmentObject var app: AppModel
    @StateObject private var previewEngine = Lecteur()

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
    @State private var previewTask: Task<Void, Never>? = nil
    @State private var epgTask: Task<Void, Never>? = nil

    @State private var son: Bool = false
    @State private var accelerateur = Accelerateur()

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

    private var panelList: [TVChannel] {
        if mode == .channels { return channels }
        if sel >= 0, sel < cats.count { return app.channelsFor(cats[sel].id) }
        return []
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
            Color.clear
                .frame(width: 1920, height: 1080)
                .contentShape(Rectangle())
            HeaderView(section: "TV", title: headerTitle)
            toolbar
            leftColumn
            rightPanel
            footer
        }
        .frame(width: 1920, height: 1080, alignment: .topLeading)
        .navigationSonore(alternance: son, menu: menuActions, onSelect: activateSelected,
                          onMove: { dir in move(dir) })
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
            // En entrant dans une catégorie : curseur sur la première chaîne
            // et lecture immédiate de l'aperçu.
            mode = .channels
            area = .list
            sel = 0
            refreshSelection()
        }
        .onDisappear {
            previewTask?.cancel()
            epgTask?.cancel()
            previewEngine.stop()
            previewKey = ""
        }
        .onChange(of: app.channels.count) { _ in
            if sel >= listCount { sel = max(0, listCount - 1) }
            refreshSelection()
        }
        .onChange(of: cats.count) { _ in
            if mode == .cats, sel >= listCount { sel = max(0, listCount - 1) }
            refreshSelection()
        }
        .onChange(of: app.player?.id) { newValue in
            if newValue != nil {
                stopPreview()
            } else {
                previewEngine.reactivateAudio()
                refreshSelection()
                // Retour du lecteur plein écran : on remet le focus sur la
                // navigation (sinon les flèches restent sans effet).
                son.toggle()
            }
        }
    }

    private func refocus() {
        son.toggle()
    }

    /// Menu d'appui long : options de la chaîne ou de la catégorie en cours.
    private var menuActions: [TVMenuAction] {
        if mode == .channels {
            let list = channels
            guard sel >= 0, sel < list.count else { return [] }
            let c = list[sel]
            let fav = app.favTV.contains(c.id)
            return [
                TVMenuAction(title: fav ? "Retirer des favoris" : "Ajouter aux favoris",
                             symbol: fav ? "star.slash" : "star") {
                    app.toggleFav("tv", c.id)
                },
                TVMenuAction(title: "Regarder en plein écran", symbol: "play.rectangle.fill") {
                    stopPreview()
                    // 2.56 : le portail doit libérer la session de l'aperçu
                    // avant que le plein écran ouvre la sienne (sessions
                    // uniques : sinon certaines chaînes ne démarrent jamais).
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                        app.playChannel(list, index: sel)
                    }
                }
            ]
        }
        let list = cats
        guard sel >= 0, sel < list.count else { return [] }
        let r = list[sel]
        var acts: [TVMenuAction] = []
        if r.isCat {
            acts.append(TVMenuAction(title: "Déplacer en haut", symbol: "arrow.up.to.line") {
                app.moveCategory(section: "live", id: r.id, toTop: true)
            })
            acts.append(TVMenuAction(title: "Déplacer en bas", symbol: "arrow.down.to.line") {
                app.moveCategory(section: "live", id: r.id, toTop: false)
            })
            acts.append(TVMenuAction(title: "Supprimer la catégorie", symbol: "trash", destructive: true) {
                app.hideCategory(section: "live", id: r.id)
            })
        }
        let favCat = app.isFavCat("tv", r.id)
        acts.append(TVMenuAction(title: favCat ? "Retirer des favoris" : "Ajouter aux favoris",
                                 symbol: favCat ? "star.slash" : "star") {
            app.toggleFavCat("tv", r.id)
        })
        return acts
    }

    /// Coupe l'aperçu : plein écran ouvert, un seul décodeur et un seul son.
    private func stopPreview() {
        previewTask?.cancel()
        previewEngine.stop()
        previewKey = ""
    }

    // MARK: aperçu vidéo (libVLC dans le petit écran)

    private func preview(_ ch: TVChannel?) {
        let key = ch?.id ?? ""
        if key == previewKey { return }
        previewKey = key
        previewTask?.cancel()
        guard let c = ch, app.connected, app.player == nil else {
            previewEngine.stop()
            return
        }
        // On ne coupe pas l'aperçu ici : il continue jusqu'à ce que le nouveau
        // flux soit prêt à s'ouvrir (un seul arrêt au lieu d'un par déplacement).
        let wanted = key
        let list = panelList
        let payload = CatalogItem(id: c.id, name: c.name, cmd: c.cmd)
        // Petit délai : un défilement rapide des chaînes ne lance qu'une seule
        // résolution de lien, celle où le curseur s'arrête.
        previewTask = Task {
            try? await Task.sleep(nanoseconds: 160_000_000)
            if Task.isCancelled { return }
            let stream = await app.resolveStream(section: "tv", item: payload)
            if Task.isCancelled { return }
            DispatchQueue.main.async {
                guard self.previewKey == wanted, self.app.player == nil else { return }
                guard let s = stream else {
                    self.previewEngine.stop()
                    return
                }
                self.previewEngine.open(url: s.url, headers: s.headers, live: true, settings: self.app.settings)
                self.app.prefetchChannels(list, around: c.id)
            }
        }
    }

    private func refreshSelection() {
        preview(panelChannel)
        loadPanelEpg()
    }

    private var toolbar: some View {
        VStack(spacing: 39) {
            ForEach(Array(tools.enumerated()), id: \.offset) { idx, it in
                ToolTile(symbol: it.0, label: it.1, focused: area == .tools && toolIdx == idx)
            }
        }
        .offset(x: 57, y: 138)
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
            VStack(spacing: 12) {
                ForEach(Array(slice.enumerated()), id: \.element.id) { off, c in
                    let idx = start + off
                    RowView(title: c.title, showCat: c.isCat, showStar: true,
                            isFav: app.isFavCat("tv", c.id),
                            selected: idx == sel,
                            width: 498, height: 75, fontSize: 24)
                }
                if total == 0 {
                    Text("Aucune catégorie")
                        .font(.system(size: 25.5, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(width: 498, height: 81)
                }
                Spacer(minLength: 0)
            }
            .padding(.vertical, 6)
        }
        .frame(width: 528, height: 780, alignment: .top)
        .offset(x: 225, y: 141)
    }

    private var channelsList: some View {
        let all = channels
        let total = all.count
        let visibleCount = 6
        let start = total <= visibleCount ? 0 : min(max(0, sel - 3), total - visibleCount)
        let end = min(total, start + visibleCount)
        let slice: [TVChannel] = start < end ? Array(all[start..<end]) : []
        return ZStack(alignment: .top) {
            VStack(spacing: 12) {
                if catTitle != "ALL" && catTitle != "FAVORITE" {
                    channelHeaderRow
                }
                ForEach(Array(slice.enumerated()), id: \.element.id) { off, c in
                    let idx = start + off
                    chanRow(c, selected: idx == sel)
                }
                if total == 0 {
                    Text("Aucune chaîne")
                        .font(.system(size: 25.5, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(width: 528, height: 81)
                }
                Spacer(minLength: 0)
            }
            .padding(.vertical, 6)
        }
        .frame(width: 528, height: 780, alignment: .top)
        .offset(x: 225, y: 141)
    }

    private var channelHeaderRow: some View {
        HStack(spacing: 12) {
            Text("🇫🇷").font(.system(size: 28.5))
            Text(catTitle)
                .font(.system(size: 22.5, weight: .semibold))
                .foregroundColor(.white)
                .lineLimit(1)
            Spacer(minLength: 0)
            Circle().fill(Color.white).frame(width: 12, height: 12)
        }
        .padding(.horizontal, 18)
        .frame(width: 528, height: 81)
        .background(RoundedRectangle(cornerRadius: 7.5).fill(Color(hex: 0x071B4D, alpha: 0.55)))
        .overlay(RoundedRectangle(cornerRadius: 7.5).stroke(Color(hex: 0x6EA0FF, alpha: 0.20), lineWidth: 1.5))
    }

    private func chanRow(_ c: TVChannel, selected isSel: Bool) -> some View {
        HStack(spacing: 15) {
            ZStack {
                Color.white
                Text(c.logoText.isEmpty ? "TV" : c.logoText)
                    .font(.system(size: 21, weight: .bold))
                    .foregroundColor(Color(hex: 0x0A2A6B))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .padding(3)
            }
            .frame(width: 66, height: 66)
            .clipShape(RoundedRectangle(cornerRadius: 6))

            VStack(alignment: .leading, spacing: 3) {
                Text(c.name)
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundColor(.white)
                    .lineLimit(1)
                if let now = c.epgNow {
                    HStack(spacing: 7.5) {
                        Image(systemName: "clock").font(.system(size: 16.5, weight: .semibold))
                        Text(epgClock(now.start) + " " + now.title)
                            .font(.system(size: 18, weight: .semibold))
                            .lineLimit(1)
                    }
                    .foregroundColor(isSel ? Color(hex: 0xF2F7FF) : Color(hex: 0xD7E5FF))
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 15)
        .frame(width: 528, height: 96)
        .background(
            RoundedRectangle(cornerRadius: 7.5).fill(
                LinearGradient(colors: isSel ? [Color(hex: 0x6EA3FF), Color(hex: 0x2A63DC)] : [Color(hex: 0x14418C), Color(hex: 0x0C2B66)],
                               startPoint: .leading, endPoint: .trailing))
        )
        .overlay(RoundedRectangle(cornerRadius: 7.5).stroke(isSel ? Color.white : Color(hex: 0x82B9FF, alpha: 0.22), lineWidth: isSel ? 2 : 1))
    }

    private var footer: some View {
        let count = mode == .channels ? channels.count : app.channelsFor(catId).count
        return Text("\(count) RECORDS.")
            .font(.system(size: 22.5, weight: .semibold))
            .foregroundColor(Color(hex: 0xE2ECFF))
            .offset(x: 225, y: 1080 - 114)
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
            PreviewPane(engine: previewEngine, active: !previewKey.isEmpty)

            if let c = ch {
                Text(c.name)
                    .font(.system(size: 45, weight: .semibold))
                    .foregroundColor(.white)
                    .lineLimit(1)
                    .padding(.top, 21)
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Array(programs.enumerated()), id: \.offset) { _, p in
                        EpgRow(program: p, live: p.start <= now && now < p.stop)
                    }
                    if programs.isEmpty {
                        Text("Aucun programme disponible")
                            .font(.system(size: 25.5, weight: .semibold))
                            .foregroundColor(.white)
                    }
                }
                .padding(.top, 18)
            }
            Spacer(minLength: 0)
        }
        .frame(width: 1059, alignment: .leading)
        .offset(x: 804, y: 96)
    }

    // MARK: actions

    private func loadPanelEpg() {
        guard let ch = panelChannel else { return }
        epgTask?.cancel()
        epgTask = Task {
            try? await Task.sleep(nanoseconds: 400_000_000)
            if Task.isCancelled { return }
            app.loadEpgIfNeeded(ch)
        }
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
            accelerateur.reset()
            if area == .list {
                area = .tools
                toolIdx = 0
            } else {
                toolIdx = (toolIdx - 1 + toolCount) % toolCount
            }
        case .right:
            accelerateur.reset()
            if area == .tools {
                area = .list
            } else if mode == .channels {
                let list = channels
                if sel >= 0, sel < list.count {
                    stopPreview()
                    app.playChannel(list, index: sel)
                }
            } else {
                let list = cats
                if sel >= 0, sel < list.count {
                    openChannels(list[sel].id, list[sel].title)
                }
            }
        case .up:
            if area == .tools {
                toolIdx = (toolIdx - 1 + toolCount) % toolCount
            } else {
                let pas = accelerateur.pas(dir)
                sel = max(0, sel - pas)
                area = .list
                refreshSelection()
            }
        case .down:
            if area == .tools {
                toolIdx = (toolIdx + 1) % toolCount
            } else {
                let pas = accelerateur.pas(dir)
                sel = min(max(0, listCount - 1), sel + pas)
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
                stopPreview()
                // 2.56 : pause de 0,4 s — le portail libère la session de
                // l'aperçu avant que le plein écran ouvre la sienne. Sans
                // elle, certaines chaînes jouaient en petit écran mais le
                // plein écran ne démarrait jamais.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                    app.playChannel(list, index: sel)
                }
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
        VStack(alignment: .leading, spacing: 21) {
            Text("CATCHUP — " + (channel?.name ?? ""))
                .font(.system(size: 36, weight: .semibold))
                .foregroundColor(.white)
            ScrollView(.vertical) {
                VStack(spacing: 12) {
                    ForEach(Array(programs.enumerated()), id: \.offset) { _, p in
                        Button {
                            dismiss()
                        } label: {
                            RowView(title: epgClock(p.start) + "  " + p.title, showCat: false, showStar: false, width: 900, height: 75, fontSize: 24)
                        }
                        .buttonStyle(BoutonSansEffet())
                    }
                }
            }
            Text("Échap pour fermer")
                .font(.system(size: 19.5, weight: .semibold))
                .foregroundColor(Color(hex: 0xB9CDF5))
        }
        .padding(60)
        .background(Color(hex: 0x050D2B).ignoresSafeArea())
        .onExitCommand { dismiss() }
    }
}


/// Aperçu vidéo isolé : seul ce petit écran observe le moteur VLC, donc ses
/// mises à jour (démarrage, tampon, erreur) ne redessinent pas toute la liste.
struct PreviewPane: View {
    @ObservedObject var engine: Lecteur
    let active: Bool

    var body: some View {
        ZStack {
            Color(hex: 0x061A52)
            if active {
                SurfaceLecteur(engine: engine)
                if !engine.started, let f = engine.failure {
                    Text(f)
                        .font(.system(size: 24, weight: .semibold))
                        .foregroundColor(.white)
                        .padding(18)
                        .background(RoundedRectangle(cornerRadius: 12).fill(Color.black.opacity(0.55)))
                }
            } else if let ui = loadBundleImage("banner", ext: "jpg") {
                Image(uiImage: ui).resizable().scaledToFill()
            }
        }
        .frame(width: 1059, height: 597)
        .clipped()
        .clipShape(RoundedRectangle(cornerRadius: 6))
    }
}
