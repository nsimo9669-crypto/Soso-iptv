import Foundation
import SwiftUI

enum Route: Equatable {
    case home
    case tv(catId: String, title: String)
    case grid(section: String, catId: String, title: String)
    case episodes(itemId: String)
    case info(view: String)
    case addSource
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

    // Catalogue
    @Published var tvGenres: [Genre] = DemoData.tvGenres
    @Published var vodGenres: [Genre] = DemoData.vodCats
    @Published var seriesGenres: [Genre] = DemoData.seriesCats
    @Published var channels: [TVChannel] = []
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

    private var stalker: StalkerClient?
    private var xtream: XtreamClient?
    private var m3u: M3uClient?
    private var epgCache: [String: [EPGProgram]] = [:]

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
        channels = AppModel.withNow(DemoData.channels())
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
        setupSource()
    }

    func saveSources() {
        if let data = try? JSONEncoder().encode(sources) {
            UserDefaults.standard.set(data, forKey: "sources")
        }
    }

    func activateSource(_ s: Source) {
        activeSourceId = s.id
        UserDefaults.standard.set(s.id, forKey: "activeSource")
        setupSource()
    }

    func addSource(_ s: Source) {
        sources.append(s)
        saveSources()
        activateSource(s)
    }

    func setupSource() {
        guard let src = currentSource else { return }
        stalker = nil
        xtream = nil
        m3u = nil
        epgCache = [:]
        switch src.kind {
        case .demo:
            connected = true
            connectMessage = "Démo"
            tvGenres = DemoData.tvGenres
            vodGenres = DemoData.vodCats
            seriesGenres = DemoData.seriesCats
            channels = AppModel.withNow(DemoData.channels())
        case .stalker:
            let c = StalkerClient(profile: Profile(id: src.id, name: src.name, portalUrl: src.url,
                                                   mac: src.mac, serial: "", deviceId: ""))
            stalker = c
            connectStalker(c)
        case .xtream:
            let c = XtreamClient(source: src)
            xtream = c
            connectXtream(c)
        case .m3u:
            let c = M3uClient(urlString: src.url)
            m3u = c
            connectM3u(c)
        }
    }

    private func connectStalker(_ c: StalkerClient) {
        Task {
            do {
                let name = try await c.connect()
                let gTV = try? await c.genres("tv")
                let gVOD = try? await c.genres("vod")
                let gSer = try? await c.genres("series")
                let chs = try? await c.channels()
                DispatchQueue.main.async {
                    self.connected = true
                    self.connectMessage = name
                    if let g = gTV, !g.isEmpty { self.tvGenres = g }
                    if let g = gVOD, !g.isEmpty { self.vodGenres = g }
                    if let g = gSer, !g.isEmpty { self.seriesGenres = g }
                    if let ch = chs { self.channels = ch }
                }
            } catch {
                DispatchQueue.main.async {
                    self.connected = false
                    self.connectMessage = error.localizedDescription
                }
            }
        }
    }

    private func connectXtream(_ c: XtreamClient) {
        Task {
            do {
                let gTV = try await c.liveCategories()
                let gVOD = try await c.vodCategories()
                let gSer = try await c.seriesCategories()
                let chs = try await c.liveStreams()
                DispatchQueue.main.async {
                    self.connected = true
                    self.connectMessage = self.currentSource?.name ?? "Xtream"
                    if !gTV.isEmpty { self.tvGenres = gTV }
                    if !gVOD.isEmpty { self.vodGenres = gVOD }
                    if !gSer.isEmpty { self.seriesGenres = gSer }
                    self.channels = chs
                }
            } catch {
                DispatchQueue.main.async {
                    self.connected = false
                    self.connectMessage = error.localizedDescription
                }
            }
        }
    }

    private func connectM3u(_ c: M3uClient) {
        Task {
            do {
                let chs = try await c.load()
                var seen: [String] = []
                for ch in chs where !ch.genreId.isEmpty && !seen.contains(ch.genreId) { seen.append(ch.genreId) }
                let gens = seen.map { Genre(id: $0, title: $0) }
                DispatchQueue.main.async {
                    self.connected = true
                    self.connectMessage = self.currentSource?.name ?? "M3U"
                    self.channels = chs
                    self.tvGenres = gens
                    self.vodGenres = []
                    self.seriesGenres = []
                }
            } catch {
                DispatchQueue.main.async {
                    self.connected = false
                    self.connectMessage = error.localizedDescription
                }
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
            rows.append(HomeRow(id: "add", title: "+ AJOUTER UNE SOURCE", isCat: false))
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
        if let xt = xtream {
            Task {
                let list = await xt.epg(streamId: ch.id)
                DispatchQueue.main.async {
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
                    self.epgCache[ch.id] = list
                    self.objectWillChange.send()
                }
            }
        }
    }

    // MARK: - Grille VOD / Séries

    func openGrid(section: String, catId: String, title: String) {
        gridSection = section
        gridTitle = title
        gridItems = []
        gridTotal = 0
        detail = nil
        go(.grid(section: section, catId: catId, title: title))
        loadGrid(section: section, catId: catId)
    }

    func loadGrid(section: String, catId: String) {
        if isDemo {
            let all = section == "vod" ? DemoData.vodItems : DemoData.seriesItems
            gridItems = filterDemo(all, section: section, catId: catId)
            gridTotal = gridItems.count
            detail = gridItems.first
            return
        }
        if let xt = xtream {
            Task {
                var items: [CatalogItem]
                if section == "vod" { items = await xt.vodList(catId: catId) }
                else { items = await xt.seriesList(catId: catId) }
                if catId == "fav" {
                    let favs = section == "vod" ? self.favVOD : self.favSeries
                    items = items.filter { favs.contains($0.id) }
                }
                DispatchQueue.main.async {
                    self.gridItems = items
                    self.gridTotal = items.count
                    self.detail = items.first
                }
            }
            return
        }
        if let st = stalker {
            Task {
                if let r = try? await st.list(section: section, catId: catId, page: 0) {
                    DispatchQueue.main.async {
                        self.gridItems = r.items
                        self.gridTotal = r.total
                        self.detail = r.items.first
                    }
                }
            }
        }
    }

    private func filterDemo(_ all: [CatalogItem], section: String, catId: String) -> [CatalogItem] {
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

    func selectItem(_ item: CatalogItem) {
        detail = item
        guard !isDemo, let st = stalker else { return }
        let section = gridSection
        Task {
            let d = await st.info(section: section, item: item)
            DispatchQueue.main.async {
                if self.detail?.id == item.id { self.detail = d }
            }
        }
    }

    // MARK: - Séries

    func openEpisodes(_ item: CatalogItem) {
        episodesItem = item
        go(.episodes(itemId: item.id))
        if !isDemo, let st = stalker {
            Task {
                let d = await st.info(section: "series", item: item)
                DispatchQueue.main.async {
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
        if isDemo {
            let all = section == "vod" ? DemoData.vodItems : DemoData.seriesItems
            searchResults = all.filter { $0.name.lowercased().contains(q) }
            return
        }
        let loaded = gridItems.filter { $0.name.lowercased().contains(q) }
        searchResults = loaded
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
        let sub: String
        if let c = cur {
            sub = epgClock(c.start) + " · " + c.title
        } else {
            sub = ""
        }
        let item = CatalogItem(id: ch.id, name: ch.name, cmd: ch.cmd)
        Task {
            let url = await resolveLink(section: "tv", item: item)
            DispatchQueue.main.async {
                self.player = PlayItem(title: ch.name, subtitle: sub, url: url, isLive: true)
            }
        }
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
