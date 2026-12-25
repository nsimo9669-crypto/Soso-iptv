import Foundation
import CryptoKit

enum StalkerError: Error, LocalizedError {
    case badURL
    case handshake
    case message(String)

    var errorDescription: String? {
        switch self {
        case .badURL: return "URL du portail invalide"
        case .handshake: return "Handshake refusé par le portail"
        case .message(let m): return m
        }
    }
}

final class StalkerClient {

    let base: String
    let mac: String
    let serial: String
    let deviceId: String
    /// Jeton et point d'entrée partagés par plusieurs tâches en parallèle
    /// (chargement paginé, EPG, préchargement du zapping). Sans verrou, une
    /// écriture pendant une lecture déclenche le piège d'exclusivité Swift
    /// (« Simultaneous accesses ») : c'était une des causes des plantages
    /// aléatoires pendant le zapping et l'import.
    private let etatLock = NSLock()
    private var _token = ""
    private var _endpoint = ""
    var token: String {
        get { etatLock.lock(); defer { etatLock.unlock() }; return _token }
        set { etatLock.lock(); _token = newValue; etatLock.unlock() }
    }
    var endpoint: String {
        get { etatLock.lock(); defer { etatLock.unlock() }; return _endpoint }
        set { etatLock.lock(); _endpoint = newValue; etatLock.unlock() }
    }
    private let endpoints: [String]
    private let connectLock = NSLock()
    private var connectTask: Task<String, Error>?

    init(source: Source) {
        var raw = source.url.trimmingCharacters(in: .whitespacesAndNewlines)
        while raw.hasSuffix("/") { raw.removeLast() }
        if !raw.lowercased().hasPrefix("http") { raw = "http://" + raw }

        mac = source.mac.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "00:1A:79:00:00:00"
            : source.mac.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        let hex = mac.replacingOccurrences(of: ":", with: "").uppercased()
        serial = hex.isEmpty ? "0123456789ABCDEF0A1B2C3D" : hex + "0A1B2C3D"
        deviceId = serial

        if let comps = URLComponents(string: raw), let scheme = comps.scheme, let host = comps.host {
            var root = scheme + "://" + host
            if let port = comps.port { root += ":\(port)" }
            base = root
        } else {
            base = raw
        }

        let lower = raw.lowercased()
        var list: [String] = []
        if lower.hasSuffix("portal.php") || lower.contains("load.php") {
            list.append(raw)
        }
        for path in ["/portal.php", "/c/portal.php", "/stalker_portal/server/load.php", "/server/load.php", "/magaccess/portal.php"] {
            let e = base + path
            if !list.contains(e) { list.append(e) }
        }
        endpoints = list
        endpoint = list.first ?? (base + "/portal.php")
    }

    // MARK: - Requêtes

    private var cookieBase: String {
        let encoded = mac.replacingOccurrences(of: ":", with: "%3A")
        return "mac=\(encoded); stb_lang=fr; timezone=Europe/Paris; adid=328121453f12d30681f6beb6692575d5"
    }

    private var baseHeaders: [String: String] {
        [
            "User-Agent": "Mozilla/5.0 (QtEmbedded; U; Linux; C) AppleWebKit/533.3 (KHTML, like Gecko) MAG200 stbapp ver: 2 rev: 250 Safari/533.3",
            "X-User-Agent": "Model: MAG270; Link: WiFi",
            "Referer": base + "/c/",
            "Accept": "*/*",
            "Cookie": cookieBase,
            "Cache-Control": "no-cache, no-store, max-age=0",
            "Pragma": "no-cache"
        ]
    }

    private func authHeaders(_ jeton: String) -> [String: String] {
        var h = baseHeaders
        if !jeton.isEmpty {
            h["Authorization"] = "Bearer \(jeton)"
            h["Cookie"] = cookieBase + "; token=\(jeton)"
        }
        return h
    }

    private var signature: String {
        let seed = serial + mac
        guard let data = seed.data(using: .utf8) else { return "" }
        return Insecure.SHA1.hash(data: data).map { String(format: "%02X", $0) }.joined()
    }

