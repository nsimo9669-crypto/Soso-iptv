import Foundation

private func urlEncode(_ s: String) -> String {
    s.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? s
}

private func asDict(_ a: Any?) -> [String: Any] {
    (a as? [String: Any]) ?? [:]
}

private func asStr(_ a: Any?) -> String? {
    if let s = a as? String { return s }
    if let n = a as? NSNumber { return n.stringValue }
    return nil
}

private func decodeB64(_ s: String) -> String {
    if let data = Data(base64Encoded: s, options: .ignoreUnknownCharacters),
       let txt = String(data: data, encoding: .utf8), !txt.isEmpty {
        return txt
    }
    return s
}

// MARK: - Xtream Codes (player_api.php)

final class XtreamClient {
    let base: String
    let user: String
    let pass: String

    private static let session: URLSession = {
        let c = URLSessionConfiguration.default
        c.timeoutIntervalForRequest = 120
        c.timeoutIntervalForResource = 300
        c.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: c)
    }()

    init(base: String, user: String, pass: String) {
        var b = base.trimmingCharacters(in: .whitespacesAndNewlines)
        while b.hasSuffix("/") { b.removeLast() }
        if !b.lowercased().hasPrefix("http") { b = "http://" + b }
        self.base = b
        self.user = user
        self.pass = pass
    }

    convenience init(source: Source) {
        var base = source.url.trimmingCharacters(in: .whitespacesAndNewlines)
        var user = source.user
        var pass = source.pass
        if let comps = URLComponents(string: base), let scheme = comps.scheme, let host = comps.host {
            if let u = comps.queryItems?.first(where: { $0.name == "username" })?.value, !u.isEmpty { user = u }
            if let p = comps.queryItems?.first(where: { $0.name == "password" })?.value, !p.isEmpty { pass = p }
            let path = comps.path.lowercased()
            if path.contains("player_api.php") || path.contains("get.php") || path.contains("portal.php") || !path.isEmpty {
                var root = scheme + "://" + host
                if let port = comps.port { root += ":\(port)" }
                base = root
            }
        }
        self.init(base: base, user: user, pass: pass)
    }

    /// Reconnaît un lien de playlist Xtream (`get.php?username=…&password=…`
    /// ou `player_api.php`) : on passe alors par l'API JSON (rapide, avec VOD
    /// et séries) au lieu de télécharger une gigantesque liste M3U.
    static func fromPlaylistURL(_ raw: String) -> XtreamClient? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let comps = URLComponents(string: text),
              let scheme = comps.scheme, let host = comps.host else { return nil }
        let path = comps.path.lowercased()
        guard path.contains("get.php") || path.contains("player_api.php") else { return nil }
        let items = comps.queryItems ?? []
        guard let user = items.first(where: { $0.name == "username" })?.value, !user.isEmpty,
              let pass = items.first(where: { $0.name == "password" })?.value, !pass.isEmpty else { return nil }
        var root = scheme + "://" + host
        if let port = comps.port { root += ":\(port)" }
        return XtreamClient(base: root, user: user, pass: pass)
    }

    private func api(_ action: String, extra: String = "") async throws -> Any {
        var s = base + "/player_api.php?username=" + urlEncode(user) + "&password=" + urlEncode(pass)
        if !action.isEmpty { s += "&action=" + action }
        if !extra.isEmpty { s += "&" + extra }
        guard let url = URL(string: s) else { throw StalkerError.badURL }
        var req = URLRequest(url: url)
        req.timeoutInterval = 120
        let (data, _) = try await XtreamClient.session.data(for: req)
        return try JSONSerialization.jsonObject(with: data, options: [])
    }

    private func absolute(_ raw: String?) -> String? {
        guard let r = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !r.isEmpty else { return nil }
        if r.lowercased().hasPrefix("http") { return r }
        if r.hasPrefix("//") { return "http:" + r }
        if r.hasPrefix("/") { return base + r }
        return base + "/" + r
    }

    private func categories(_ action: String) async throws -> [Genre] {
        let js = try await api(action)
        let list = js as? [[String: Any]] ?? []
        return list.compactMap { g in
            guard let id = asStr(g["category_id"]), let t = g["category_name"] as? String else { return nil }
            return Genre(id: id, title: t)
        }
    }

    func liveCategories() async throws -> [Genre] { try await categories("get_live_categories") }
    func vodCategories() async throws -> [Genre] { try await categories("get_vod_categories") }
    func seriesCategories() async throws -> [Genre] { try await categories("get_series_categories") }

    func liveStreams() async throws -> [TVChannel] {
        let js = try await api("get_live_streams")
        let list = js as? [[String: Any]] ?? []
        return list.enumerated().map { i, c in
            let id = asStr(c["stream_id"]) ?? "\(i)"
            return TVChannel(id: id, name: (c["name"] as? String) ?? "", logoText: "",
                             logo: absolute(c["stream_icon"] as? String),
                             genreId: asStr(c["category_id"]) ?? "",
                             archive: false, cmd: id, epgNow: nil)
        }
    }

    func vodList() async -> [CatalogItem] {
        let js = (try? await api("get_vod_streams")) ?? []
        let list = js as? [[String: Any]] ?? []
        return list.map { c in
            let id = asStr(c["stream_id"]) ?? ""
            let name = (c["name"] as? String) ?? ""
            let genres = ((c["genre"] as? String) ?? "").split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            let rating = asStr(c["rating"])
            var year: Int? = nil
            if let y = Int(asStr(c["year"]) ?? "") { year = y }
            let icon = absolute(c["stream_icon"] as? String)
            return CatalogItem(id: id, name: name, year: year,
                               age: (c["rating_mpaa"] as? String) ?? "",
                               genres: genres, badges: [],
                               rating: (rating == nil || rating == "0") ? nil : rating,
                               duration: nil,
                               poster: icon, fanart: icon,
                               director: (c["director"] as? String) ?? "",
                               cast: (c["cast"] as? String) ?? "",
                               desc: (c["plot"] as? String) ?? "",
                               cmd: (c["container_extension"] as? String) ?? "mp4",
                               seasons: [],
                               provider: asStr(c["category_id"]) ?? "",
                               added: parseAddedDate(c["added"]))
        }
    }

    func seriesList() async -> [CatalogItem] {
        let js = (try? await api("get_series")) ?? []
        let list = js as? [[String: Any]] ?? []
        return list.map { c in
            let id = asStr(c["series_id"]) ?? ""
            let name = (c["name"] as? String) ?? ""
            let genres = ((c["genre"] as? String) ?? "").split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            var year: Int? = nil
            if let y = Int(asStr(c["year"]) ?? "") { year = y }
            let cover = absolute((c["cover"] as? String) ?? (c["stream_icon"] as? String))
            return CatalogItem(id: id, name: name, year: year,
                               age: (c["age"] as? String) ?? "",
                               genres: genres, badges: [],
                               rating: asStr(c["rating"]),
                               duration: nil,
                               poster: cover, fanart: cover,
                               director: "",
                               cast: (c["cast"] as? String) ?? "",
                               desc: (c["plot"] as? String) ?? "",
                               cmd: "",
                               seasons: [],
                               provider: asStr(c["category_id"]) ?? "",
                               added: parseAddedDate(c["added"] ?? c["last_modified"]))
        }
    }

    func seriesInfo(_ item: CatalogItem) async -> CatalogItem {
        var out = item
        guard let js = try? await api("get_series_info", extra: "series_id=" + urlEncode(item.id)) else { return out }
        let root = asDict(js)
        let info = asDict(root["info"])
        if out.desc.isEmpty, let plot = info["plot"] as? String { out.desc = plot }
        if out.cast.isEmpty, let cast = info["cast"] as? String { out.cast = cast }
        if out.director.isEmpty, let dir = info["director"] as? String { out.director = dir }
        if out.poster == nil, let cover = info["cover"] as? String { out.poster = absolute(cover) }
        var seasons: [Season] = []
        if let eps = root["episodes"] as? [String: Any] {
            for (key, value) in eps {
                let number = Int(key) ?? 1
                let list = value as? [[String: Any]] ?? []
                let parsed: [Episode] = list.enumerated().map { idx, e in
                    let eid = asStr(e["id"]) ?? "\(number)-\(idx)"
                    let title = (e["title"] as? String) ?? "Épisode \(idx + 1)"
                    let infoDict = asDict(e["info"])
                    let ext = (infoDict["container_extension"] as? String) ?? (e["container_extension"] as? String) ?? "mp4"
                    var dur: Int? = nil
                    if let d = infoDict["duration_secs"] as? NSNumber, d.doubleValue > 0 { dur = Int(d.doubleValue / 60) }
                    if let d = infoDict["duration_secs"] as? String, let v = Double(d), v > 0 { dur = Int(v / 60) }
                    return Episode(id: eid, title: "\(item.name) — S\(number) \(title)", duration: dur, cmd: ext)
                }
                if !parsed.isEmpty { seasons.append(Season(number: number, episodes: parsed)) }
            }
        }
        out.seasons = seasons.sorted { $0.number < $1.number }
        return out
    }

    func epg(streamId: String) async -> [EPGProgram] {
        guard let js = try? await api("get_short_epg", extra: "stream_id=" + streamId + "&limit=10") else { return [] }
        let d = asDict(js)
        let listings = d["epg_listings"] as? [[String: Any]] ?? []
        var out: [EPGProgram] = []
        let fmt = DateFormatter()
        fmt.dateFormat = "yyyy-MM-dd HH:mm:ss"
        for it in listings {
            let title = decodeB64((it["title"] as? String) ?? "")
            let desc = decodeB64((it["description"] as? String) ?? "")
            var start = Double(asStr(it["start_timestamp"]) ?? "0") ?? 0
            var stop = Double(asStr(it["stop_timestamp"]) ?? "0") ?? 0
            if start == 0, let s = it["start"] as? String, let dte = fmt.date(from: s) { start = dte.timeIntervalSince1970 }
            if stop == 0, let s = it["end"] as? String, let dte = fmt.date(from: s) { stop = dte.timeIntervalSince1970 }
            if stop <= start { stop = start + 1800 }
            if !title.isEmpty {
                out.append(EPGProgram(start: start, stop: stop, title: title, desc: desc))
            }
        }
        return out.sorted { $0.start < $1.start }
    }

    func linkURL(section: String, item: CatalogItem) -> URL? {
        let u = urlEncode(user)
        let p = urlEncode(pass)
        // Qualité maximale demandée au portail : sans ces paramètres, certains
        // serveurs Xtream servent la version sous-encodée (SD) de la chaîne
        // ou du film, même si l'abonnement autorise le HD/4K.
        let qualite = "?override=true&max_bitrate=0"
        if section == "tv" || section == "live" {
            return URL(string: base + "/live/" + u + "/" + p + "/" + item.id + ".m3u8" + qualite)
        }
        let ext = item.cmd.isEmpty ? "mp4" : item.cmd
        if section == "series" {
            return URL(string: base + "/series/" + u + "/" + p + "/" + item.id + "." + ext + qualite)
        }
        return URL(string: base + "/movie/" + u + "/" + p + "/" + item.id + "." + ext + qualite)
    }
}

