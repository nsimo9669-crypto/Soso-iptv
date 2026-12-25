import Foundation
import SwiftUI

enum Route: Equatable {
    case home
    case tv(catId: String, title: String)
    case grid(section: String, catId: String, title: String)
    case episodes(itemId: String)
    case info(view: String)
    case sourceForm(id: String)
}

struct HomeRow: Identifiable, Hashable {
    let id: String
    let title: String
    let isCat: Bool
}

final class AppModel: ObservableObject {

    // Navigation
    @Published var route: Route = .home
    private var history: [Route] = []

    // Onglet actif de l'accueil : live, vod, series, sources, reglages
    @Published var section: String = "live"

    // Catalogue (rempli entièrement au chargement de la source)
    @Published var tvGenres: [Genre] = []
    @Published var vodGenres: [Genre] = []
    @Published var seriesGenres: [Genre] = []
    @Published var channels: [TVChannel] = []
    @Published var vodAll: [CatalogItem] = []
    @Published var seriesAll: [CatalogItem] = []

    // Grille courante
    @Published var gridItems: [CatalogItem] = []
    @Published var gridTotal: Int = 0
    @Published var gridTitle: String = ""
    @Published var gridSection: String = "vod"
    @Published var detail: CatalogItem? = nil
    @Published var episodesItem: CatalogItem? = nil
    @Published var searchResults: [CatalogItem] = []

    // Lecture
    @Published var player: PlayItem? = nil

    // Favoris
    @Published var favTV: Set<String> = []
    @Published var favVOD: Set<String> = []
    @Published var favSeries: Set<String> = []
    @Published var favCats: Set<String> = []

    // Sources
    @Published var sources: [Source] = []
    @Published var activeSourceId: String = ""
    @Published var connected: Bool = true
    @Published var connectMessage: String = "Démo"
    @Published var loading: Bool = false
    @Published var loadProgress: Double = 0
    @Published var loadStatus: String = ""

    private var stalker: StalkerClient?
    private var xtream: XtreamClient?
    private var m3u: M3uClient?
    private var epgCache: [String: [EPGProgram]] = [:]
    private var loadToken = UUID()

    static let sections = ["live", "vod", "series", "sources", "reglages"]

    static func tileLabel(_ id: String) -> String {
        switch id {
        case "live": return "LIVE"
        case "vod": return "VOD"
        case "series": return "SERIE"
        case "sources": return "SOURCES"
        default: return "RÉGLAGES"
        }
    }

    static func tileImage(_ id: String) -> String {
        switch id {
        case "live": return "tile_tv"
        case "vod": return "tile_vod"
        case "series": return "tile_series"
        case "sources": return "tile_sources"
        default: return "tile_settings"
        }
    }

    init() {
        loadSources()
        loadFavorites()
    }

    static func withNow(_ list: [TVChannel]) -> [TVChannel] {
        let now = Date().timeIntervalSince1970
        return list.map { ch in
            var c = ch
            let progs = DemoData.epg(for: ch)
            c.epgNow = progs.first { $0.start <= now && now < $0.stop } ?? progs.first
            return c
        }
    }

    // MARK: - Navigation

    func go(_ r: Route) {
        if r != route { history.append(route) }
        route = r
    }

    func back() {
        if let prev = history.popLast() {
            route = prev
        } else {
            route = .home
        }
    }

    func goHome() {
        history.removeAll()
        route = .home
    }

    // MARK: - Sources

    var currentSource: Source? {
        sources.first { $0.id == activeSourceId }
    }

    var isDemo: Bool {
        (currentSource?.kind ?? .demo) == .demo
    }

    func loadSources() {
        let d = UserDefaults.standard
        if let data = d.data(forKey: "sources"),
           let list = try? JSONDecoder().decode([Source].self, from: data), !list.isEmpty {
            sources = list
        } else {
            sources = [Source(id: "demo", kind: .demo, name: "Démo", url: "demo",
                              mac: "00:1A:79:00:00:00", user: "", pass: "")]
        }
        activeSourceId = d.string(forKey: "activeSource") ?? sources[0].id
        if sources.first(where: { $0.id == activeSourceId }) == nil {
            activeSourceId = sources[0].id
        }
        setupSource()
    }

