import Foundation
import SwiftUI

enum Route: Equatable {
    case home
    case tv(catId: String, title: String)
    case grid(section: String, catId: String, title: String)
    case episodes(itemId: String)
    case info(view: String)
    case sourceForm(id: String)
    case sourcesOptions
    case sourceMenu(id: String)
    case portals
    case favGenres
    case deleteGenres
    case settings
    case backup
    case recherche
}

struct HomeRow: Identifiable, Hashable {
    let id: String
    let title: String
    let isCat: Bool
    var value: String = ""
}

final class AppModel: ObservableObject {

    // Navigation
    @Published var route: Route = .home
    private var history: [Route] = []

    // Onglet actif de l'accueil : live, vod, series, sources, reglages
    @Published var section: String = "live"

    // Catalogue (rempli entièrement au chargement de la source)
    @Published var tvGenres: [Genre] = [] { didSet { invalidateBouquetCaches() } }
    @Published var vodGenres: [Genre] = [] { didSet { invalidateBouquetCaches() } }
    @Published var seriesGenres: [Genre] = [] { didSet { invalidateBouquetCaches() } }
    @Published var channels: [TVChannel] = [] {
        didSet {
            invalidateChannelCaches()
            repriseDerniereChaineApresChargement()
        }
    }
    @Published var vodAll: [CatalogItem] = []
    @Published var seriesAll: [CatalogItem] = []

    // Réglages
    @Published var settings: AppSettings = AppSettings()

    // Grille courante
    @Published var gridItems: [CatalogItem] = []
    @Published var gridTotal: Int = 0
    @Published var gridTitle: String = ""
    @Published var gridSection: String = "vod"
    @Published var detail: CatalogItem? = nil
    @Published var episodesItem: CatalogItem? = nil
    @Published var searchResults: [CatalogItem] = []
    /// Saisons/épisodes déjà chargés par série : rouvrir une série est instantané.
    private var seriesMemo: [String: CatalogItem] = [:]

    // Lecture
    @Published var player: PlayItem? = nil

    // Favoris
    @Published var favTV: Set<String> = []
    @Published var favVOD: Set<String> = []
    @Published var favSeries: Set<String> = []
    @Published var favCats: Set<String> = []
    /// Éléments complets des favoris films / séries (catalogue paginé,
    /// donc plus la liste entière en mémoire).
    @Published var favVODItems: [String: CatalogItem] = [:]
    @Published var favSeriesItems: [String: CatalogItem] = [:]

    // Sources
    @Published var sources: [Source] = []
    @Published var activeSourceId: String = ""
    @Published var connected: Bool = true
    @Published var connectMessage: String = "Démo"
    @Published var loading: Bool = false
    @Published var loadProgress: Double = 0
    @Published var loadStatus: String = ""

    /// Accès thread-safe aux clients : le lecteur et le préchargement les
    /// utilisent depuis des tâches de fond pendant qu'un changement de source
    /// peut les remplacer sur le fil principal. Sans verrou, Swift déclenche
    /// « Simultaneous accesses » et l'application plante.
    private let clientsLock = NSLock()
    private var _stalker: StalkerClient?
    private var _xtream: XtreamClient?
    private var _m3u: M3uClient?
    private var _demoActif = true
    private var stalker: StalkerClient? {
        get { clientsLock.lock(); defer { clientsLock.unlock() }; return _stalker }
        set { clientsLock.lock(); _stalker = newValue; clientsLock.unlock() }
    }
    private var xtream: XtreamClient? {
        get { clientsLock.lock(); defer { clientsLock.unlock() }; return _xtream }
        set { clientsLock.lock(); _xtream = newValue; clientsLock.unlock() }
    }
    private var m3u: M3uClient? {
        get { clientsLock.lock(); defer { clientsLock.unlock() }; return _m3u }
        set { clientsLock.lock(); _m3u = newValue; clientsLock.unlock() }
    }
    private var demoActif: Bool {
        get { clientsLock.lock(); defer { clientsLock.unlock() }; return _demoActif }
        set { clientsLock.lock(); _demoActif = newValue; clientsLock.unlock() }
    }
    private var epgCache: [String: [EPGProgram]] = [:]
    private var epgPending = Set<String>()
    private var epgLastFetch: [String: Date] = [:]
    private var epgAttempts: [String: Int] = [:]

    /// Vérifie si l'EPG est en cache et récent (max 15 min)
    func isEPGCached(ch: TVChannel, maxAge: TimeInterval = 900) -> Bool {
        let now = Date().timeIntervalSince1970
        if let last = epgLastFetch[ch.id], now - last.timeIntervalSince1970 < maxAge,
           let cached = epgCache[ch.id], !cached.isEmpty {
            return true
        }
        return false
    }
    private var epgRetryTasks: [String: DispatchWorkItem] = [:]
    private let tokenLock = NSLock()
    private var _loadToken = UUID()
    private var loadToken: UUID {
        get { tokenLock.lock(); defer { tokenLock.unlock() }; return _loadToken }
        set { tokenLock.lock(); _loadToken = newValue; tokenLock.unlock() }
    }
    private var loadTask: Task<Void, Never>?
    private var silentRefresh = false
    private var cachePresentAtStart = false
    private var cacheWorkItem: DispatchWorkItem?

    // Index et mémoires pour une navigation instantanée
    private var channelsIndex: [String: [TVChannel]] = [:]
    private var catChannelsMemo: [String: [TVChannel]] = [:]
    private var streamCache: [String: (stream: ResolvedStream, at: Date)] = [:]
    private let cacheLock = NSLock()

    // Reprise de lecture (VOD / épisodes) — publiée pour que les écrans
    // (affiches, fiches, épisodes) montrent la progression dès qu'elle change.
    @Published private var resumeMap: [String: Double] = [:]
    /// « Continuer à regarder » : films et épisodes commencés, du plus récent
    /// au plus ancien.
    @Published var reprises: [Reprise] = []

    // Recherche globale (accueil) : un seul champ pour chaînes, films, séries.
    @Published var rechercheChaines: [CatalogItem] = []
    @Published var rechercheVod: [CatalogItem] = []
    @Published var rechercheSeries: [CatalogItem] = []
    private var rechercheToken = UUID()

    static let sections = ["live", "vod", "series"]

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
        loadSettings()
        loadSources()
        loadFavorites()
        loadResume()
        loadReprises()
        loadCatPrefs()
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

    // MARK: - Réglages

    func loadSettings() {
        if let data = UserDefaults.standard.data(forKey: "app.settings"),
           let s = try? JSONDecoder().decode(AppSettings.self, from: data) {
            settings = s
        }
        // Passage au filtre « France + monde arabe » activé par défaut
        // (une seule fois : Nassim peut ensuite remettre TOUS dans Réglages).
        let d = UserDefaults.standard
        if !d.bool(forKey: "app.paysFiltreV2") {
            settings.countryFilter = "fr_ar"
            d.set(true, forKey: "app.paysFiltreV2")
            saveSettings()
        }
    }

    func saveSettings() {
        if let data = try? JSONEncoder().encode(settings) {
            UserDefaults.standard.set(data, forKey: "app.settings")
        }
        invalidateChannelCaches()
        invalidateBouquetCaches()
    }

    /// Change la valeur d'un réglage (OK sur une ligne de l'onglet RÉGLAGES).
    func cycleSetting(_ id: String) {
        switch id {
        case "reg_audio": settings.audioLanguage = AppSettings.next(AppSettings.audioChoices, settings.audioLanguage)
        case "reg_sub": settings.subtitles = AppSettings.next(AppSettings.subtitleChoices, settings.subtitles)
        case "reg_aspect": settings.aspect = AppSettings.next(AppSettings.aspectChoices, settings.aspect)
        case "reg_picture": settings.picture = AppSettings.next(AppSettings.pictureChoices, settings.picture)
        case "reg_buffer": settings.buffer = AppSettings.next(AppSettings.bufferChoices, settings.buffer)
        case "reg_hwdec": settings.hardwareDecode.toggle()
        case "reg_adult": settings.adultFilter.toggle()
        case "reg_osd":
            settings.osdHide = settings.osdHide == 3 ? 5 : (settings.osdHide == 5 ? 7 : 3)
        case "reg_clock": settings.clockShow.toggle()
        case "reg_pays":
            settings.countryFilter = AppSettings.next(AppSettings.countryChoices, settings.countryFilter)
        default: break
        }
        saveSettings()
    }

    func resetSettings() {
        settings = AppSettings()
        saveSettings()
    }

    // MARK: - Catégories : nettoyage et filtre anti-adult