    private func call(_ params: [String: String], token tk: String? = nil, timeout: TimeInterval = 20) async -> Any? {
        guard var comps = URLComponents(string: endpoint) else { return nil }
        var query = params
        query["JsHttpRequest"] = "1-xml"
        // Un seul instantané du jeton pour toute la requête : URL, en-têtes
        // et envoi utilisent la même valeur.
        let useToken = tk ?? token
        if !useToken.isEmpty { query["token"] = useToken }
        query["_"] = "\(Int(Date().timeIntervalSince1970 * 1000))"
        comps.queryItems = query.map { URLQueryItem(name: $0.key, value: $0.value) }
        guard let url = comps.url else { return nil }
        var req = URLRequest(url: url)
        req.timeoutInterval = timeout
        req.cachePolicy = .reloadIgnoringLocalCacheData
        for (k, v) in authHeaders(useToken) { req.setValue(v, forHTTPHeaderField: k) }
        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { return nil }
            var text = String(data: data, encoding: .utf8) ?? ""
            text = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if text.hasPrefix("(") { text.removeFirst() }
            if text.hasSuffix(")") { text.removeLast() }
            guard !text.isEmpty, let d = text.data(using: .utf8) else { return nil }
            let obj = try JSONSerialization.jsonObject(with: d, options: [.fragmentsAllowed])
            if let dict = obj as? [String: Any], let js = dict["js"] { return js }
            return obj
        } catch {
            return nil
        }
    }

    private func dict(_ a: Any?) -> [String: Any] { (a as? [String: Any]) ?? [:] }

    private func str(_ a: Any?) -> String {
        if let s = a as? String { return s }
        if let n = a as? NSNumber { return n.stringValue }
        return ""
    }

    private func num(_ a: Any?) -> Double {
        if let n = a as? NSNumber { return n.doubleValue }
        if let s = a as? String { return Double(s) ?? 0 }
        return 0
    }

    private func rowsFrom(_ a: Any?) -> [[String: Any]] {
        if let l = a as? [[String: Any]] { return l }
        if let d = a as? [String: Any] {
            if let l = d["data"] as? [[String: Any]] { return l }
            if let l = d["js"] as? [[String: Any]] { return l }
            if let dd = d["data"] as? [String: Any] {
                if let l = dd["data"] as? [[String: Any]] { return l }
                return dd.values.compactMap { $0 as? [String: Any] }
            }
        }
        return []
    }

    private func program(_ p: [String: Any]) -> EPGProgram? {
        let start = num(p["start_timestamp"]) > 0 ? num(p["start_timestamp"]) : num(p["time"])
        var stop = num(p["stop_timestamp"]) > 0 ? num(p["stop_timestamp"]) : num(p["time_to"])
        if start < 900_000_000 { return nil }
        if stop <= start { stop = start + 1800 }
        let title = (p["name"] as? String) ?? (p["title"] as? String) ?? ""
        if title.isEmpty { return nil }
        return EPGProgram(start: start, stop: stop, title: title, desc: (p["descr"] as? String) ?? "")
    }

    // MARK: - Connexion

    func connect() async throws -> String {
        guard mac.count >= 5 else { throw StalkerError.message("Adresse MAC requise") }
        for ep in endpoints {
            endpoint = ep
            token = ""
            for suffix in ["0", ""] {
                var params: [String: String] = ["type": "stb", "action": "handshake"]
                if !suffix.isEmpty { params["prehash"] = suffix }
                guard let js = await call(params) else { continue }
                let objDict = (js as? [String: Any]) ?? [:]
                var t = str(objDict["token"])
                if t.isEmpty { t = str(dict(js)["token"]) }
                if !t.isEmpty {
                    token = t
                    let name = await activateProfile()
                    return name
                }
            }
        }
        throw StalkerError.handshake
    }

    private func activateProfile() async -> String {
        let stamp = "\(Int(Date().timeIntervalSince1970))"
        let metrics = "{\"mac\":\"\(mac)\",\"sn\":\"\(serial)\",\"model\":\"MAG270\",\"type\":\"STB\",\"uid\":\"\",\"random\":\"\"}"
        let params: [String: String] = [
            "type": "stb", "action": "get_profile", "hd": "1",
            "ver": "ImageDescription: 0.2.18-r23-250", "num_banks": "2",
            "sn": serial, "stb_type": "MAG270", "client_type": "STB",
            "image_version": "218", "video_out": "hdmi",
            "device_id": deviceId, "device_id2": deviceId, "signature": signature,
            "auth_second_step": "1", "hw_version": "1.7-BD-00", "hw_version_2": "1.7-BD-00",
            "api_signature": "262", "timestamp": stamp,
            "not_valid_before": "2014-11-11 00:00:00", "not_valid_after": "2029-12-31 00:00:00",
            "metrics": metrics, "prehash": "0"
        ]
        guard let js = await call(params) else { return mac }
        let p = dict(js)
        let name = str(p["name"])
        if !name.isEmpty { return name }
        let fn = str(p["fname"])
        return fn.isEmpty ? mac : fn
    }

    /// Une seule poignée de main à la fois : deux handshakes simultanés pour
    /// la même MAC font expirer le jeton de l'autre (EPG vide, liens en échec).
    func sharedConnect() async throws -> String {
        connectLock.lock()
        if !token.isEmpty { connectLock.unlock(); return "" }
        if let t = connectTask { connectLock.unlock(); return try await t.value }
        let task = Task { try await self.connect() }
        connectTask = task
        connectLock.unlock()
        do {
            let name = try await task.value
            connectLock.lock(); connectTask = nil; connectLock.unlock()
            return name
        } catch {
            connectLock.lock(); connectTask = nil; connectLock.unlock()
            throw error
        }
    }

    private func ensureSession() async {
        if token.isEmpty { _ = try? await sharedConnect() }
    }

    // MARK: - Genres

    func genres(_ section: String) async -> [Genre] {
        await ensureSession()
        let type = section == "tv" || section == "live" ? "itv" : section
        let action = (section == "tv" || section == "live") ? "get_genres" : "get_categories"
        guard let js = await call(["type": type, "action": action]) else { return [] }
        let rows = rowsFrom(js)
        return rows.compactMap { g in
            let id = str(g["id"])
            guard !id.isEmpty, id != "0" else { return nil }
            let title = str(g["title"]).isEmpty ? str(g["name"]) : str(g["title"])
            if title.isEmpty { return nil }
            return Genre(id: id, title: title)
        }
    }

    // MARK: - Chaînes LIVE

    private struct PageResult {
        var page = 0
        var rows: [[String: Any]] = []
        var total = 0
        var perPage = 0
    }

    private func orderedPage(type: String, page: Int, genre: String?, category: String?) async -> PageResult {
        var params: [String: String] = ["type": type, "action": "get_ordered_list", "p": "\(page)"]
        if let g = genre, !g.isEmpty { params["genre"] = g }
        if let c = category, !c.isEmpty { params["category"] = c }
        var res = PageResult()
        res.page = page
        guard let js = await call(params) else { return res }
        res.rows = rowsFrom(js)
        let d = dict(js)
        res.total = Int(num(d["total_items"]))
        res.perPage = Int(num(d["max_page_items"]))
        return res
    }

    private func pagedRows(type: String, genre: String?, category: String?) async -> (rows: [[String: Any]], announced: Int) {
        let first = await orderedPage(type: type, page: 1, genre: genre, category: category)
        guard !first.rows.isEmpty else { return ([], first.total) }
        var rows = first.rows
        var seen = Set<String>()
        for e in first.rows { let k = str(e["id"]); if !k.isEmpty { seen.insert(k) } }
        let announced = first.total
        var pageCount = 400
        if first.total > 0 {
            let per = first.perPage > 0 ? first.perPage : max(1, first.rows.count)
            pageCount = min(max(1, Int(ceil(Double(first.total) / Double(per)))), 5000)
        }
        var window = 8
        var page = 2
        while page <= pageCount {
            if Task.isCancelled { break }
            let last = min(page + window - 1, pageCount)
            let start = Date()
            let results: [PageResult] = await withTaskGroup(of: PageResult.self) { group in
                for p in page...last {
                    group.addTask { await self.orderedPage(type: type, page: p, genre: genre, category: category) }
                }
                var out: [PageResult] = []
                for await r in group { out.append(r) }
                return out
            }
            let elapsed = Date().timeIntervalSince(start)
            if elapsed > 8 { window = max(1, window / 4) }
            else if elapsed > 5 && window > 2 { window = max(2, window / 2) }
            else if elapsed < 1.5 && window < 8 { window += 1 }

            if results.allSatisfy({ $0.rows.isEmpty }) { break }
            var added = 0
            for r in results.sorted(by: { $0.page < $1.page }) {
                for e in r.rows {
                    let k = str(e["id"])
                    let key = k.isEmpty ? str(e["cmd"]) : k
                    if key.isEmpty || seen.contains(key) { continue }
                    seen.insert(key)
                    rows.append(e)
                    added += 1
                }
            }
            if let ann = results.first(where: { $0.total > 0 && $0.perPage > 0 }) {
                let needed = Int(ceil(Double(ann.total) / Double(max(1, ann.perPage))))
                pageCount = min(max(needed, 1), 5000)
            }
            if added == 0 { break }
            page = last + 1
        }
        return (rows, announced)
    }

    /// Même chose que `pagedRows` mais renvoie chaque paquet de pages dès
    /// qu'il est reçu : l'écran peut afficher les films/séries au fur et à mesure.
    private func pagedRowsStreaming(type: String, genre: String?, category: String?,
                                    onRows: (([[String: Any]]) -> Void)?) async -> (rows: [[String: Any]], announced: Int) {
        let first = await orderedPage(type: type, page: 1, genre: genre, category: category)
        guard !first.rows.isEmpty else { return ([], first.total) }
        var rows = first.rows
        var seen = Set<String>()
        for e in first.rows { let k = str(e["id"]); if !k.isEmpty { seen.insert(k) } }
        onRows?(first.rows)
        let announced = first.total
        var pageCount = 400
        if first.total > 0 {
            let per = first.perPage > 0 ? first.perPage : max(1, first.rows.count)
            pageCount = min(max(1, Int(ceil(Double(first.total) / Double(per)))), 5000)
        }
        var window = 8
        var page = 2
        while page <= pageCount {
            if Task.isCancelled { break }
            let last = min(page + window - 1, pageCount)
            let start = Date()
            let results: [PageResult] = await withTaskGroup(of: PageResult.self) { group in
                for p in page...last {
                    group.addTask { await self.orderedPage(type: type, page: p, genre: genre, category: category) }
                }
                var out: [PageResult] = []
                for await r in group { out.append(r) }
                return out
            }
            let elapsed = Date().timeIntervalSince(start)
            if elapsed > 8 { window = max(1, window / 4) }
            else if elapsed > 5 && window > 2 { window = max(2, window / 2) }
            else if elapsed < 1.5 && window < 8 { window += 1 }
            if results.allSatisfy({ $0.rows.isEmpty }) { break }
            var added = 0
            var batch: [[String: Any]] = []
            for r in results.sorted(by: { $0.page < $1.page }) {
                for e in r.rows {
                    let k = str(e["id"])
                    let key = k.isEmpty ? str(e["cmd"]) : k
                    if key.isEmpty || seen.contains(key) { continue }
                    seen.insert(key)
                    rows.append(e)
                    batch.append(e)
                    added += 1
                }
            }
            if !batch.isEmpty { onRows?(batch) }
            if let ann = results.first(where: { $0.total > 0 && $0.perPage > 0 }) {
                let needed = Int(ceil(Double(ann.total) / Double(max(1, ann.perPage))))
                pageCount = min(max(needed, 1), 5000)
            }
            if added == 0 { break }
            page = last + 1
        }
        return (rows, announced)
    }

    private func fallbackGenresStreaming(type: String, genres: [Genre], mode: String,
                                         ingest: @escaping ([[String: Any]], String) -> Void) async {
        let ids = genres.map { $0.id }
        let list = ids.isEmpty ? (1...30).map { "\($0)" } : ids
        var index = 0
        let limit = min(list.count, 60)
        while index < limit {
            if Task.isCancelled { break }
            let slice = Array(list[index..<min(index + 6, limit)])
            let packs: [[[String: Any]]] = await withTaskGroup(of: [[String: Any]].self) { group in
                for cid in slice {
                    group.addTask {
                        var r = await self.pagedRows(type: type, genre: nil, category: cid).rows
                        if r.isEmpty { r = await self.pagedRows(type: type, genre: cid, category: nil).rows }
                        return r
                    }
                }
                var out: [[[String: Any]]] = []
                for await p in group { out.append(p) }
                return out
            }
            for p in packs { ingest(p, mode) }
            index += slice.count
        }
    }

    func loadChannels(tvGenres: [Genre]) async -> [TVChannel] {
        await ensureSession()
        var rows: [[String: Any]] = []
        if let js = await call(["type": "itv", "action": "get_all_channels"]) {
            rows = rowsFrom(js)
        }
        if rows.isEmpty {
            rows = (await pagedRows(type: "itv", genre: "*", category: nil)).rows
        }
        if rows.isEmpty, !tvGenres.isEmpty {
            var merged: [[String: Any]] = []
            var seen = Set<String>()
            var idx = 0
            let list = tvGenres.map { $0.id }
            while idx < min(list.count, 80) && merged.count < 5000 {
                let slice = Array(list[idx..<min(idx + 6, min(list.count, 80))])
                let packs: [[[String: Any]]] = await withTaskGroup(of: [[String: Any]].self) { group in
                    for gid in slice {
                        group.addTask { await self.pagedRows(type: "itv", genre: gid, category: nil).rows }
                    }
                    var out: [[[String: Any]]] = []
                    for await p in group { out.append(p) }
                    return out
                }
                for p in packs {
                    for e in p {
                        let k = str(e["id"]).isEmpty ? str(e["cmd"]) : str(e["id"])
                        if k.isEmpty || seen.contains(k) { continue }
                        seen.insert(k)
                        merged.append(e)
                    }
                }
                idx += slice.count
            }
            rows = merged
        }

        var nowMap: [String: EPGProgram] = [:]
        if let epgJs = await call(["type": "itv", "action": "get_epg_info", "period": "3"]) {
            let d = dict(dict(epgJs)["data"])
            for (k, v) in d {
                if let p = v as? [String: Any], let pr = program(p) { nowMap[k] = pr }
            }
        }

        return rows.enumerated().map { (i, c) -> TVChannel in
            let id = str(c["id"]).isEmpty ? "\(i)" : str(c["id"])
            let genre = str(c["genre_id"]).isEmpty ? str(c["tv_genre_id"]) : str(c["genre_id"])
            let archive = str(c["archive"]) == "1" || num(c["tv_archive_duration"]) > 0
            var logo = str(c["logo"]).isEmpty ? str(c["tv_genre_id"]) : str(c["logo"])
            if logo.isEmpty { logo = str(c["logo_big"]) }
            return TVChannel(id: id, name: str(c["name"]), logoText: "",
                             logo: absoluteImage(logo), genreId: genre, archive: archive,
                             cmd: str(c["cmd"]), epgNow: nowMap[id])
        }
    }

    func tvEpg(_ channelId: String) async -> [EPGProgram] {
        await ensureSession()
        var list = await fetchShortEpg(channelId)
        if list.isEmpty {
            token = ""
            _ = try? await sharedConnect()
            list = await fetchShortEpg(channelId)
        }
        return list
    }

    private func fetchShortEpg(_ channelId: String) async -> [EPGProgram] {
        guard let js = await call(["type": "itv", "action": "get_short_epg", "ch_id": channelId, "size": "10"]) else { return [] }
        var out: [EPGProgram] = []
        func collect(_ any: Any?) {
            if let l = any as? [[String: Any]] {
                for p in l { if let pr = program(p) { out.append(pr) } }
            } else if let d = any as? [String: Any] {
                if let data = d["data"] { collect(data) }
                else {
                    for (_, v) in d { collect(v) }
                }
            }
        }
        collect(js)
        if out.isEmpty, let jsData = js as? [[String: Any]] {
            out = jsData.compactMap(program)
        }
        // Dédoublonne par horaire de début.
        var seen = Set<Double>()
        let unique = out.sorted { $0.start < $1.start }.filter { seen.insert($0.start).inserted }
        return unique
    }

    // MARK: - VOD / Séries

    private func absoluteImage(_ raw: String) -> String? {
        var value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.isEmpty { return nil }
        value = value.replacingOccurrences(of: "\\/", with: "/")
        if value.lowercased().hasPrefix("http") { return value }
        if value.hasPrefix("//") { return "http:" + value }
        if value.hasPrefix("/") { return base + value }
        return base + "/" + value
    }

    private func artwork(_ e: [String: Any]) -> String? {
        let keys = ["poster", "poster_path", "cover_big", "cover_big_uri", "cover", "movie_image", "pic", "screenshot_uri", "screenshot_big", "screenshot", "logo", "icon", "image"]
        for k in keys {
            if let v = absoluteImage(str(e[k])) { return v }
        }
        if let seasons = e["seasons"] as? [[String: Any]] {
            for s in seasons {
                for k in keys {
                    if let v = absoluteImage(str(s[k])) { return v }
                }
            }
        }
        return nil
    }

    private func catalogItem(_ e: [String: Any], section: String) -> CatalogItem? {
        let id = str(e["id"])
        var name = str(e["name"])
        if name.isEmpty { name = str(e["o_name"]) }
        guard !id.isEmpty || !name.isEmpty else { return nil }
        if name.isEmpty { name = "Sans titre" }
        var year: Int? = nil
        let y = Int(num(e["year"]))
        if y > 1900 { year = y }
        let genresStr = str(e["genres_str"])
        let genres = genresStr.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        var badges: [String] = []
        if str(e["censored"]) == "1" { badges.append("ADULT") }
        let r = str(e["rating_imdb"])
        if !r.isEmpty { badges.append("★ " + r) }
        var cmd = str(e["cmd"])
        if cmd.isEmpty, let cmds = e["cmds"] as? [[String: Any]], let first = cmds.first {
            cmd = str(first["url"])
        }
        if cmd.isEmpty, section == "vod", !id.isEmpty {
            cmd = "/media/\(id).mpg"
        }
        let poster = artwork(e)
        let provider = str(e["category_id"]).isEmpty ? str(e["category"]) : str(e["category_id"])
        var added: Int? = nil
        for k in ["added", "added_at", "date", "created_at"] {
            if let v = e[k], let ts = parseAddedDate(v) { added = ts; break }
        }
        return CatalogItem(id: id.isEmpty ? name : id, name: name, year: year,
                           age: str(e["age"]).isEmpty ? str(e["rating_mpaa"]) : str(e["age"]),
                           genres: genres, badges: badges,
                           rating: r.isEmpty ? nil : r,
                           duration: Int(num(e["time"])) > 0 ? Int(num(e["time"])) : nil,
                           poster: poster, fanart: poster,
                           director: str(e["director"]), cast: str(e["actors"]),
                           desc: str(e["description"]), cmd: cmd, seasons: [], provider: provider, added: added)
    }

    private func rowsAllGenres(type: String, genres: [Genre], progress: ((Int) -> Void)? = nil) async -> [[String: Any]] {
        var rows: [[String: Any]] = []
        var seen = Set<String>()

        func merge(_ list: [[String: Any]]) {
            for e in list {
                let k = str(e["id"]).isEmpty ? str(e["name"]) : str(e["id"])
                if k.isEmpty || seen.contains(k) { continue }
                seen.insert(k)
                rows.append(e)
            }
        }

        let main = await pagedRows(type: type, genre: "*", category: nil)
        merge(main.rows)
        progress?(rows.count)
        let announced = main.announced
        if main.rows.isEmpty {
            merge((await pagedRows(type: type, genre: nil, category: "*")).rows)
            progress?(rows.count)
        }
        if rows.isEmpty || (announced > 0 && rows.count < announced) {
            let ids = genres.map { $0.id }
            let list = ids.isEmpty ? (1...30).map { "\($0)" } : ids
            var index = 0
            let limit = min(list.count, 60)
            while index < limit {
                if Task.isCancelled { break }
                if announced > 0, rows.count >= announced { break }
                let slice = Array(list[index..<min(index + 6, limit)])
                let packs: [[[String: Any]]] = await withTaskGroup(of: [[String: Any]].self) { group in
                    for cid in slice {
                        group.addTask {
                            var r = await self.pagedRows(type: type, genre: nil, category: cid).rows
                            if r.isEmpty {
                                r = await self.pagedRows(type: type, genre: cid, category: nil).rows
                            }
                            return r
                        }
                    }
                    var out: [[[String: Any]]] = []
                    for await p in group { out.append(p) }
                    return out
                }
                for p in packs { merge(p) }
                index += slice.count
                progress?(rows.count)
            }
        }
        return rows
    }

    func loadCatalog(section: String, genres: [Genre], progress: ((Int) -> Void)? = nil,
                     onBatch: (([CatalogItem]) -> Void)? = nil) async -> [CatalogItem] {
        await ensureSession()
        var seenRows = Set<String>()
        var seenItems = Set<String>()
        var result: [CatalogItem] = []
        var pending: [CatalogItem] = []

        func flush() {
            if !pending.isEmpty, let cb = onBatch {
                let b = pending
                pending = []
                cb(b)
            }
        }

        func ingest(_ rows: [[String: Any]], _ mode: String) {
            for e in rows {
                let k = str(e["id"]).isEmpty ? str(e["name"]) : str(e["id"])
                if k.isEmpty || seenRows.contains(k) { continue }
                seenRows.insert(k)
                let isS = Int(num(e["is_series"])) == 1
                if mode == "vod" && isS { continue }
                if mode == "seriesFromVod" && !isS { continue }
                let itemSection = mode == "vod" ? "vod" : "series"
                guard let it = catalogItem(e, section: itemSection), !seenItems.contains(it.id) else { continue }
                seenItems.insert(it.id)
                result.append(it)
                pending.append(it)
            }
            progress?(result.count)
            flush()
        }

        if section == "vod" {
            let main = await pagedRowsStreaming(type: "vod", genre: "*", category: nil) { ingest($0, "vod") }
            if main.rows.isEmpty {
                _ = await pagedRowsStreaming(type: "vod", genre: nil, category: "*") { ingest($0, "vod") }
            }
            if result.isEmpty || (main.announced > 0 && result.count < main.announced) {
                await fallbackGenresStreaming(type: "vod", genres: genres, mode: "vod", ingest: ingest)
            }
            return result
        }

        let main = await pagedRowsStreaming(type: "series", genre: "*", category: nil) { ingest($0, "series") }
        if main.rows.isEmpty {
            _ = await pagedRowsStreaming(type: "series", genre: nil, category: "*") { ingest($0, "series") }
        }
        if result.isEmpty || (main.announced > 0 && result.count < main.announced) {
            await fallbackGenresStreaming(type: "series", genres: genres, mode: "series", ingest: ingest)
        }
        if result.isEmpty {
            let vod = await pagedRowsStreaming(type: "vod", genre: "*", category: nil) { ingest($0, "seriesFromVod") }
            if vod.rows.isEmpty {
                _ = await pagedRowsStreaming(type: "vod", genre: nil, category: "*") { ingest($0, "seriesFromVod") }
            }
            if result.isEmpty {
                await fallbackGenresStreaming(type: "vod", genres: [], mode: "seriesFromVod", ingest: ingest)
            }
        }
        return result
    }

    // MARK: - Catalogue VOD / séries page par page (comme STBEmu)

    struct CatalogPage {
        var items: [CatalogItem] = []
        var total: Int = 0
        var perPage: Int = 0
    }

    /// Variante de requête qui a répondu pour un couple type|genre : certains
    /// portails n'acceptent que `genre`, d'autres que `category`, d'autres
    /// refusent `genre=*`. On la mémorise pour ne pas refaire les essais à
    /// chaque page.
    private var pagedVariants: [String: Int] = [:]

    /// Une page de `get_ordered_list` pour les films ou les séries : c'est le
    /// portail qui pagine (souvent 14 titres par page) et on ne demande QUE
    /// les pages regardées. Télécharger les 27 000 films au moment de l'import
    /// prenait des heures et saturait le portail.
    func catalogPage(section: String, genre: String, page: Int, search: String = "") async -> CatalogPage {
        await ensureSession()
        let type = section == "series" ? "series" : "vod"
        let base: [String: String] = [
            "type": type, "action": "get_ordered_list", "p": "\(page)",
            "sortby": "added", "movie_id": "0", "season_id": "0", "episode_id": "0",
            "fav": "0", "hd": "0", "not_ended": "0"
        ]
        var essais: [[String: String]] = []
        if genre.isEmpty {
            essais = [base]
        } else if genre == "*" {
            var a = base; a["genre"] = "*"; a["category"] = "*"
            var b = base; b["genre"] = "*"
            var c = base; c["category"] = "*"
            essais = [a, b, c, base]
        } else {
            var a = base; a["genre"] = genre; a["category"] = genre
            var b = base; b["category"] = genre
            var c = base; c["genre"] = genre
            essais = [a, b, c]
        }
        if !search.isEmpty {
            essais = essais.map { e in
                var v = e
                v["search"] = search
                return v
            }
        }

        func extraire(_ js: Any?) -> CatalogPage {
            var out = CatalogPage()
            guard let js else { return out }
            let d = dict(js)
            out.total = Int(num(d["total_items"]))
            out.perPage = Int(num(d["max_page_items"]))
            var vus = Set<String>()
            for e in rowsFrom(js) {
                let isS = Int(num(e["is_series"])) == 1
                if type == "vod" && isS { continue }
                guard let it = catalogItem(e, section: section), !vus.contains(it.id) else { continue }
                vus.insert(it.id)
                out.items.append(it)
            }
            return out
        }

        let cle = "\(type)|\(genre)|\(search.isEmpty ? "0" : "1")"
        var ordre: [Int]
        if let connu = pagedVariants[cle], connu < essais.count {
            ordre = [connu] + (0..<essais.count).filter { $0 != connu }
        } else {
            ordre = Array(0..<essais.count)
        }
        var resultat = CatalogPage()
        for (rang, i) in ordre.enumerated() {
            if Task.isCancelled { break }
            let res = extraire(await call(essais[i]))
            if !res.items.isEmpty || res.total > 0 {
                resultat = res
                pagedVariants[cle] = i
                break
            }
            // Une page suivante vide ne relance pas les variantes : seule la
            // première page sert à découvrir le bon paramètre.
            if page > 1 && rang == 0 { break }
        }
        // Séries : certains portails ignorent sortby=added et ne rendent rien.
        if resultat.items.isEmpty, page == 1, type == "series", search.isEmpty {
            for i in 0..<essais.count {
                var v = essais[i]
                v["sortby"] = "number"
                let res = extraire(await call(v))
                if !res.items.isEmpty || res.total > 0 {
                    resultat = res
                    break
                }
            }
        }
        return resultat
    }

    // MARK: - Séries : saisons et épisodes

    func seriesInfo(_ item: CatalogItem) async -> CatalogItem {
        await ensureSession()
        var out = item
        var seasons: [Season] = []

        // 1) Méthode Ministra classique : get_series_info
        if let js = await call(["type": "series", "action": "get_series_info", "series_id": item.id]) {
            let root = dict(js)
            let d = dict(root["data"])
            if !d.isEmpty {
                if let n = catalogItem(d, section: "series") {
                    if out.desc.isEmpty { out.desc = n.desc }
                    if out.poster == nil { out.poster = n.poster }
                    if out.year == nil { out.year = n.year }
                    if out.cast.isEmpty { out.cast = n.cast }
                    if out.director.isEmpty { out.director = n.director }
                }
            }
            let rawSeasons = (root["seasons"] as? [[String: Any]]) ?? (d["seasons"] as? [[String: Any]]) ?? []
            for (i, s) in rawSeasons.enumerated() {
                let number = Int(num(s["season_number"])) > 0 ? Int(num(s["season_number"])) : i + 1
                let rawEps = (s["episodes"] as? [[String: Any]]) ?? (s["series"] as? [[String: Any]]) ?? []
                let eps: [Episode] = rawEps.enumerated().map { idx, e in
                    let nm = str(e["name"])
                    let cmd = str(e["cmd"])
                    let epNum = Int(num(e["episode_id"])) > 0 ? Int(num(e["episode_id"]))
                        : (Int(num(e["series_number"])) > 0 ? Int(num(e["series_number"])) : idx + 1)
                    let streamId = str(e["stream_id"])
                    let title = nm.isEmpty ? "\(item.name) — S\(number) Épisode \(epNum)" : "\(item.name) — S\(number) \(nm)"
                    let ident = streamId.isEmpty
                        ? "\(item.id)-s\(number)-e\(epNum)"
                        : "\(item.id)-s\(number)-e\(epNum)-\(streamId)"
                    return Episode(id: ident, title: title,
                                   duration: Int(num(e["time"])) > 0 ? Int(num(e["time"])) : nil,
                                   cmd: cmd,
                                   streamId: streamId.isEmpty ? nil : streamId,
                                   numero: epNum)
                }
                if !eps.isEmpty { seasons.append(Season(number: number, episodes: eps)) }
            }
        }

        // 2) Portails qui servent les saisons comme une liste ordonnée
        if seasons.isEmpty {
            let saisonsRows = await orderedListRows(type: "series", extra: ["movie_id": item.id, "season_id": "0", "episode_id": "0"])
            let lignesSaison = saisonsRows.filter { ligneEstUneSaison($0) }
            if saisonsRows.count > 60 {
                // Liste plate : la réponse contient déjà les épisodes
                let eps = episodesFrom(saisonsRows, seriesName: item.name, season: 1, seriesId: item.id)
                if !eps.isEmpty { seasons = [Season(number: 1, episodes: eps)] }
            } else if !lignesSaison.isEmpty {
                // Chaque ligne est une saison : season_id = son numéro. On
                // charge les épisodes de chaque saison en parallèle (un seul
                // aller-retour par saison, chargement rapide).
                let cible = lignesSaison
                let resultats = await withTaskGroup(of: (Int, [Episode]).self) { groupe in
                    for (i, s) in cible.enumerated() {
                        let numero = numeroSaison(s, defaut: i + 1)
                        groupe.addTask { [self] in
                            let rows = await orderedListRows(type: "series", extra: ["movie_id": item.id, "season_id": "\(numero)", "episode_id": "0"])
                            // Portails qui renvoient encore les saisons : on ne
                            // garde que les vraies lignes d'épisode.
                            let epRows = rows.filter { !ligneEstUneSaison($0) || numeroEp($0) > 0 }
                            let eps = episodesFrom(epRows.isEmpty ? rows : epRows,
                                                   seriesName: item.name, season: numero, seriesId: item.id)
                            return (numero, eps)
                        }
                    }
                    var out: [(Int, [Episode])] = []
                    for await r in groupe { out.append(r) }
                    return out
                }
                for (numero, eps) in resultats.sorted(by: { $0.0 < $1.0 }) {
                    if !eps.isEmpty { seasons.append(Season(number: numero, episodes: eps)) }
                }
            } else {
                // Dernier recours : une seule saison d'épisodes.
                let eps = episodesFrom(saisonsRows, seriesName: item.name, season: 1, seriesId: item.id)
                if !eps.isEmpty { seasons = [Season(number: 1, episodes: eps)] }
            }
        }

        out.seasons = seasons.sorted { $0.number < $1.number }
        return out
    }

    private func orderedListRows(type: String, extra: [String: String]) async -> [[String: Any]] {
        var all: [[String: Any]] = []
        var seen = Set<String>()
        var page = 1
        while page <= 30 {
            var params: [String: String] = ["type": type, "action": "get_ordered_list", "p": "\(page)"]
            for (k, v) in extra { params[k] = v }
            guard let js = await call(params) else { break }
            let rows = rowsFrom(js)
            if rows.isEmpty { break }
            var added = 0
            for e in rows {
                // Les épisodes d'une même saison partagent le même « id » (celui
                // de la saison) : stream_id / episode_id les distinguent, sinon
                // la pagination s'arrêtait et perdait les derniers épisodes.
                let flux = str(e["stream_id"])
                let epId = str(e["episode_id"])
                let k: String
                if !flux.isEmpty {
                    k = "s" + flux
                } else if !epId.isEmpty {
                    k = str(e["id"]) + "|" + epId
                } else {
                    k = str(e["id"]).isEmpty ? str(e["cmd"]) : str(e["id"])
                }
                if k.isEmpty || seen.contains(k) { continue }
                seen.insert(k)
                all.append(e)
                added += 1
            }
            if added == 0 { break }
            page += 1
        }
        return all
    }

    private func ligneEstUneSaison(_ e: [String: Any]) -> Bool {
        if Int(num(e["is_season"])) == 1 { return true }
        if Int(num(e["is_episode"])) == 1 { return false }
        if Int(num(e["episode_id"])) == 0 { return true }
        return false
    }

    private func numeroSaison(_ e: [String: Any], defaut: Int) -> Int {
        let sid = Int(num(e["season_id"]))
        if sid > 0 { return sid }
        let sn = Int(num(e["season_number"]))
        if sn > 0 { return sn }
        return defaut
    }

    private func numeroEp(_ e: [String: Any]) -> Int {
        let ep = Int(num(e["episode_id"]))
        if ep > 0 { return ep }
        return Int(num(e["series_number"]))
    }

    private func episodesFrom(_ rows: [[String: Any]], seriesName: String, season: Int, seriesId: String) -> [Episode] {
        var out: [Episode] = []
        for (idx, e) in rows.enumerated() {
            let nm = str(e["name"])
            let cmd = str(e["cmd"])
            if nm.isEmpty && cmd.isEmpty { continue }
            let epNum = numeroEp(e) > 0 ? numeroEp(e) : idx + 1
            let streamId = str(e["stream_id"])
            let duration = Int(num(e["time"])) > 0 ? Int(num(e["time"])) : nil
            let title = nm.isEmpty ? "\(seriesName) — S\(season) Épisode \(epNum)" : "\(seriesName) — S\(season) \(nm)"
            let ident = streamId.isEmpty
                ? "\(seriesId)-s\(season)-e\(epNum)"
                : "\(seriesId)-s\(season)-e\(epNum)-\(streamId)"
            out.append(Episode(id: ident, title: title, duration: duration, cmd: cmd,
                               streamId: streamId.isEmpty ? nil : streamId, numero: epNum))
        }
        return out.sorted { ($0.numero ?? 0) < ($1.numero ?? 0) }
    }

    // MARK: - Résolution du lien de lecture

    private struct LinkReply {
        var url = ""
        var id = ""
    }

    private func askLink(action: String, cmd: String, id: String, type: String) async -> LinkReply {
        var params: [String: String] = ["type": type, "action": action]
        if id.isEmpty {
            params["cmd"] = cmd
            params["series"] = "0"
            params["cat_id"] = ""
        } else {
            params["id"] = id
            params["cmd"] = ""
            params["series"] = ""
            params["cat_id"] = ""
        }
        params["forced_storage"] = ""
        params["disable_ad"] = "0"
        params["download"] = "0"
        params["force_ch_link_check"] = ""
        var reply = LinkReply()
        guard let js = await call(params) else { return reply }
        let d = dict(js)
        for key in ["cmd", "link", "url"] {
            let raw = str(d[key])
            if let clean = StreamAddress.normalize(raw) {
                reply.url = clean
                return reply
            }
            let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if value.hasPrefix("/") && value.count > 1 {
                reply.url = base + value
                return reply
            }
            let lower = value.lowercased()
            if lower.hasPrefix("media/") || lower.hasPrefix("vod/") || lower.hasPrefix("series/") {
                reply.url = base + "/" + value
                return reply
            }
        }
        let rid = str(d["id"])
        if !rid.isEmpty { reply.id = rid }
        if reply.url.isEmpty, reply.id.isEmpty {
            if let root = StreamAddress.normalize(d["cmd"] as? String ?? "") {
                reply.url = root
            }
        }
        return reply
    }

    func link(section: String, item: CatalogItem) async -> ResolvedStream? {
        await ensureSession()
        let type: String
        switch section {
        case "tv", "live": type = "itv"
        case "series": type = "series"
        default: type = "vod"
        }
        let cmd = item.cmd.trimmingCharacters(in: .whitespacesAndNewlines)
        let clean = StreamAddress.normalize(cmd) ?? cmd.replacingOccurrences(of: "ffmpeg", with: "").trimmingCharacters(in: .whitespaces)
        var headers = PlaybackIdentity(mac: mac, token: token, base: base).headers

        if type == "itv", let direct = StreamAddress.normalize(clean), !clean.contains("localhost/ch/") {
            return ResolvedStream(url: direct, headers: headers)
        }

        var forms: [String] = []
        if !cmd.isEmpty { forms.append(cmd) }
        if !clean.isEmpty, clean != cmd { forms.append(clean) }
        if type != "itv", !item.id.isEmpty { forms.append("/media/\(item.id).mpg") }

        for pass in 0..<2 {
            let jetonActuel = token
            if pass == 1 || jetonActuel.isEmpty {
                // N'efface le jeton que s'il n'a pas déjà été renouvelé par une
                // autre tâche entre-temps.
                etatLock.lock()
                if _token == jetonActuel { _token = "" }
                etatLock.unlock()
                _ = try? await sharedConnect()
                headers = PlaybackIdentity(mac: mac, token: token, base: base).headers
            }
            for form in forms {
                for action in ["create_link", "get_link"] {
                    let reply = await askLink(action: action, cmd: form, id: "", type: type)
                    if !reply.url.isEmpty { return ResolvedStream(url: reply.url, headers: headers) }
                    if !reply.id.isEmpty {
                        let second = await askLink(action: "get_link", cmd: "", id: reply.id, type: type)
                        if !second.url.isEmpty { return ResolvedStream(url: second.url, headers: headers) }
                    }
                }
            }
        }

        // Portails « PremiumProxy » (et similaires) : create_link en type vod
        // accepte la cmd de la saison et renvoie un lien de flux ; on remplace
        // le numéro de flux par celui de l'épisode demandé (stream_id).
        if type == "series", let cmdForm = forms.first {
            let reply = await askLink(action: "create_link", cmd: cmdForm, id: "", type: "vod")
            if !reply.url.isEmpty {
                return ResolvedStream(url: adapteFluxEpisode(reply.url, streamId: item.streamId), headers: headers)
            }
            if !reply.id.isEmpty {
                let second = await askLink(action: "get_link", cmd: "", id: reply.id, type: "vod")
                if !second.url.isEmpty {
                    return ResolvedStream(url: adapteFluxEpisode(second.url, streamId: item.streamId), headers: headers)
                }
            }
        }

        if type == "itv", let direct = StreamAddress.normalize(clean) {
            return ResolvedStream(url: direct, headers: headers)
        }
        if let direct = StreamAddress.normalize(cmd) {
            return ResolvedStream(url: direct, headers: headers)
        }
        return nil
    }

    /// Remplace le nom du fichier de flux (« 9715.mkv ») par le stream_id de
    /// l'épisode dans le même dossier, en gardant le play_token de l'URL.
    private func adapteFluxEpisode(_ url: String, streamId: String?) -> String {
        guard let sid = streamId, !sid.isEmpty, var comps = URLComponents(string: url) else { return url }
        var chemin = comps.path
        guard let dernier = chemin.split(separator: "/").last.map(String.init), !dernier.isEmpty else { return url }
        guard let premier = dernier.unicodeScalars.first,
              CharacterSet.decimalDigits.contains(premier) else { return url }
        let ext: String = {
            if let point = dernier.firstIndex(of: ".") { return String(dernier[point...]) }
            return ""
        }()
        let prefixe = String(chemin.dropLast(dernier.count))
        chemin = prefixe + sid + ext
        comps.path = chemin
        return comps.url?.absoluteString ?? url
    }
}