    func saveSources() {
        if let data = try? JSONEncoder().encode(sources) {
            UserDefaults.standard.set(data, forKey: "sources")
        }
    }

    func activateSource(_ s: Source) {
        if s.id == activeSourceId && !loading && connected && !channels.isEmpty { return }
        activeSourceId = s.id
        UserDefaults.standard.set(s.id, forKey: "activeSource")
        setupSource()
    }

    func addSource(_ s: Source) {
        sources.append(s)
        saveSources()
        activeSourceId = s.id
        UserDefaults.standard.set(s.id, forKey: "activeSource")
        setupSource()
    }

    func updateSource(_ s: Source) {
        guard let i = sources.firstIndex(where: { $0.id == s.id }) else { return }
        sources[i] = s
        saveSources()
        if s.id == activeSourceId {
            setupSource()
        }
    }

    func deleteActiveSource() {
        guard sources.count > 1, let cur = currentSource else { return }
        sources.removeAll { $0.id == cur.id }
        activeSourceId = sources[0].id
        UserDefaults.standard.set(activeSourceId, forKey: "activeSource")
        saveSources()
        setupSource()
    }

    func deleteSource(_ id: String) {
        guard sources.count > 1 else { return }
        sources.removeAll { $0.id == id }
        if activeSourceId == id {
            activeSourceId = sources[0].id
            UserDefaults.standard.set(activeSourceId, forKey: "activeSource")
            saveSources()
            setupSource()
        } else {
            saveSources()
        }
    }

    /// Vide toutes les données de la source précédente puis charge la nouvelle.
    func setupSource() {
        let token = UUID()
        loadToken = token

        stalker = nil
        xtream = nil
        m3u = nil
        epgCache = [:]
        tvGenres = []
        vodGenres = []
        seriesGenres = []
        channels = []
        vodAll = []
        seriesAll = []
        gridItems = []
        gridTotal = 0
        gridTitle = ""
        detail = nil
        episodesItem = nil
        searchResults = []
        connected = true
        connectMessage = ""

        guard let src = currentSource else {
            loading = false
            return
        }

        switch src.kind {
        case .demo:
            loading = false
            loadProgress = 1
            loadStatus = ""
            connected = true
            connectMessage = "Démo"
            tvGenres = DemoData.tvGenres
            vodGenres = DemoData.vodCats
            seriesGenres = DemoData.seriesCats
            channels = AppModel.withNow(DemoData.channels())
            vodAll = DemoData.vodItems
            seriesAll = DemoData.seriesItems
        case .stalker:
            startStalkerLoad(src, token)
        case .xtream:
            startXtreamLoad(src, token)
        case .m3u:
            startM3uLoad(src, token)
        }
    }

    private func applyProgress(_ token: UUID, _ status: String, _ progress: Double) {
        DispatchQueue.main.async {
            guard self.loadToken == token else { return }
            self.loadStatus = status
            self.loadProgress = progress
        }
    }

    private func finishLoad(_ token: UUID, src: Source) {
        DispatchQueue.main.async {
            guard self.loadToken == token else { return }
            self.loading = false
            self.loadProgress = 1
            self.connected = true
            self.connectMessage = src.name
            self.loadStatus = "Source prête — LIVE \(self.channels.count) · VOD \(self.vodAll.count) · SERIE \(self.seriesAll.count)"
        }
    }

    private func failLoad(_ token: UUID, _ error: Error) {
        DispatchQueue.main.async {
            guard self.loadToken == token else { return }
            self.loading = false
            self.connected = false
            self.connectMessage = error.localizedDescription
            self.loadStatus = "Échec : " + error.localizedDescription
        }
    }