    /// Supprime les doublons (même id ou même titre) et les genres « ALL »
    /// renvoyés par le portail : l'application n'affiche qu'un seul ALL.
    static func cleanGenres(_ list: [Genre]) -> [Genre] {
        var ids = Set<String>()
        var titles = Set<String>()
        var out: [Genre] = []
        for g in list {
            let t = g.title.trimmingCharacters(in: .whitespacesAndNewlines)
            if t.isEmpty { continue }
            let norm = t.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "fr_FR"))
            if norm == "all" || norm == "tous" || norm == "tout" || norm == "toutes" || norm == "*" { continue }
            if ids.contains(g.id) || titles.contains(norm) { continue }
            ids.insert(g.id)
            titles.insert(norm)
            out.append(Genre(id: g.id, title: t))
        }
        return out
    }

    static let adultWords = ["adult", "xxx", "porn", "eroti", "18+", "x-rated", "for adults", "sexy", "hot girls"]

    static func isAdultText(_ s: String) -> Bool {
        let n = s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "fr_FR"))
        return adultWords.contains { n.contains($0) }
    }

    private func isAdultGenreId(_ id: String) -> Bool {
        let all = tvGenres + vodGenres + seriesGenres
        if let g = all.first(where: { $0.id == id }) { return AppModel.isAdultText(g.title) }
        return false
    }

    private func isAdultChannel(_ c: TVChannel) -> Bool {
        if AppModel.isAdultText(c.name) { return true }
        return isAdultGenreId(c.genreId)
    }

    private func isAdultItem(_ it: CatalogItem) -> Bool {
        if it.badges.contains("ADULT") { return true }
        if AppModel.isAdultText(it.age) { return true }
        if AppModel.isAdultText(it.name) { return true }
        if it.genres.contains(where: { AppModel.isAdultText($0) }) { return true }
        return isAdultGenreId(it.provider)
    }

    private func visibleGenres(_ list: [Genre]) -> [Genre] {
        if settings.adultFilter { return list.filter { !AppModel.isAdultText($0.title) } }
        return list
    }

    // MARK: - Index des chaînes (navigation instantanée)

    private func invalidateChannelCaches() {
        var map: [String: [TVChannel]] = [:]
        for ch in channels { map[ch.genreId, default: []].append(ch) }
        channelsIndex = map
        catChannelsMemo = [:]
        invalidateBouquetCaches()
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
        demoActif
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
        // Au lancement : catalogue en cache uniquement, sans barre de chargement
        // ni appel au portail. Le portail n'est lu qu'à l'ajout, l'activation
        // ou la resynchronisation.
        setupSource(refresh: false)
    }

    func saveSources() {
        if let data = try? JSONEncoder().encode(sources) {
            UserDefaults.standard.set(data, forKey: "sources")
        }
    }

    func activateSource(_ s: Source) {
        if s.id == activeSourceId && !loading && connected && (!channels.isEmpty || !vodAll.isEmpty || !seriesAll.isEmpty) { return }
        activeSourceId = s.id
        UserDefaults.standard.set(s.id, forKey: "activeSource")
        setupSource(refresh: true)
    }

    func addSource(_ s: Source) {
        sources.append(s)
        saveSources()
        activeSourceId = s.id
        UserDefaults.standard.set(s.id, forKey: "activeSource")
        setupSource(refresh: true)
    }

    func updateSource(_ s: Source) {
        guard let i = sources.firstIndex(where: { $0.id == s.id }) else { return }
        sources[i] = s
        saveSources()
        if s.id == activeSourceId {
            CatalogCache.remove(sourceId: s.id)
            setupSource(refresh: true)
        }
    }

    func deleteActiveSource() {
        guard sources.count > 1, let cur = currentSource else { return }
        sources.removeAll { $0.id == cur.id }
        activeSourceId = sources[0].id
        UserDefaults.standard.set(activeSourceId, forKey: "activeSource")
        saveSources()
        setupSource(refresh: false)
    }

    func deleteSource(_ id: String) {
        guard sources.count > 1 else { return }
        sources.removeAll { $0.id == id }
        if activeSourceId == id {
            activeSourceId = sources[0].id
            UserDefaults.standard.set(activeSourceId, forKey: "activeSource")
            saveSources()
            setupSource(refresh: false)
        } else {
            saveSources()
        }
    }

    /// Resynchronisation demandée : on efface le cache de la source et on
    /// reconstruit tout le catalogue depuis le portail.
    func resyncSource() {
        let src = currentSource
        if let s = src { CatalogCache.remove(sourceId: s.id) }
        setupSource(refresh: true)
    }

    /// Resynchronise une source précise : elle devient la source active puis
    /// tout son catalogue est rechargé depuis le portail.
    func resyncSource(_ id: String) {
        guard sources.contains(where: { $0.id == id }) else { return }
        if activeSourceId != id {
            activeSourceId = id
            UserDefaults.standard.set(id, forKey: "activeSource")
        }
        CatalogCache.remove(sourceId: id)
        setupSource(refresh: true)
    }

    /// Déplace une source dans la liste (haut / bas).
    func moveSource(_ id: String, by delta: Int) {
        guard let i = sources.firstIndex(where: { $0.id == id }) else { return }
        let j = i + delta
        guard j >= 0, j < sources.count else { return }
        sources.swapAt(i, j)
        saveSources()
    }

    // MARK: - Sauvegarde / restauration des portails (BACKUP)

    @Published var backupMessage: String = ""

    private var backupFile: URL? {
        let fm = FileManager.default
        let base = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fm.urls(for: .documentDirectory, in: .userDomainMask).first
        guard let dir = base else { return nil }
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("portails-sauvegarde.json")
    }

    func backupPortals() {
        guard !sources.isEmpty, let url = backupFile else {
            backupMessage = "Aucun portail à sauvegarder."
            return
        }
        let pack = PortalBackup(savedAt: Date().timeIntervalSince1970,
                                sources: sources, active: activeSourceId)
        if let data = try? JSONEncoder().encode(pack) {
            do {
                try data.write(to: url, options: .atomic)
                let f = DateFormatter()
                f.dateFormat = "dd/MM HH:mm"
                backupMessage = "Sauvegarde faite : \(sources.count) portail(s) — " + f.string(from: Date())
            } catch {
                backupMessage = "Sauvegarde impossible."
            }
        } else {
            backupMessage = "Sauvegarde impossible."
        }
    }

    func restorePortals() {
        guard let url = backupFile, let data = try? Data(contentsOf: url),
              let pack = try? JSONDecoder().decode(PortalBackup.self, from: data),
              !pack.sources.isEmpty else {
            backupMessage = "Aucune sauvegarde à restaurer."
            return
        }
        sources = pack.sources
        if pack.sources.contains(where: { $0.id == pack.active }) {
            activeSourceId = pack.active
        } else {
            activeSourceId = pack.sources[0].id
        }
        UserDefaults.standard.set(activeSourceId, forKey: "activeSource")
        saveSources()
        setupSource(refresh: true)
        backupMessage = "Restauration faite : \(sources.count) portail(s)."
    }

    /// Vide les données de la source précédente puis charge la nouvelle.
    /// - refresh == false (lancement) : on se contente du cache disque, sans
    ///   barre de chargement ni appel réseau (repli réseau seulement si aucun cache).
    /// - refresh == true (ajout / activation / resynchronisation) : on affiche
    ///   le cache s'il existe, puis on recharge tout depuis le portail avec la
    ///   barre de progression.
    func setupSource(refresh: Bool = true) {
        loadTask?.cancel()
        let token = UUID()
        loadToken = token

        stalker = nil
        xtream = nil
        m3u = nil
        demoActif = (currentSource?.kind ?? .demo) == .demo
        epgCache = [:]
        epgPending = []
        epgAttempts = [:]
        for (_, w) in epgRetryTasks { w.cancel() }
        epgRetryTasks = [:]
        cacheLock.lock()
        streamCache = [:]
        cacheLock.unlock()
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
        seriesMemo = [:]
        searchResults = []
        connected = true
        connectMessage = ""
        loading = false
        loadProgress = 0
        loadStatus = ""

        guard let src = currentSource else {
            return
        }

        if src.kind == .demo {
            loading = false
            loadProgress = 1
            loadStatus = ""
            connected = true
            connectMessage = "Démo"
            tvGenres = AppModel.cleanGenres(DemoData.tvGenres)
            vodGenres = AppModel.cleanGenres(DemoData.vodCats)
            seriesGenres = AppModel.cleanGenres(DemoData.seriesCats)
            channels = AppModel.withNow(DemoData.channels())
            vodAll = DemoData.vodItems
            seriesAll = DemoData.seriesItems
            return
        }

        let hasCache = CatalogCache.hasCache(sourceId: src.id)
        cachePresentAtStart = hasCache
        // Au lancement avec un cache déjà là : rien de visible, mise à jour
        // silencieuse en arrière-plan. Barre de chargement seulement à
        // l'ajout, l'activation ou la resynchronisation.
        silentRefresh = !refresh && hasCache

        if silentRefresh {
            loading = false
            loadProgress = 1
            loadStatus = ""
        } else {
            loading = true
            loadProgress = 0.02
            loadStatus = hasCache ? "Catalogue en cache — mise à jour…" : "Chargement du catalogue…"
        }

        if hasCache {
            // Stalker : les films et séries ne sont plus téléchargés ni gardés
            // en bloc (ils viennent page par page à l'ouverture d'une
            // catégorie). Le cache ne contient donc que le direct et les
            // catégories : relance quasi instantanée.
            let pagine = src.kind == .stalker
            CatalogCache.loadAsync(sourceId: src.id) { [weak self] snap in
                guard let self else { return }
                guard self.loadToken == token else { return }
                guard let snap = snap else { return }
                if self.channels.isEmpty {
                    self.tvGenres = AppModel.cleanGenres(snap.tvGenres)
                    self.channels = snap.channels
                }
                if self.vodGenres.isEmpty {
                    self.vodGenres = AppModel.cleanGenres(snap.vodGenres)
                    if !pagine, self.vodAll.isEmpty { self.vodAll = snap.vodAll }
                }
                if self.seriesGenres.isEmpty {
                    self.seriesGenres = AppModel.cleanGenres(snap.seriesGenres)
                    if !pagine, self.seriesAll.isEmpty { self.seriesAll = snap.seriesAll }
                }
                self.connected = true
                if self.connectMessage.isEmpty { self.connectMessage = src.name }
                if self.loading && !self.silentRefresh {
                    self.loadStatus = "Catalogue en cache — mise à jour en cours…"
                }
            }
        }

        // Les clients sont créés même au lancement sans réseau : la lecture
        // (résolution du lien), l'EPG et les infos restent disponibles depuis
        // le cache instantanément.
        switch src.kind {
        case .stalker:
            stalker = StalkerClient(source: src)
        case .xtream:
            xtream = XtreamClient(source: src)
        default:
            if let xt = XtreamClient.fromPlaylistURL(src.url) {
                xtream = xt
            } else {
                m3u = M3uClient(urlString: src.url)
            }
        }

        // Rafraîchissement réseau systématique : visible (barre) seulement lors
        // d'une activation/resynchronisation, sinon silencieux en arrière-plan.
        switch src.kind {
        case .stalker:
            startStalkerLoad(src, token)
        case .xtream:
            startXtreamLoad(XtreamClient(source: src), src: src, token: token)
        default:
            if let xt = XtreamClient.fromPlaylistURL(src.url) {
                startXtreamLoad(xt, src: src, token: token)
            } else {
                startM3uLoad(src, token)
            }
        }
    }

    /// Sauvegarde différée pendant un import progressif (au plus une fois
    /// toutes les 1,5 s) pour ne pas saturer l'écriture disque.
    private func scheduleCachePersist(_ src: Source, _ token: UUID) {
        cacheWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            DispatchQueue.main.async {
                guard let self, self.loadToken == token else { return }
                self.persistCache(src)
            }
        }
        cacheWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5, execute: work)
    }

    /// Enregistre tout de suite ce qui est déjà chargé (même partiellement) :
    /// si l'app est relancée en plein import, elle repart de cette base.
    private func persistCache(_ src: Source) {
        CatalogCache.save(sourceId: src.id, snapshot: CatalogSnapshot(
            savedAt: Date().timeIntervalSince1970,
            tvGenres: tvGenres,
            vodGenres: vodGenres,
            seriesGenres: seriesGenres,
            channels: channels,
            vodAll: vodAll,
            seriesAll: seriesAll))
    }

    private func applyProgress(_ token: UUID, _ status: String, _ progress: Double) {
        DispatchQueue.main.async {
            guard self.loadToken == token else { return }
            guard !self.silentRefresh else { return }
            self.loadStatus = status
            self.loadProgress = progress
        }
    }

    private func finishLoad(_ token: UUID, src: Source) {
        DispatchQueue.main.async {
            guard self.loadToken == token else { return }
            let silent = self.silentRefresh
            self.loading = false
            self.loadProgress = 1
            self.connected = true
            self.connectMessage = src.name
            if silent {
                self.loadStatus = ""
            } else if src.kind == .stalker {
                self.loadStatus = "Source prête — LIVE \(self.channels.count) chaînes"
            } else {
                self.loadStatus = "Source prête — LIVE \(self.channels.count) · VOD \(self.vodAll.count) · SERIE \(self.seriesAll.count)"
            }
            self.persistCache(src)
        }
    }

    private func failLoad(_ token: UUID, _ error: Error) {
        DispatchQueue.main.async {
            guard self.loadToken == token else { return }
            self.loading = false
            let hasData = !self.channels.isEmpty || !self.vodAll.isEmpty || !self.seriesAll.isEmpty
            if self.silentRefresh {
                self.loadStatus = ""
                if !hasData {
                    self.connected = false
                    self.connectMessage = error.localizedDescription
                }
                return
            }
            if hasData {
                self.loadStatus = "Mise à jour impossible — catalogue en cache affiché"
            } else {
                self.connected = false
                self.connectMessage = error.localizedDescription
                self.loadStatus = "Échec : " + error.localizedDescription
            }
        }
    }

    private func applyGenres(_ token: UUID, tv: [Genre], vod: [Genre], series: [Genre]) {
        DispatchQueue.main.async {
            guard self.loadToken == token else { return }
            if !tv.isEmpty || self.tvGenres.isEmpty { self.tvGenres = AppModel.cleanGenres(tv) }
            if !vod.isEmpty || self.vodGenres.isEmpty { self.vodGenres = AppModel.cleanGenres(vod) }
            if !series.isEmpty || self.seriesGenres.isEmpty { self.seriesGenres = AppModel.cleanGenres(series) }
            if !self.silentRefresh {
                self.loadProgress = max(self.loadProgress, 0.12)
                self.loadStatus = "Catégories : \(tv.count) LIVE · \(vod.count) VOD · \(series.count) SERIE"
            }
        }
    }

    // MARK: - Chargement Stalker (parallèle)

    private func startStalkerLoad(_ src: Source, _ token: UUID) {
        let c = StalkerClient(source: src)
        stalker = c
        loadTask = Task { [weak self] in
            guard let self else { return }
            do {
                let name = try await c.sharedConnect()
                guard self.loadToken == token else { return }
                DispatchQueue.main.async {
                    guard self.loadToken == token else { return }
                    self.connected = true
                    self.connectMessage = name
                }
                self.applyProgress(token, "Genres et LIVE…", 0.06)

                // Genres et chaînes partent ensemble : le direct arrive aussi
                // vite que le plus long des deux appels au lieu de la somme.
                async let gTV = c.genres("tv")
                async let gVOD = c.genres("vod")
                async let gSER = c.genres("series")
                async let chsTask = c.loadChannels(tvGenres: [])
                let (tvG, vodG, serG, chs) = await (gTV, gVOD, gSER, chsTask)
                guard self.loadToken == token else { return }
                self.applyGenres(token, tv: tvG, vod: vodG, series: serG)

                // Synchronisation instantanée, comme STBEmu / Haizer : le
                // direct arrive en UN appel (`get_all_channels`) et il est
                // gardé en cache. Les films et séries ne sont plus parcourus
                // ici : le portail les rend page par page quand on ouvre une
                // catégorie (27 000 films = près de 2 000 pages, des heures
                // d'import et un portail saturé).
                self.applyProgress(token, "LIVE…", 0.30)
                DispatchQueue.main.async {
                    guard self.loadToken == token else { return }
                    if !chs.isEmpty || self.channels.isEmpty { self.channels = chs }
                    if !self.silentRefresh {
                        self.loadProgress = max(self.loadProgress, 0.90)
                        self.loadStatus = "LIVE — \(self.channels.count) chaînes"
                    }
                    self.persistCache(src)
                }
                guard self.loadToken == token else { return }
                self.finishLoad(token, src: src)
            } catch {
                self.failLoad(token, error)
            }
        }
    }

    private func startXtreamLoad(_ c: XtreamClient, src: Source, token: UUID) {
        if xtream == nil { xtream = c }
        loadTask = Task { [weak self] in
            guard let self else { return }
            self.applyProgress(token, "Connexion à la source…", 0.06)

            // Catégories, LIVE, VOD et séries partent tous ensemble : l'import
            // dure le temps de la requête la plus lente, pas de leur somme.
            enum Piece {
                case genres(tv: [Genre], vod: [Genre], ser: [Genre])
                case live([TVChannel])
                case vod([CatalogItem])
                case series([CatalogItem])
            }
            await withTaskGroup(of: Piece.self) { group in
                group.addTask {
                    async let gTV = (try? await c.liveCategories()) ?? []
                    async let gVOD = (try? await c.vodCategories()) ?? []
                    async let gSER = (try? await c.seriesCategories()) ?? []
                    let tv = await gTV, vod = await gVOD, ser = await gSER
                    return .genres(tv: tv, vod: vod, ser: ser)
                }
                group.addTask { .live((try? await c.liveStreams()) ?? []) }
                group.addTask { .vod(await c.vodList()) }
                group.addTask { .series(await c.seriesList()) }
                for await piece in group {
                    if self.loadToken != token { group.cancelAll(); return }
                    switch piece {
                    case .genres(let tv, let vod, let ser):
                        self.applyGenres(token, tv: tv, vod: vod, series: ser)
                        self.applyProgress(token, "LIVE, VOD et séries en cours…", 0.14)
                    case .live(let chs):
                        DispatchQueue.main.async {
                            guard self.loadToken == token else { return }
                            if !chs.isEmpty || self.channels.isEmpty { self.channels = chs }
                            if !self.silentRefresh {
                                self.loadProgress = max(self.loadProgress, 0.38)
                                self.loadStatus = "LIVE — \(self.channels.count) chaînes"
                            }
                            self.persistCache(src)
                        }
                    case .vod(let vods):
                        DispatchQueue.main.async {
                            guard self.loadToken == token else { return }
                            if !vods.isEmpty || self.vodAll.isEmpty { self.vodAll = vods }
                            if !self.silentRefresh {
                                self.loadProgress = max(self.loadProgress, 0.70)
                                self.loadStatus = "VOD — \(self.vodAll.count) films"
                            }
                            self.persistCache(src)
                        }
                    case .series(let sers):
                        DispatchQueue.main.async {
                            guard self.loadToken == token else { return }
                            if !sers.isEmpty || self.seriesAll.isEmpty { self.seriesAll = sers }
                            if !self.silentRefresh {
                                self.loadProgress = max(self.loadProgress, 0.92)
                                self.loadStatus = "SERIE — \(self.seriesAll.count) séries"
                            }
                            self.persistCache(src)
                        }
                    }
                }
            }
            guard self.loadToken == token else { return }
            self.finishLoad(token, src: src)
        }
    }

    private func startM3uLoad(_ src: Source, _ token: UUID) {
        let c = M3uClient(urlString: src.url)
        m3u = c
        loadTask = Task { [weak self] in
            guard let self else { return }
            self.applyProgress(token, "Téléchargement de la playlist…", 0.08)
            do {
                var dernierEnvoi = Date.distantPast
                let content = try await c.load(progress: { partiel, fraction in
                    let maintenant = Date()
                    let fini = fraction >= 1
                    guard fini || maintenant.timeIntervalSince(dernierEnvoi) > 0.2 else { return }
                    dernierEnvoi = maintenant
                    DispatchQueue.main.async {
                        guard self.loadToken == token else { return }
                        if !partiel.channels.isEmpty { self.channels = partiel.channels }
                        if !partiel.vod.isEmpty { self.vodAll = partiel.vod }
                        self.tvGenres = AppModel.cleanGenres(partiel.genres)
                        self.vodGenres = AppModel.cleanGenres(partiel.vodGenres)
                        if !self.silentRefresh {
                            self.loadProgress = max(self.loadProgress, 0.08 + 0.86 * max(0, min(1, fraction)))
                            self.loadStatus = "LIVE \(partiel.channels.count) · VOD \(partiel.vod.count)"
                        }
                    }
                })
                guard self.loadToken == token else { return }
                DispatchQueue.main.async {
                    guard self.loadToken == token else { return }
                    self.channels = content.channels
                    self.tvGenres = AppModel.cleanGenres(content.genres)
                    self.vodAll = content.vod
                    self.vodGenres = AppModel.cleanGenres(content.vodGenres)
                    self.seriesAll = []
                    self.seriesGenres = []
                    self.persistCache(src)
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
        let brutes = d.stringArray(forKey: "fav.cats") ?? []
        // Anciennes clés « tv:… » ramenées sur « live:… » (même section).
        favCats = Set(brutes.map { $0.hasPrefix("tv:") ? "live:" + $0.dropFirst(3) : $0 })
        if let data = d.data(forKey: "fav.vod.items"),
           let map = try? JSONDecoder().decode([String: CatalogItem].self, from: data) {
            favVODItems = map
        }
        if let data = d.data(forKey: "fav.series.items"),
           let map = try? JSONDecoder().decode([String: CatalogItem].self, from: data) {
            favSeriesItems = map
        }
    }

    func saveFavorites() {
        let d = UserDefaults.standard
        d.set(Array(favTV), forKey: "fav.tv")
        d.set(Array(favVOD), forKey: "fav.vod")
        d.set(Array(favSeries), forKey: "fav.series")
        d.set(Array(favCats), forKey: "fav.cats")
        if let data = try? JSONEncoder().encode(favVODItems) { d.set(data, forKey: "fav.vod.items") }
        if let data = try? JSONEncoder().encode(favSeriesItems) { d.set(data, forKey: "fav.series.items") }
    }

    /// Favori d'un film / d'une série : on garde l'élément complet, car le
    /// catalogue films/séries n'est plus téléchargé en entier (paginé).
    func toggleFavItem(_ section: String, _ item: CatalogItem) {
        if section == "vod" {
            if favVOD.contains(item.id) {
                favVOD.remove(item.id)
                favVODItems[item.id] = nil
            } else {
                favVOD.insert(item.id)
                favVODItems[item.id] = item
            }
        } else {
            if favSeries.contains(item.id) {
                favSeries.remove(item.id)
                favSeriesItems[item.id] = nil
            } else {
                favSeries.insert(item.id)
                favSeriesItems[item.id] = item
            }
        }
        saveFavorites()
    }

    // MARK: - Catégories : ordre personnalisé et catégories masquées

    /// Clés "live:<id>", "vod:<id>", "series:<id>" des catégories masquées.
    @Published var catHidden: Set<String> = []
    /// Ordre choisi par catégorie (section -> liste d'ids).
    @Published var catOrder: [String: [String]] = [:]

    private func loadCatPrefs() {
        let d = UserDefaults.standard
        catHidden = Set(d.stringArray(forKey: "cats.hidden") ?? [])
        if let data = d.data(forKey: "cats.order"),
           let map = try? JSONDecoder().decode([String: [String]].self, from: data) {
            catOrder = map
        }
        // Le filtre « favoris uniquement » n'est plus conservé au redémarrage
        // (un appui accidentel sur FAVORITE vidait l'accueil).
        favFilterActive = false
        d.removeObject(forKey: "fav.filter")
    }

    private func saveCatPrefs() {
        let d = UserDefaults.standard
        d.set(Array(catHidden), forKey: "cats.hidden")
        if let data = try? JSONEncoder().encode(catOrder) { d.set(data, forKey: "cats.order") }
        invalidateBouquetCaches()
    }

    /// Normalise un titre de bouquet pour la comparaison : minuscules, sans
    /// accents, sans diacritiques arabes, tatweel ni variantes de lettres.
    static func normaliserTitre(_ titre: String) -> String {
        var t = titre.lowercased().folding(options: [.diacriticInsensitive], locale: Locale(identifier: "fr_FR"))
        for c in ["\u{0640}", "\u{064B}", "\u{064C}", "\u{064D}", "\u{064E}", "\u{064F}", "\u{0650}", "\u{0651}", "\u{0652}", "\u{0670}"] {
            t = t.replacingOccurrences(of: c, with: "")
        }
        for (a, b) in [("أ", "ا"), ("إ", "ا"), ("آ", "ا"), ("ى", "ي"), ("ئ", "ي"), ("ؤ", "و"), ("ة", "ه")] {
            t = t.replacingOccurrences(of: a, with: b)
        }
        return t
    }

    /// Filtre pays : délègue à CountryFilter (le filtre de Haizer, 2.51,
    /// mots entiers, exclusion prioritaire, non reconnu masqué, mémoïsé).
    /// TOUS ne filtre rien.
    func paysAutorise(_ titre: String) -> Bool {
        guard settings.countryFilter != "all" else { return true }
        switch CountryFilter.verdict(titre) {
        case .garde: return true
        case .ecarte, .inconnu: return false
        }
    }

    // MARK: - Cache des catégories filtrées (évite de recalculer à chaque rendu)
    private var memoAllCatGenres: [String: [Genre]] = [:]
    private var memoVisibleCatGenres: [String: [Genre]] = [:]
    private var memoLiveRows: [HomeRow]? = nil

    private func invalidateBouquetCaches() {
        memoAllCatGenres = [:]
        memoVisibleCatGenres = [:]
        memoLiveRows = nil
        memoIdsAutorises = [:]
        catChannelsMemo = [:]
    }

    private var memoIdsAutorises: [String: Set<String>] = [:]

    /// Ids des catégories gardées par le filtre « pays » pour une section
    /// (sert à filtrer « ALL », favoris et la recherche).
    private func idsCategoriesAutorisees(_ section: String) -> Set<String> {
        let key = section == "tv" ? "live" : section
        if let cached = memoIdsAutorises[key] { return cached }
        let ids = Set(allCatGenres(key).map { $0.id })
        memoIdsAutorises[key] = ids
        return ids
    }

    /// Toutes les catégories d'une section (même masquées), dans l'ordre choisi.
    func allCatGenres(_ section: String) -> [Genre] {
        if let cached = memoAllCatGenres[section] { return cached }
        let key = section == "tv" ? "live" : section
        let brut = visibleGenres(genresFor(section))
        var list = brut.filter { paysAutorise($0.title) }
        // Garde-fou : le filtre pays ne peut jamais vider la liste.
        if list.isEmpty && !brut.isEmpty { list = brut }
        if let ordre = catOrder[key], !ordre.isEmpty, ordre.count > 0 {
            var valid = true
            for id in ordre where !list.map({ $0.id }).contains(id) { valid = false }
            if valid {
                var rang: [String: Int] = [:]
                for (i, id) in ordre.enumerated() { rang[id] = i }
                let indexed = list.enumerated().map { (idx: $0.offset, g: $0.element) }
                list = indexed.sorted { a, b in
                    let ra = rang[a.g.id] ?? (ordre.count + a.idx)
                    let rb = rang[b.g.id] ?? (ordre.count + b.idx)
                    return ra < rb
                }.map { $0.g }
            }
        }
        memoAllCatGenres[section] = list
        return list
    }

    /// Catégories affichées pour une section ("live", "vod", "series") :
    /// filtre anti-adult, catégories masquées retirées, ordre personnalisé,
    /// et filtre « favorites » quand il est activé depuis le menu de gauche.
    func visibleCatGenres(_ section: String) -> [Genre] {
        if let cached = memoVisibleCatGenres[section] { return cached }
        let key = section == "tv" ? "live" : section
        let base = allCatGenres(section)
        var list = base.filter { !catHidden.contains(key + ":" + $0.id) }
        // Garde-fou : des catégories supprimées ne peuvent pas tout masquer.
        if list.isEmpty && !base.isEmpty { list = base }
        if favFilterActive {
            let favs = list.filter { isFavCat(section, $0.id) }
            if !favs.isEmpty { list = favs }
        }
        memoVisibleCatGenres[section] = list
        return list
    }

    func isHiddenCategory(_ section: String, _ id: String) -> Bool {
        let key = section == "tv" ? "live" : section
        return catHidden.contains(key + ":" + id)
    }

    func toggleHiddenCategory(_ section: String, _ id: String) {
        let key = section == "tv" ? "live" : section
        let k = key + ":" + id
        if catHidden.contains(k) { catHidden.remove(k) } else { catHidden.insert(k) }
        saveCatPrefs()
    }

    /// Filtre « catégories favorites uniquement » (menu de gauche : FAVORITE).
    @Published var favFilterActive: Bool = false

    func toggleFavFilter() {
        if !favFilterActive {
            // On n'active que s'il existe au moins une catégorie favorite.
            var aUnFavori = false
            for sec in ["live", "vod", "series"] {
                let base = allCatGenres(sec)
                if base.contains(where: { isFavCat(sec, $0.id) }) { aUnFavori = true; break }
            }
            guard aUnFavori else { return }
        }
        favFilterActive.toggle()
        invalidateBouquetCaches()
    }

    /// Déplace une catégorie en tête (haut) ou en fin (bas) de sa section.
    func moveCategory(section: String, id: String, toTop: Bool) {
        let key = section == "tv" ? "live" : section
        var ordre = visibleCatGenres(section).map { $0.id }
        ordre.removeAll { $0 == id }
        if toTop { ordre.insert(id, at: 0) } else { ordre.append(id) }
        catOrder[key] = ordre
        saveCatPrefs()
    }

    /// Supprime (masque) une catégorie de sa section.
    func hideCategory(section: String, id: String) {
        let key = section == "tv" ? "live" : section
        catHidden.insert(key + ":" + id)
        saveCatPrefs()
    }

    /// Réaffiche toutes les catégories masquées (et efface l'ordre imposé).
    func unhideAllCategories() {
        catHidden.removeAll()
        catOrder.removeAll()
        saveCatPrefs()
    }

    /// Remet tous les filtres de catégories à zéro : catégories supprimées,
    /// ordre imposé, filtre favoris et filtre pays (TOUS).
    func toutReafficher() {
        catHidden.removeAll()
        catOrder.removeAll()
        saveCatPrefs()
        favFilterActive = false
        settings.countryFilter = "all"
        saveSettings()
    }

    /// Compteur affiché dans RÉGLAGES : catégories visibles / chargées.
    var diagnosticBouquets: String {
        let visibles = visibleCatGenres("live").count
        let total = genresFor("live").count
        return "\(visibles) / \(total)"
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
            catChannelsMemo = [:]
        case "vod":
            if favVOD.contains(id) { favVOD.remove(id) } else { favVOD.insert(id) }
        default:
            if favSeries.contains(id) { favSeries.remove(id) } else { favSeries.insert(id) }
        }
        saveFavorites()
    }

    private func favCatKey(_ section: String, _ id: String) -> String {
        (section == "tv" ? "live" : section) + ":" + id
    }

    func isFavCat(_ section: String, _ id: String) -> Bool {
        favCats.contains(favCatKey(section, id))
    }

    func toggleFavCat(_ section: String, _ id: String) {
        let key = favCatKey(section, id)
        if favCats.contains(key) { favCats.remove(key) } else { favCats.insert(key) }
        saveFavorites()
    }

    func clearFavorites() {
        favTV = []
        favVOD = []
        favSeries = []
        saveFavorites()
        catChannelsMemo = [:]
    }

    // MARK: - Accueil

    func homeRows() -> [HomeRow] {
        switch section {
        case "sources":
            var rows: [HomeRow] = sources.map { s in
                HomeRow(id: "src:" + s.id, title: s.name.isEmpty ? s.url : s.name, isCat: false)
            }
            rows.append(HomeRow(id: "add", title: "+ AJOUTER UNE SOURCE", isCat: false))
            rows.append(HomeRow(id: "options", title: "OPTIONS", isCat: false))
            return rows
        case "reglages":
            return [
                HomeRow(id: "reg_audio", title: "LANGUE AUDIO", isCat: false, value: settings.audioLabel),
                HomeRow(id: "reg_sub", title: "SOUS-TITRES", isCat: false, value: settings.subtitlesLabel),
                HomeRow(id: "reg_aspect", title: "FORMAT D'IMAGE", isCat: false, value: settings.aspectLabel),
                HomeRow(id: "reg_picture", title: "MODE IMAGE", isCat: false, value: settings.pictureLabel),
                HomeRow(id: "reg_buffer", title: "TAMPON / ANTI-FREEZE", isCat: false, value: settings.bufferLabel),
                HomeRow(id: "reg_hwdec", title: "DÉCODAGE MATÉRIEL", isCat: false, value: settings.hardwareLabel),
                HomeRow(id: "reg_adult", title: "FILTRE ANTI-ADULT", isCat: false, value: settings.adultLabel),
                HomeRow(id: "apropos", title: "À PROPOS", isCat: false),
                HomeRow(id: "support", title: "SUPPORT", isCat: false),
                HomeRow(id: "clear", title: "VIDER LES FAVORIS", isCat: false),
                HomeRow(id: "uncat", title: "RÉAFFICHER LES CATÉGORIES", isCat: false),
            ]
        case "live":
            return liveRows()
        default:
            var rows: [HomeRow] = []
            // « Continuer à regarder » : les films / épisodes commencés, en tête.
            for r in reprisesRecentes(section).prefix(3) {
                let reste = r.duree > 0 ? max(0, r.duree - r.position) : r.position
                let val = r.duree > 0 ? "reste " + texteTemps(reste) : texteTemps(r.position)
                rows.append(HomeRow(id: "reprise:" + r.key,
                                    title: "▶ " + r.titre + (r.detail.isEmpty ? "" : "  " + r.detail),
                                    isCat: false, value: val))
            }
            rows.append(HomeRow(id: "recherche", title: "RECHERCHE GLOBALE", isCat: false))
            rows.append(contentsOf: [
                HomeRow(id: "fav", title: "FAVORITE", isCat: false),
                HomeRow(id: "*", title: "ALL", isCat: false),
                HomeRow(id: "@today", title: "AJOUTÉS AUJOURD'HUI", isCat: false),
                HomeRow(id: "@yesterday", title: "AJOUTÉS HIER", isCat: false),
                HomeRow(id: "@week", title: "7 DERNIERS JOURS", isCat: false),
            ])
            for g in visibleCatGenres(section) {
                rows.append(HomeRow(id: g.id, title: g.title, isCat: true))
            }
            return rows
        }
    }

    func liveRows() -> [HomeRow] {
        if let cached = memoLiveRows { return cached }
        var rows: [HomeRow] = [
            HomeRow(id: "recherche", title: "RECHERCHE GLOBALE", isCat: false),
            HomeRow(id: "fav", title: "FAVORITE", isCat: false),
            HomeRow(id: "*", title: "ALL", isCat: false),
        ]
        if !Habitudes.shared.suggestions(max: 1).isEmpty {
            rows.append(HomeRow(id: "@habitudes", title: "EN CE MOMENT", isCat: false))
        }
        for g in visibleCatGenres("live") {
            rows.append(HomeRow(id: g.id, title: g.title, isCat: true))
        }
        memoLiveRows = rows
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
        if let cached = catChannelsMemo[catId] { return cached }
        var out: [TVChannel]
        if catId == "fav" || catId == "*" {
            let ids = idsCategoriesAutorisees("live")
            let base = catId == "fav" ? channels.filter { favTV.contains($0.id) } : channels
            out = (settings.countryFilter == "all" || ids.isEmpty) ? base : base.filter { ids.contains($0.genreId) }
        } else if catId == "@habitudes" {
            let ids = idsCategoriesAutorisees("live")
            let ordre = Dictionary(uniqueKeysWithValues: Habitudes.shared.suggestions(max: 10).enumerated().map { ($0.element, $0.offset) })
            out = channels.filter { ordre[$0.id] != nil }
            if settings.countryFilter != "all", !ids.isEmpty { out = out.filter { ids.contains($0.genreId) } }
            out.sort { (ordre[$0.id] ?? 0) < (ordre[$1.id] ?? 0) }
        } else {
            out = channelsIndex[catId] ?? []
        }
        if settings.adultFilter { out = out.filter { !isAdultChannel($0) } }
        catChannelsMemo[catId] = out
        return out
    }

    func epgFor(_ ch: TVChannel) -> [EPGProgram] {
        if isDemo { return DemoData.epg(for: ch) }
        if let cached = epgCache[ch.id], !cached.isEmpty { return cached }
        if let n = ch.epgNow { return [n] }
        return []
    }

    func loadEpgIfNeeded(_ ch: TVChannel) {
        if isDemo { return }
        if let cached = epgCache[ch.id], !cached.isEmpty { return }
        if epgPending.contains(ch.id) { return }
        epgPending.insert(ch.id)
        let token = loadToken
        let finish: ([EPGProgram]) -> Void = { [weak self] list in
            DispatchQueue.main.async {
                guard let self else { return }
                guard self.loadToken == token else { return }
                self.epgPending.remove(ch.id)
                if !list.isEmpty {
                    self.epgCache[ch.id] = list
                    self.epgAttempts[ch.id] = nil
                    self.objectWillChange.send()
                } else {
                    let n = (self.epgAttempts[ch.id] ?? 0) + 1
                    self.epgAttempts[ch.id] = n
                    if n <= 3 {
                        let work = DispatchWorkItem { [weak self] in
                            guard let self, self.loadToken == token else { return }
                            self.loadEpgIfNeeded(ch)
                        }
                        self.epgRetryTasks[ch.id]?.cancel()
                        self.epgRetryTasks[ch.id] = work
                        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5, execute: work)
                    }
                }
            }
        }
        if let xt = xtream {
            Task {
                let list = await xt.epg(streamId: ch.id)
                finish(list)
            }
        } else if let st = stalker {
            Task {
                let list = await st.tvEpg(ch.id)
                finish(list)
            }
        } else {
            DispatchQueue.main.async { self.epgPending.remove(ch.id) }
        }
    }

    // MARK: - Grille VOD / Séries (en mémoire, instantanée)

    func itemsFor(section: String, catId: String) -> [CatalogItem] {
        var out: [CatalogItem]
        if isDemo {
            out = filterDemo(section: section, catId: catId)
            if catId == "fav" || catId == "*" || catId.hasPrefix("@") {
                let ids = idsCategoriesAutorisees(section)
                if settings.countryFilter != "all", !ids.isEmpty { out = out.filter { ids.contains($0.provider) } }
            }
            if settings.adultFilter { out = out.filter { !isAdultItem($0) } }
            return out
        }
        let all = section == "vod" ? vodAll : seriesAll
        if catId == "fav" {
            let store = section == "vod" ? favVODItems : favSeriesItems
            if !store.isEmpty {
                out = store.values.sorted {
                    $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
                }
            } else {
                let f = section == "vod" ? favVOD : favSeries
                out = all.filter { f.contains($0.id) }
            }
        } else if catId == "*" {
            out = all
        } else if catId.hasPrefix("@") {
            out = addedFilter(all, catId)
        } else {
            out = all.filter { $0.provider == catId }
        }
        if catId == "fav" || catId == "*" || catId.hasPrefix("@") {
            let ids = idsCategoriesAutorisees(section)
            if settings.countryFilter != "all", !ids.isEmpty { out = out.filter { ids.contains($0.provider) } }
        }
        if settings.adultFilter { out = out.filter { !isAdultItem($0) } }
        return out
    }

    /// Filtre « ajoutés aujourd'hui / hier / 7 derniers jours » sur la date
    /// d'ajout fournie par le portail.
    private func addedFilter(_ items: [CatalogItem], _ key: String) -> [CatalogItem] {
        let cal = Calendar.current
        let now = Date()
        let startToday = cal.startOfDay(for: now)
        let startYesterday = cal.date(byAdding: .day, value: -1, to: startToday) ?? startToday
        let startWeek = cal.date(byAdding: .day, value: -6, to: startToday) ?? startToday
        return items.filter { it in
            guard let a = it.added else { return false }
            let d = Date(timeIntervalSince1970: TimeInterval(a))
            switch key {
            case "@today": return d >= startToday
            case "@yesterday": return d >= startYesterday && d < startToday
            case "@week": return d >= startWeek
            default: return false
            }
        }
    }

    private func filterDemo(section: String, catId: String) -> [CatalogItem] {
        let all = section == "vod" ? DemoData.vodItems : DemoData.seriesItems
        if catId == "fav" {
            let f = section == "vod" ? favVOD : favSeries
            return all.filter { f.contains($0.id) }
        }
        if catId == "*" { return all }
        if catId.hasPrefix("@") { return addedFilter(all, catId) }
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

    // MARK: - Grille films / séries paginée (Stalker, page par page)

    /// Vrai quand la grille affichée est chargée page par page depuis le
    /// portail : `gridItems` grandit au fil des pages et `gridTotal` est le
    /// total annoncé par le portail (compteur « 13 / 27148 »).
    @Published var gridPaged: Bool = false
    private var pagedSection = "vod"
    private var pagedGenre = "*"
    private var pagedSearch = ""
    private var pagedTotal = 0
    private var pagedPerPage = 0
    private var pagedNext = 1
    private var pagedWanted = 0
    private var pagedLoading = false
    private var pagedComplet = false
    private var pagedSort = 0
    private var pagedToken = UUID()
    private var searchToken = UUID()

    private func canPage(section: String, catId: String) -> Bool {
        guard stalker != nil, !isDemo, section == "vod" || section == "series" else { return false }
        return catId != "fav" && !catId.hasPrefix("@")
    }

    private func stopPaged() {
        pagedToken = UUID()
        pagedLoading = false
        pagedNext = 1
        pagedWanted = 0
        pagedTotal = 0
        pagedPerPage = 0
        pagedComplet = false
        gridPaged = false
    }

    /// Ouvre une grille paginée : la page 1 part du disque (affichage
    /// instantané) puis est rafraîchie par le portail ; les pages suivantes
    /// arrivent au fur et à mesure du défilement.
    private func beginPagedGrid(section: String, catId: String, search: String = "") {
        stopPaged()
        let token = UUID()
        pagedToken = token
        pagedSection = section
        pagedGenre = catId.isEmpty ? "*" : catId
        pagedSearch = search
        pagedSort = 0
        gridPaged = true
        gridItems = []
        gridTotal = 0
        detail = nil
        if let box = CatalogCache.loadPage(sourceId: activeSourceId, section: section,
                                           genre: pagedGenre, page: 1) {
            pagedTotal = box.total
            pagedPerPage = box.perPage
            gridItems = box.items
            gridTotal = max(box.total, box.items.count)
            detail = gridItems.first
        }
        demanderPage(1, token: token)
    }

    /// Appelé par la grille à chaque déplacement du curseur : demande la page
    /// du titre visé si elle manque et précharge la suite.
    func ensureGrid(_ index: Int) {
        guard gridPaged, !pagedComplet else { return }
        if pagedTotal > 0, gridItems.count >= pagedTotal { pagedComplet = true; return }
        let per = max(1, pagedPerPage)
        if pagedPerPage > 0, index >= gridItems.count {
            demanderPage(index / per + 1, token: pagedToken)
        }
        if index >= gridItems.count - 8 {
            demanderPage(pagedNext, token: pagedToken)
            demanderPage(pagedNext + 1, token: pagedToken)
        }
    }

    private func demanderPage(_ page: Int, token: UUID) {
        guard token == pagedToken, !pagedComplet, page >= 1 else { return }
        if pagedPerPage > 0, pagedTotal > 0 {
            let maxPage = Int(ceil(Double(pagedTotal) / Double(pagedPerPage)))
            guard page <= max(1, maxPage) else { return }
        } else if pagedPerPage == 0 && page != 1 {
            return
        }
        if page < pagedNext { return }
        if page > pagedWanted { pagedWanted = page }
        chargerPage(token)
    }

    private func chargerPage(_ token: UUID) {
        guard !pagedLoading, token == pagedToken else { return }
        guard pagedWanted >= pagedNext, let client = stalker else { return }
        let page = pagedNext
        let section = pagedSection
        let genre = pagedGenre
        let search = pagedSearch
        pagedLoading = true
        Task { [weak self] in
            let res = await client.catalogPage(section: section, genre: genre, page: page, search: search)
            DispatchQueue.main.async {
                guard let self, token == self.pagedToken else { return }
                self.pagedLoading = false
                if res.items.isEmpty && res.total == 0 {
                    // Page muette : portail occupé (on réessaiera) ou fin de
                    // liste quand le portail n'annonce pas de total.
                    self.pagedWanted = page - 1
                    if page > 1 { self.pagedComplet = true }
                    return
                }
                if res.total > 0 { self.pagedTotal = res.total }
                if res.perPage > 0 { self.pagedPerPage = res.perPage }
                if self.pagedPerPage <= 0 { self.pagedPerPage = max(res.items.count, 1) }
                let base = (page - 1) * self.pagedPerPage
                if base <= self.gridItems.count {
                    if base < self.gridItems.count {
                        self.gridItems.removeLast(self.gridItems.count - base)
                    }
                    self.gridItems.append(contentsOf: res.items)
                }
                if self.pagedSort == 1 { self.gridItems.sort { $0.name < $1.name } }
                else if self.pagedSort == 2 { self.gridItems.sort { $0.name > $1.name } }
                let total = max(self.pagedTotal, self.gridItems.count)
                if self.gridTotal != total { self.gridTotal = total }
                if self.detail == nil { self.detail = self.gridItems.first }
                self.pagedNext = page + 1
                CatalogCache.savePage(sourceId: self.activeSourceId, section: section, genre: genre,
                                      page: page,
                                      box: CachedPage(savedAt: Date().timeIntervalSince1970,
                                                      total: self.pagedTotal,
                                                      perPage: self.pagedPerPage,
                                                      items: res.items))
                if self.pagedTotal > 0, self.gridItems.count >= self.pagedTotal {
                    self.pagedComplet = true
                } else {
                    self.chargerPage(token)
                }
            }
        }
    }

    /// Tri de la grille paginée : ordre du portail (0), A→Z (1), Z→A (2).
    func sortPagedGrid(_ mode: Int) {
        guard gridPaged else { return }
        if mode == 0 {
            let section = pagedSection
            let genre = pagedGenre
            beginPagedGrid(section: section, catId: genre)
            return
        }
        pagedSort = mode
        if mode == 1 { gridItems.sort { $0.name < $1.name } }
        else if mode == 2 { gridItems.sort { $0.name > $1.name } }
    }

    /// VOD / séries Stalker « Ajoutés aujourd'hui / hier / 7 jours » : le
    /// portail rend les titres du plus récent au plus ancien (`sortby=added`),
    /// on parcourt donc les premières pages jusqu'à sortir de la fenêtre.
    private func beginDateGrid(section: String, catId: String) {
        stopPaged()
        let token = UUID()
        pagedToken = token
        gridPaged = false
        gridItems = []
        gridTotal = 0
        detail = nil
        let client = stalker
        Task { [weak self] in
            let cal = Calendar.current
            let now = Date()
            let debutJour = cal.startOfDay(for: now)
            let debutHier = cal.date(byAdding: .day, value: -1, to: debutJour) ?? debutJour
            let debutSemaine = cal.date(byAdding: .day, value: -6, to: debutJour) ?? debutJour
            var out: [CatalogItem] = []
            var vus = Set<String>()
            var page = 1
            while page <= 40, let c = client {
                if Task.isCancelled { break }
                let res = await c.catalogPage(section: section, genre: "*", page: page)
                if res.items.isEmpty { break }
                var encoreDansLaFenetre = false
                for it in res.items {
                    guard let a = it.added else { continue }
                    let d = Date(timeIntervalSince1970: TimeInterval(a))
                    let dans: Bool
                    switch catId {
                    case "@today": dans = d >= debutJour
                    case "@yesterday": dans = d >= debutHier && d < debutJour
                    default: dans = d >= debutSemaine
                    }
                    if d >= debutSemaine { encoreDansLaFenetre = true }
                    if dans, !vus.contains(it.id) { vus.insert(it.id); out.append(it) }
                }
                DispatchQueue.main.async {
                    guard let self, token == self.pagedToken else { return }
                    self.gridItems = out
                    self.gridTotal = out.count
                    if self.detail == nil { self.detail = out.first }
                }
                if !encoreDansLaFenetre { break }
                if res.total > 0, res.perPage > 0, page * res.perPage >= res.total { break }
                page += 1
            }
        }
    }

    private func prepareGrid(section: String, catId: String) {
        if canPage(section: section, catId: catId) {
            beginPagedGrid(section: section, catId: catId)
        } else if !isDemo, stalker != nil, section == "vod" || section == "series",
                  catId.hasPrefix("@") {
            beginDateGrid(section: section, catId: catId)
        } else {
            stopPaged()
            gridItems = itemsFor(section: section, catId: catId)
            gridTotal = gridItems.count
            detail = gridItems.first
        }
    }

    func openGrid(section: String, catId: String, title: String) {
        gridSection = section
        gridTitle = title
        prepareGrid(section: section, catId: catId)
        go(.grid(section: section, catId: catId, title: title))
    }

    func loadGrid(section: String, catId: String) {
        prepareGrid(section: section, catId: catId)
    }

    func selectItem(_ item: CatalogItem) {
        detail = item
    }

    // MARK: - Séries

    func openEpisodes(_ item: CatalogItem) {
        // Déjà chargée une fois : affichage immédiat, sans attendre le portail.
        if let memo = seriesMemo[item.id], !memo.seasons.isEmpty {
            episodesItem = memo
            go(.episodes(itemId: item.id))
            return
        }
        episodesItem = item
        go(.episodes(itemId: item.id))
        let token = loadToken
        if let st = stalker {
            Task {
                let d = await st.seriesInfo(item)
                DispatchQueue.main.async {
                    guard self.loadToken == token else { return }
                    if !d.seasons.isEmpty { self.seriesMemo[item.id] = d }
                    if self.episodesItem?.id == item.id { self.episodesItem = d }
                }
            }
        } else if let xt = xtream {
            Task {
                let d = await xt.seriesInfo(item)
                DispatchQueue.main.async {
                    guard self.loadToken == token else { return }
                    if !d.seasons.isEmpty { self.seriesMemo[item.id] = d }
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
            let ids = idsCategoriesAutorisees("live")
            let base = (settings.countryFilter == "all" || ids.isEmpty) ? channels : channels.filter { ids.contains($0.genreId) }
            let res = base.filter { rechercheCorrespond($0.name, query) }.prefix(80)
            searchResults = res.map { CatalogItem(id: $0.id, name: $0.name, cmd: $0.cmd) }
            return
        }
        let all = section == "vod" ? vodAll : seriesAll
        if all.isEmpty, let client = stalker, !isDemo {
            // Films / séries Stalker : la recherche se fait côté portail
            // (get_ordered_list&search=), le catalogue n'étant plus
            // téléchargé en entier.
            let token = UUID()
            searchToken = token
            let sec = section == "series" ? "series" : "vod"
            Task { [weak self] in
                var out: [CatalogItem] = []
                var vus = Set<String>()
                for page in 1...4 {
                    if Task.isCancelled { break }
                    let res = await client.catalogPage(section: sec, genre: "*", page: page, search: q)
                    if res.items.isEmpty { break }
                    for it in res.items where !vus.contains(it.id) { vus.insert(it.id); out.append(it) }
                    if res.total > 0, res.perPage > 0, page * res.perPage >= res.total { break }
                }
                DispatchQueue.main.async {
                    guard let self, token == self.searchToken else { return }
                    let ids = self.idsCategoriesAutorisees(section)
                    let gardes = (self.settings.countryFilter == "all" || ids.isEmpty) ? out : out.filter { ids.contains($0.provider) }
                    self.searchResults = Array(gardes.prefix(100))
                }
            }
            return
        }
        let ids = idsCategoriesAutorisees(section)
        let base = (settings.countryFilter == "all" || ids.isEmpty) ? all : all.filter { ids.contains($0.provider) }
        searchResults = Array(base.filter { rechercheCorrespond($0.name, query) }.prefix(80))
    }

    // MARK: - Lecture

    /// Résolution du lien de lecture, avec mémoire courte (90 s pour le direct,
    /// 10 min pour la VOD) : le zapping et l'aperçu sont instantanés.
    func resolveStream(section: String, item: CatalogItem, force: Bool = false) async -> ResolvedStream? {
        let key = section + "|" + item.id
        let ttl: TimeInterval = (section == "tv" || section == "live") ? 120 : 600
        cacheLock.lock()
        if !force, let cached = streamCache[key], Date().timeIntervalSince(cached.at) < ttl {
            cacheLock.unlock()
            return cached.stream
        }
        cacheLock.unlock()
        let stream = await resolveStreamUncached(section: section, item: item)
        if let s = stream {
            cacheLock.lock()
            streamCache[key] = (s, Date())
            cacheLock.unlock()
        }
        return stream
    }

    private func resolveStreamUncached(section: String, item: CatalogItem) async -> ResolvedStream? {
        if isDemo {
            if let u = Bundle.main.url(forResource: "demo", withExtension: "mp4") {
                return ResolvedStream(url: u.absoluteString, headers: [:])
            }
            return nil
        }
        if let st = stalker {
            return await st.link(section: section, item: item)
        }
        if let xt = xtream {
            if let u = xt.linkURL(section: section, item: item)?.absoluteString {
                return ResolvedStream(url: u, headers: [:])
            }
            return nil
        }
        if m3u != nil, let s = StreamAddress.normalize(item.cmd) {
            return ResolvedStream(url: s, headers: [:])
        }
        return nil
    }

    /// Prépare en arrière-plan le lien des chaînes voisines : le zapping qui
    /// suit n'attend plus la réponse du portail.
    func prefetchChannels(_ list: [TVChannel], around id: String) {
        guard list.count > 1, let i = list.firstIndex(where: { $0.id == id }) else { return }
        let cands = [list[(i + 1) % list.count], list[(i - 1 + list.count) % list.count]]
        prefetchItems(cands.map { CatalogItem(id: $0.id, name: $0.name, cmd: $0.cmd) }, section: "tv")
    }

    func prefetchItems(_ items: [CatalogItem], section: String) {
        for it in items {
            let key = section + "|" + it.id
            cacheLock.lock()
            let connu = streamCache[key] != nil
            cacheLock.unlock()
            if connu { continue }
            Task { _ = await self.resolveStream(section: section, item: it) }
        }
    }

    // MARK: - Reprise de lecture (VOD / épisodes)

    private func loadResume() {
        let d = UserDefaults.standard.dictionary(forKey: "resume.positions") ?? [:]
        resumeMap = [:]
        for (k, v) in d { if let n = v as? Double { resumeMap[k] = n } }
    }

    func resumePosition(for key: String) -> Double {
        guard !key.isEmpty else { return 0 }
        return resumeMap[key] ?? 0
    }

    func saveResume(for key: String, seconds: Double) {
        guard !key.isEmpty, seconds > 5 else { return }
        resumeMap[key] = seconds
        UserDefaults.standard.set(resumeMap, forKey: "resume.positions")
    }

    func clearResume(for key: String) {
        guard !key.isEmpty else { return }
        resumeMap.removeValue(forKey: key)
        UserDefaults.standard.set(resumeMap, forKey: "resume.positions")
        if reprises.contains(where: { $0.key == key }) {
            reprises.removeAll { $0.key == key }
            saveReprises()
        }
    }

    private func loadReprises() {
        guard let data = UserDefaults.standard.data(forKey: "reprises.v1"),
              let list = try? JSONDecoder().decode([Reprise].self, from: data) else { return }
        reprises = list
    }

    private func saveReprises() {
        if let data = try? JSONEncoder().encode(reprises) {
            UserDefaults.standard.set(data, forKey: "reprises.v1")
        }
    }

    /// Pendant la lecture : enregistre la position et met à jour la liste
    /// « Continuer à regarder » (film ou épisode, avec sa progression).
    func noteLecture(_ lecture: PlayItem, position: Double, duree: Double) {
        let key = lecture.resumeKey
        guard !key.isEmpty, position > 15 else { return }
        resumeMap[key] = position
        UserDefaults.standard.set(resumeMap, forKey: "resume.positions")
        let detail: String
        if lecture.section == "series", lecture.episodes.indices.contains(lecture.episodeIndex) {
            let e = lecture.episodes[lecture.episodeIndex]
            detail = "S\(e.season) E\(e.number)"
        } else if let y = lecture.item?.year {
            detail = String(y)
        } else {
            detail = ""
        }
        let titre = (lecture.section == "series" && !lecture.seriesName.isEmpty) ? lecture.seriesName : lecture.title
        let base = lecture.item ?? CatalogItem(id: key, name: lecture.title, cmd: "")
        let r = Reprise(key: key, section: lecture.section, titre: titre, detail: detail,
                        position: position, duree: duree, item: base,
                        episodes: lecture.episodes, episodeIndex: lecture.episodeIndex,
                        date: Date().timeIntervalSince1970)
        reprises.removeAll { $0.key == key }
        reprises.insert(r, at: 0)
        if reprises.count > 8 { reprises = Array(reprises.prefix(8)) }
        saveReprises()
    }

    func reprisesRecentes(_ section: String) -> [Reprise] {
        reprises.filter { $0.section == section && $0.position > 10 }
    }

    func oublierReprise(_ key: String) {
        guard !key.isEmpty else { return }
        clearResume(for: key)
    }

    /// Relance le film ou l'épisode d'une entrée « Continuer à regarder ».
    func reprendre(_ key: String) {
        guard let r = reprises.first(where: { $0.key == key }) else { return }
        var titre = r.item.name
        if r.section == "series", r.episodes.indices.contains(r.episodeIndex) {
            titre = r.episodes[r.episodeIndex].episode.title
        }
        var p = PlayItem(title: titre, subtitle: r.section == "series" ? r.titre : r.detail,
                         isLive: false, section: r.section, item: r.item)
        p.reprendreDirect = true
        if r.section == "series" {
            p.seriesName = r.titre
            p.episodes = r.episodes
            p.episodeIndex = r.episodeIndex
        }
        player = p
    }

    func texteTemps(_ s: Double) -> String {
        let total = max(0, Int(s))
        let h = total / 3600
        let m = (total % 3600) / 60
        let sec = total % 60
        if h > 0 { return String(format: "%d:%02d:%02d", h, m, sec) }
        return String(format: "%02d:%02d", m, sec)
    }

    // MARK: - Recherche globale (chaînes + films + séries)

    func rechercherTout(_ query: String) {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if q.isEmpty {
            rechercheChaines = []
            rechercheVod = []
            rechercheSeries = []
            return
        }
        rechercheToken = UUID()
        let idsLive = idsCategoriesAutorisees("live")
        let baseCh = (settings.countryFilter == "all" || idsLive.isEmpty) ? channels : channels.filter { idsLive.contains($0.genreId) }
        rechercheChaines = Array(baseCh.filter { rechercheCorrespond($0.name, query) }.prefix(40))
            .map { CatalogItem(id: $0.id, name: $0.name, cmd: $0.cmd) }
        remplirRecherche(section: "vod", query: query) { [weak self] list in self?.rechercheVod = list }
        remplirRecherche(section: "series", query: query) { [weak self] list in self?.rechercheSeries = list }
    }

    private func remplirRecherche(section: String, query: String, assign: @escaping ([CatalogItem]) -> Void) {
        let all = section == "vod" ? vodAll : seriesAll
        let ids = idsCategoriesAutorisees(section)
        let filtrer: ([CatalogItem]) -> [CatalogItem] = { list in
            let base = (self.settings.countryFilter == "all" || ids.isEmpty) ? list : list.filter { ids.contains($0.provider) }
            return Array(base.filter { self.rechercheCorrespond($0.name, query) }.prefix(40))
        }
        if !all.isEmpty || isDemo || stalker == nil {
            assign(filtrer(all))
            return
        }
        guard let client = stalker else { assign([]); return }
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let sec = section == "series" ? "series" : "vod"
        let jeton = rechercheToken
        Task { [weak self] in
            var out: [CatalogItem] = []
            var vus = Set<String>()
            for page in 1...3 {
                if Task.isCancelled { break }
                let res = await client.catalogPage(section: sec, genre: "*", page: page, search: q)
                if res.items.isEmpty { break }
                for it in res.items where !vus.contains(it.id) { vus.insert(it.id); out.append(it) }
                if res.total > 0, res.perPage > 0, page * res.perPage >= res.total { break }
            }
            DispatchQueue.main.async {
                guard let self, jeton == self.rechercheToken else { return }
                assign(filtrer(out))
            }
        }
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
        Habitudes.shared.noter(chaine: ch.id)
        memoLiveRows = nil
        UserDefaults.standard.set(ch.id, forKey: "derniere.chaine.id")
        player = PlayItem(title: ch.name, subtitle: sub, isLive: true, section: "tv",
                          channels: chans, startIndex: index)
    }

    // MARK: - Reprise de la dernière chaîne au démarrage

    private var repriseFaite = false

    /// Au lancement, rouvre la dernière chaîne regardée dès que le catalogue
    /// (cache ou portail) la contient. Une seule fois par lancement.
    private func repriseDerniereChaineApresChargement() {
        guard !repriseFaite, player == nil, route == .home, !channels.isEmpty else { return }
        guard let id = UserDefaults.standard.string(forKey: "derniere.chaine.id"),
              !id.isEmpty, channels.contains(where: { $0.id == id }) else { return }
        repriseFaite = true
        DispatchQueue.main.async { [weak self] in
            guard let self, self.player == nil, self.route == .home else { return }
            guard let ch = self.channels.first(where: { $0.id == id }) else { return }
            let list = self.channelsFor(ch.genreId)
            if let i = list.firstIndex(where: { $0.id == id }) {
                self.playChannel(list, index: i)
            } else {
                self.playChannel([ch], index: 0)
            }
        }
    }

    // MARK: - Recherche tolérante (accents, fautes, français et arabe)

    /// Vrai si le nom correspond à la requête : accents et diacritiques
    /// ignorés, majuscules ignorées, petites fautes de frappe tolérées
    /// (1 lettre pour un mot de 4 à 7 lettres, 2 à partir de 8).
    func rechercheCorrespond(_ nom: String, _ requete: String) -> Bool {
        let q = AppModel.normaliserTitre(requete).trimmingCharacters(in: .whitespacesAndNewlines)
        if q.isEmpty { return true }
        let n = AppModel.normaliserTitre(nom)
        if n.contains(q) { return true }
        let motsNom = n.components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }
        let motsQ = q.components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }
        guard !motsQ.isEmpty else { return false }
        for mq in motsQ {
            var trouve = false
            for mn in motsNom {
                if mn.contains(mq) { trouve = true; break }
                if mq.count >= 3, mq.contains(mn) { trouve = true; break }
                let tol = mq.count >= 8 ? 2 : (mq.count >= 4 ? 1 : 0)
                if tol > 0, abs(mn.count - mq.count) <= tol,
                   AppModel.distanceEdition(mn, mq, max: tol) <= tol {
                    trouve = true
                    break
                }
            }
            if !trouve { return false }
        }
        return true
    }

    /// Distance d'édition bornée (Levenshtein) : au-delà de `max`, renvoie
    /// `max + 1` tout de suite.
    static func distanceEdition(_ a: String, _ b: String, max: Int) -> Int {
        let x = Array(a), y = Array(b)
        if x.isEmpty { return min(y.count, max + 1) }
        if y.isEmpty { return min(x.count, max + 1) }
        var prev = Array(0...y.count)
        var cur = [Int](repeating: 0, count: y.count + 1)
        for i in 1...x.count {
            cur[0] = i
            var mini = cur[0]
            for j in 1...y.count {
                let cout = x[i - 1] == y[j - 1] ? 0 : 1
                cur[j] = min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + cout)
                mini = min(mini, cur[j])
            }
            if mini > max { return max + 1 }
            swap(&prev, &cur)
        }
        return prev[y.count]
    }

    func playVod(_ item: CatalogItem) {
        var parts: [String] = []
        if let y = item.year { parts.append(String(y)) }
        if !item.genres.isEmpty { parts.append(item.genres.joined(separator: ", ")) }
        let sub = parts.joined(separator: " · ")
        player = PlayItem(title: item.name, subtitle: sub, isLive: false, section: "vod", item: item)
    }

    func playEpisode(_ ep: Episode, seriesName: String, saison: Int = 0, numero: Int = 0) {
        let item = CatalogItem(id: ep.id, name: ep.title, cmd: ep.cmd, streamId: ep.streamId)
        var p = PlayItem(title: ep.title, subtitle: seriesName, isLive: false, section: "series", item: item)
        p.seriesName = seriesName
        let flat = episodesPlats()
        p.episodes = flat
        if let i = flat.firstIndex(where: { $0.episode.id == ep.id && (saison == 0 || $0.season == saison) && (numero == 0 || $0.number == numero) }) {
            p.episodeIndex = i
        } else if let i = flat.firstIndex(where: { $0.episode.id == ep.id }) {
            p.episodeIndex = i
        }
        player = p
    }

    /// épisodes de la série ouverte, dans l'ordre d'affichage (saisons puis
    /// épisodes), avec leur saison et leur numéro.
    private func episodesPlats() -> [EpisodeRef] {
        guard let it = episodesItem else { return [] }
        var out: [EpisodeRef] = []
        for s in it.seasons.sorted(by: { $0.number < $1.number }) {
            for (i, e) in s.episodes.enumerated() {
                out.append(EpisodeRef(episode: e, season: s.number, number: i + 1))
            }
        }
        return out
    }
}