// MARK: - Playlist M3U

struct M3uContent {
    var channels: [TVChannel] = []
    var vod: [CatalogItem] = []
    var genres: [Genre] = []
    var vodGenres: [Genre] = []
}

final class M3uClient {
    let urlString: String

    init(urlString: String) {
        self.urlString = urlString
    }

    private static let session: URLSession = {
        let c = URLSessionConfiguration.default
        c.timeoutIntervalForRequest = 60
        c.timeoutIntervalForResource = 300
        c.httpMaximumConnectionsPerHost = 6
        return URLSession(configuration: c)
    }()

    /// Télécharge et analyse la playlist en flux : les chaînes et les films
    /// sont publiés au fur et à mesure au lieu d'attendre la fin du fichier.
    func load(progress: ((M3uContent, Double) -> Void)? = nil) async throws -> M3uContent {
        guard let url = URL(string: urlString) else { throw StalkerError.badURL }
        var req = URLRequest(url: url)
        req.timeoutInterval = 60
        req.setValue("Mozilla/5.0 (AppleTV)", forHTTPHeaderField: "User-Agent")

        // Chemin rapide : lecture ligne par ligne.
        do {
            let (bytes, response) = try await M3uClient.session.bytes(for: req)
            if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
                throw StalkerError.message("Le serveur a répondu \(http.statusCode)")
            }
            let attendu = response.expectedContentLength
            let etat = M3uParseState()
            var recus: Int64 = 0
            var depuis = Date()
            var lignes = 0
            for try await ligne in bytes.lines {
                recus += Int64(ligne.utf8.count + 1)
                lignes += 1
                etat.consume(ligne)
                if let progress, lignes % 300 == 0 || Date().timeIntervalSince(depuis) > 0.25 {
                    depuis = Date()
                    let fraction = attendu > 0 ? min(0.96, Double(recus) / Double(attendu)) : 0.5
                    progress(etat.content(), fraction)
                }
            }
            let out = etat.content()
            guard !out.channels.isEmpty || !out.vod.isEmpty else {
                throw StalkerError.message("Playlist vide ou illisible")
            }
            progress?(out, 1.0)
            return out
        } catch let err as StalkerError {
            throw err
        } catch {
            // Repli (encodage exotique, serveur sans flux) : téléchargement complet.
            let (data, response) = try await M3uClient.session.data(for: req)
            if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
                throw StalkerError.message("Le serveur a répondu \(http.statusCode)")
            }
            let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) ?? ""
            let out = M3uClient.parseContent(text)
            guard !out.channels.isEmpty || !out.vod.isEmpty else {
                throw StalkerError.message("Playlist vide ou illisible")
            }
            progress?(out, 1.0)
            return out
        }
    }

    static func parseContent(_ text: String) -> M3uContent {
        let etat = M3uParseState()
        for raw in text.split(whereSeparator: { $0 == "\n" || $0 == "\r" }) {
            etat.consume(String(raw))
        }
        return etat.content()
    }

    static func attr(_ line: String, _ key: String) -> String? {
        let pattern = key + "=\""
        if let r = line.range(of: pattern) {
            let rest = line[r.upperBound...]
            if let q = rest.firstIndex(of: "\"") { return String(rest[..<q]) }
        }
        return nil
    }
}