    private func startStalkerLoad(_ src: Source, _ token: UUID) {
        let c = StalkerClient(profile: Profile(id: src.id, name: src.name, portalUrl: src.url,
                                               mac: src.mac, serial: "", deviceId: ""))
        stalker = c
        loading = true
        loadProgress = 0.02
        loadStatus = "Connexion à la source…"
        Task {
            do {
                _ = try await c.connect()
                guard self.loadToken == token else { return }
                self.applyProgress(token, "Genres…", 0.08)

                let gTV = (try? await c.genres("tv")) ?? []
                let gVOD = (try? await c.genres("vod")) ?? []
                let gSer = (try? await c.genres("series")) ?? []
                guard self.loadToken == token else { return }
                DispatchQueue.main.async {
                    guard self.loadToken == token else { return }
                    self.tvGenres = gTV
                    self.vodGenres = gVOD
                    self.seriesGenres = gSer
                    self.loadProgress = 0.15
                }

                self.applyProgress(token, "LIVE…", 0.18)
                let chs = (try? await c.channels()) ?? []
                guard self.loadToken == token else { return }
                DispatchQueue.main.async {
                    guard self.loadToken == token else { return }
                    self.channels = chs
                    self.loadProgress = 0.32
                    self.loadStatus = "LIVE — \(chs.count) chaînes"
                }

                // VOD : toutes les catégories, toutes les pages
                var vodAcc: [CatalogItem] = []
                var seenVod = Set<String>()
                let catCount = max(1, gVOD.count)
                for (i, g) in gVOD.enumerated() {
                    if self.loadToken != token { return }
                    var page = 0
                    var received = 0
                    var total = 1
                    while received < total && page < 100 {
                        guard let r = try? await c.list(section: "vod", catId: g.id, page: page) else { break }
                        if page == 0 { total = r.total }
                        if r.items.isEmpty { break }
                        for it in r.items {
                            var x = it
                            x.provider = g.id
                            let key = g.id + ":" + x.id
                            if !seenVod.contains(key) {
                                seenVod.insert(key)
                                vodAcc.append(x)
                            }
                        }
                        received += r.items.count
                        page += 1
                    }
                    let prog = 0.32 + 0.36 * Double(i + 1) / Double(catCount)
                    self.applyProgress(token, "VOD — \(vodAcc.count) films", prog)
                }
                guard self.loadToken == token else { return }
                DispatchQueue.main.async {
                    guard self.loadToken == token else { return }
                    self.vodAll = vodAcc
                }

                // Séries : toutes les catégories, toutes les pages
                var serAcc: [CatalogItem] = []
                var seenSer = Set<String>()
                let serCount = max(1, gSer.count)
                for (i, g) in gSer.enumerated() {
                    if self.loadToken != token { return }
                    var page = 0
                    var received = 0
                    var total = 1
                    while received < total && page < 100 {
                        guard let r = try? await c.list(section: "series", catId: g.id, page: page) else { break }
                        if page == 0 { total = r.total }
                        if r.items.isEmpty { break }
                        for it in r.items {
                            var x = it
                            x.provider = g.id
                            let key = g.id + ":" + x.id
                            if !seenSer.contains(key) {
                                seenSer.insert(key)
                                serAcc.append(x)
                            }
                        }
                        received += r.items.count
                        page += 1
                    }
                    let prog = 0.68 + 0.3 * Double(i + 1) / Double(serCount)
                    self.applyProgress(token, "SERIE — \(serAcc.count) séries", prog)
                }
                guard self.loadToken == token else { return }
                DispatchQueue.main.async {
                    guard self.loadToken == token else { return }
                    self.seriesAll = serAcc
                }
                self.finishLoad(token, src: src)
            } catch {
                self.failLoad(token, error)
            }
        }
    }

    private func startXtreamLoad(_ src: Source, _ token: UUID) {
        let c = XtreamClient(source: src)
        xtream = c
        loading = true
        loadProgress = 0.02
        loadStatus = "Connexion à la source…"
        Task {
            do {
                let gTV = (try? await c.liveCategories()) ?? []
                let gVOD = (try? await c.vodCategories()) ?? []
                let gSer = (try? await c.seriesCategories()) ?? []
                guard self.loadToken == token else { return }
                DispatchQueue.main.async {
                    guard self.loadToken == token else { return }
                    self.tvGenres = gTV
                    self.vodGenres = gVOD
                    self.seriesGenres = gSer
                    self.loadProgress = 0.1
                }
                self.applyProgress(token, "LIVE…", 0.12)
                let chs = (try? await c.liveStreams()) ?? []
                guard self.loadToken == token else { return }
                DispatchQueue.main.async {
                    guard self.loadToken == token else { return }
                    self.channels = chs
                    self.loadProgress = 0.4
                    self.loadStatus = "LIVE — \(chs.count) chaînes"
                }
                self.applyProgress(token, "VOD…", 0.45)
                let vods = await c.vodList(catId: "*")
                guard self.loadToken == token else { return }
                DispatchQueue.main.async {
                    guard self.loadToken == token else { return }
                    self.vodAll = vods
                    self.loadProgress = 0.72
                    self.loadStatus = "VOD — \(vods.count) films"
                }
                self.applyProgress(token, "SERIE…", 0.74)
                let sers = await c.seriesList(catId: "*")
                guard self.loadToken == token else { return }
                DispatchQueue.main.async {
                    guard self.loadToken == token else { return }
                    self.seriesAll = sers
                }
                self.finishLoad(token, src: src)
            } catch {
                self.failLoad(token, error)
            }
        }
    }

    private func startM3uLoad(_ src: Source, _ token: UUID) {
        let c = M3uClient(urlString: src.url)
        m3u = c
        loading = true
        loadProgress = 0.05
        loadStatus = "Téléchargement de la playlist…"
        Task {
            do {
                let chs = try await c.load()
                guard self.loadToken == token else { return }
                var seen: [String] = []
                for ch in chs where !ch.genreId.isEmpty && !seen.contains(ch.genreId) { seen.append(ch.genreId) }
                let gens = seen.map { Genre(id: $0, title: $0) }
                DispatchQueue.main.async {
                    guard self.loadToken == token else { return }
                    self.channels = chs
                    self.tvGenres = gens
                    self.vodGenres = []
                    self.seriesGenres = []
                    self.vodAll = []
                    self.seriesAll = []
                }
                self.finishLoad(token, src: src)
            } catch {
                self.failLoad(token, error)
            }
        }
    }

    // MARK: - Favoris

    func loadFavorites() {
        let d = UserDefaults.standard
        favTV = Set(d.stringArray(forKey: "fav.tv") ?? [])
        favVOD = Set(d.stringArray(forKey: "fav.vod") ?? [])
        favSeries = Set(d.stringArray(forKey: "fav.series") ?? [])
        favCats = Set(d.stringArray(forKey: "fav.cats") ?? [])
    }

    func saveFavorites() {
        let d = UserDefaults.standard
        d.set(Array(favTV), forKey: "fav.tv")
        d.set(Array(favVOD), forKey: "fav.vod")
        d.set(Array(favSeries), forKey: "fav.series")
        d.set(Array(favCats), forKey: "fav.cats")
    }

    func isFav(_ section: String, _ id: String) -> Bool {
        switch section {
        case "tv", "live": return favTV.contains(id)
        case "vod": return favVOD.contains(id)
        default: return favSeries.contains(id)
        }
    }

    func toggleFav(_ section: String, _ id: String) {
        switch section {
        case "tv", "live":
            if favTV.contains(id) { favTV.remove(id) } else { favTV.insert(id) }
        case "vod":
            if favVOD.contains(id) { favVOD.remove(id) } else { favVOD.insert(id) }
        default:
            if favSeries.contains(id) { favSeries.remove(id) } else { favSeries.insert(id) }
        }
        saveFavorites()
    }

    func isFavCat(_ section: String, _ id: String) -> Bool {
        favCats.contains(section + ":" + id)
    }

    func toggleFavCat(_ section: String, _ id: String) {
        let key = section + ":" + id
        if favCats.contains(key) { favCats.remove(key) } else { favCats.insert(key) }
        saveFavorites()
    }

    func clearFavorites() {
        favTV = []
        favVOD = []
        favSeries = []
        saveFavorites()
    }

    // MARK: - Accueil