/// Analyseur M3U incrémental : une ligne à la fois, sans recopier le fichier.
final class M3uParseState {
    private var channels: [TVChannel] = []
    private var vod: [CatalogItem] = []
    private var liveGroups: [String] = []
    private var vodGroups: [String] = []
    private var liveSet = Set<String>()
    private var vodSet = Set<String>()
    private var pending: (name: String, logo: String?, group: String)? = nil
    private var liveIndex = 0
    private var vodIndex = 0
    private static let videoExts: Set<String> = ["mp4", "mkv", "avi", "mov", "m4v", "webm", "flv", "wmv"]

    func consume(_ rawLigne: String) {
        let line = rawLigne.trimmingCharacters(in: .whitespacesAndNewlines)
        if line.isEmpty { return }
        if line.hasPrefix("#EXTINF") {
            let name = line.components(separatedBy: ",").last?.trimmingCharacters(in: .whitespaces) ?? ""
            let logo = M3uClient.attr(line, "tvg-logo")
            let group = M3uClient.attr(line, "group-title") ?? ""
            pending = (name, logo, group)
        } else if line.hasPrefix("#EXTGRP:") {
            let g = line.replacingOccurrences(of: "#EXTGRP:", with: "").trimmingCharacters(in: .whitespaces)
            if !g.isEmpty, var p = pending { p.group = g; pending = p }
        } else if !line.hasPrefix("#") {
            guard let p = pending else { return }
            pending = nil
            let gl = p.group.lowercased()
            // Extension sans URL(string:) : beaucoup plus rapide sur des
            // playlists de dizaines de milliers de lignes.
            var ext = ""
            if let point = line.lastIndex(of: ".") {
                let apres = line[line.index(after: point)...]
                if apres.count <= 5 { ext = apres.lowercased() }
            }
            let isSeriesGroup = gl.contains("serie") || gl.contains("série")
            let isVodGroup = gl.contains("vod") || gl.contains("film") || gl.contains("movie")
                || gl.contains("cinema") || gl.contains("cinéma") || gl.contains("show")
            let isVideoFile = M3uParseState.videoExts.contains(ext) && !line.lowercased().contains(".m3u8")
            let gid = p.group.isEmpty ? (isSeriesGroup || isVodGroup || isVideoFile ? "VOD" : "LIVE") : p.group
            if isSeriesGroup || isVodGroup || isVideoFile {
                vodIndex += 1
                if vodSet.insert(gid).inserted { vodGroups.append(gid) }
                vod.append(CatalogItem(id: "m3u-vod-\(vodIndex)", name: p.name, poster: p.logo,
                                       cmd: line, provider: gid))
            } else {
                liveIndex += 1
                if liveSet.insert(gid).inserted { liveGroups.append(gid) }
                channels.append(TVChannel(id: "m3u-\(liveIndex)", name: p.name, logoText: "",
                                          logo: p.logo, genreId: gid, archive: false,
                                          cmd: line, epgNow: nil))
            }
        }
    }

    func content() -> M3uContent {
        var out = M3uContent()
        out.channels = channels
        out.vod = vod
        out.genres = liveGroups.map { Genre(id: $0, title: $0) }
        out.vodGenres = vodGroups.map { Genre(id: $0, title: $0) }
        return out
    }
}