    func homeRows() -> [HomeRow] {
        switch section {
        case "sources":
            var rows: [HomeRow] = sources.map { s in
                HomeRow(id: "src:" + s.id, title: s.name.isEmpty ? s.url : s.name, isCat: false)
            }
            rows.append(HomeRow(id: "add", title: "+ NOUVELLE SOURCE", isCat: false))
            rows.append(HomeRow(id: "edit", title: "MODIFIER LA SOURCE ACTIVE", isCat: false))
            rows.append(HomeRow(id: "delete", title: "SUPPRIMER LA SOURCE ACTIVE", isCat: false))
            return rows
        case "reglages":
            return [
                HomeRow(id: "apropos", title: "À PROPOS", isCat: false),
                HomeRow(id: "support", title: "SUPPORT", isCat: false),
                HomeRow(id: "clear", title: "VIDER LES FAVORIS", isCat: false),
            ]
        case "live":
            return liveRows()
        default:
            var rows: [HomeRow] = [
                HomeRow(id: "fav", title: "FAVORITE", isCat: false),
                HomeRow(id: "*", title: "ALL", isCat: false),
            ]
            for g in genresFor(section) {
                rows.append(HomeRow(id: g.id, title: g.title, isCat: true))
            }
            return rows
        }
    }

    func liveRows() -> [HomeRow] {
        var rows: [HomeRow] = [
            HomeRow(id: "fav", title: "FAVORITE", isCat: false),
            HomeRow(id: "*", title: "ALL", isCat: false),
        ]
        for g in tvGenres {
            rows.append(HomeRow(id: g.id, title: g.title, isCat: true))
        }
        return rows
    }

    func genresFor(_ sec: String) -> [Genre] {
        switch sec {
        case "live": return tvGenres
        case "vod": return vodGenres
        case "series": return seriesGenres
        default: return []
        }
    }

    // MARK: - TV

    func tvCatRows() -> [HomeRow] { liveRows() }

    func channelsFor(_ catId: String) -> [TVChannel] {
        if catId == "fav" { return channels.filter { favTV.contains($0.id) } }
        if catId == "*" { return channels }
        return channels.filter { $0.genreId == catId }
    }

    func epgFor(_ ch: TVChannel) -> [EPGProgram] {
        if isDemo { return DemoData.epg(for: ch) }
        return epgCache[ch.id] ?? []
    }

    func loadEpgIfNeeded(_ ch: TVChannel) {
        if isDemo { return }
        if epgCache[ch.id] != nil { return }
        let token = loadToken
        if let xt = xtream {
            Task {
                let list = await xt.epg(streamId: ch.id)
                DispatchQueue.main.async {
                    guard self.loadToken == token else { return }
                    self.epgCache[ch.id] = list
                    self.objectWillChange.send()
                }
            }
            return
        }
        if let st = stalker {
            Task {
                let list = await st.tvEpg(ch.id)
                DispatchQueue.main.async {
                    guard self.loadToken == token else { return }
                    self.epgCache[ch.id] = list
                    self.objectWillChange.send()
                }
            }
        }
    }

    // MARK: - Grille VOD / Séries (en mémoire, instantanée)

    func itemsFor(section: String, catId: String) -> [CatalogItem] {
        if isDemo { return filterDemo(section: section, catId: catId) }
        let all = section == "vod" ? vodAll : seriesAll
        if catId == "fav" {
            let f = section == "vod" ? favVOD : favSeries
            return all.filter { f.contains($0.id) }
        }
        if catId == "*" { return all }
        return all.filter { $0.provider == catId }
    }

    private func filterDemo(section: String, catId: String) -> [CatalogItem] {
        let all = section == "vod" ? DemoData.vodItems : DemoData.seriesItems
        if catId == "fav" {
            let f = section == "vod" ? favVOD : favSeries
            return all.filter { f.contains($0.id) }
        }
        if catId == "*" { return all }
        if catId == "vn" || catId == "sn" { return all.filter { ($0.year ?? 0) >= 2025 } }
        if catId == "netflix" || catId == "prime" || catId == "paramount" || catId == "apple" {
            return all.filter { $0.provider == catId }
        }
        if catId.hasPrefix("stop") {
            let y = Int(catId.dropFirst(4)) ?? 0
            return all.filter { $0.year == y }
        }
        if catId.hasPrefix("top") {
            let y = Int(catId.dropFirst(3)) ?? 0
            return all.filter { $0.year == y }
        }
        return all
    }

    func openGrid(section: String, catId: String, title: String) {
        gridSection = section
        gridTitle = title
        gridItems = itemsFor(section: section, catId: catId)
        gridTotal = gridItems.count
        detail = gridItems.first
        go(.grid(section: section, catId: catId, title: title))
    }

    func loadGrid(section: String, catId: String) {
        gridItems = itemsFor(section: section, catId: catId)
        gridTotal = gridItems.count
        detail = gridItems.first
    }

    func selectItem(_ item: CatalogItem) {
        detail = item
        guard !isDemo, let st = stalker else { return }
        let token = loadToken
        let section = gridSection
        Task {
            let d = await st.info(section: section, item: item)
            DispatchQueue.main.async {
                guard self.loadToken == token else { return }
                if self.detail?.id == item.id { self.detail = d }
            }
        }
    }

    // MARK: - Séries

    func openEpisodes(_ item: CatalogItem) {
        episodesItem = item
        go(.episodes(itemId: item.id))
        if !isDemo, let st = stalker {
            let token = loadToken
            Task {
                let d = await st.info(section: "series", item: item)
                DispatchQueue.main.async {
                    guard self.loadToken == token else { return }
                    if self.episodesItem?.id == item.id { self.episodesItem = d }
                }
            }
        }
    }

    // MARK: - Recherche

    func search(section: String, query: String) {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if q.isEmpty { searchResults = []; return }
        if section == "tv" || section == "live" {
            let res = channels.filter { $0.name.lowercased().contains(q) }
            searchResults = res.map { CatalogItem(id: $0.id, name: $0.name, cmd: $0.cmd) }
            return
        }
        let all = section == "vod" ? vodAll : seriesAll
        searchResults = all.filter { $0.name.lowercased().contains(q) }
    }

    // MARK: - Lecture

    func resolveLink(section: String, item: CatalogItem) async -> URL? {
        if isDemo {
            return Bundle.main.url(forResource: "demo", withExtension: "mp4")
        }
        if let st = stalker {
            return try? await st.link(section: section, item: item)
        }
        if let xt = xtream {
            return xt.linkURL(section: section, item: item)
        }
        if m3u != nil {
            return URL(string: item.cmd)
        }
        return nil
    }

    func playChannel(_ list: [TVChannel], index: Int) {
        guard index >= 0, index < list.count else { return }
        let ch = list[index]
        let now = Date().timeIntervalSince1970
        let programs = epgFor(ch)
        let cur = programs.first { $0.start <= now && now < $0.stop } ?? ch.epgNow
        let sub = cur.map { epgClock($0.start) + " · " + $0.title } ?? ""
        let chans: [PlayerChannel] = list.map { c in
            var s = ""
            if let n = c.epgNow { s = epgClock(n.start) + " · " + n.title }
            return PlayerChannel(id: c.id, title: c.name, subtitle: s, section: "tv", cmd: c.cmd)
        }
        player = PlayItem(title: ch.name, subtitle: sub, url: nil, isLive: true,
                          channels: chans, startIndex: index)
    }

    func playVod(_ item: CatalogItem) {
        var parts: [String] = []
        if let y = item.year { parts.append(String(y)) }
        if !item.genres.isEmpty { parts.append(item.genres.joined(separator: ", ")) }
        let sub = parts.joined(separator: " · ")
        Task {
            let url = await resolveLink(section: "vod", item: item)
            DispatchQueue.main.async {
                self.player = PlayItem(title: item.name, subtitle: sub, url: url, isLive: false)
            }
        }
    }

    func playEpisode(_ ep: Episode, seriesName: String) {
        let item = CatalogItem(id: ep.id, name: ep.title, cmd: ep.cmd)
        Task {
            let url = await resolveLink(section: "vod", item: item)
            DispatchQueue.main.async {
                self.player = PlayItem(title: ep.title, subtitle: seriesName, url: url, isLive: false)
            }
        }
    }
}
