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
    private var vodCache: [CatalogItem]?
    private var seriesCache: [CatalogItem]?

    init(source: Source) {
        var b = source.url.trimmingCharacters(in: .whitespacesAndNewlines)
        while b.hasSuffix("/") { b.removeLast() }
        if !b.lowercased().hasPrefix("http") { b = "http://" + b }
        base = b
        user = source.user
        pass = source.pass
    }

    private func api(_ action: String, extra: String = "") async throws -> Any {
        var s = base + "/player_api.php?username=" + urlEncode(user) + "&password=" + urlEncode(pass)
        if !action.isEmpty { s += "&action=" + action }
        if !extra.isEmpty { s += "&" + extra }
        guard let url = URL(string: s) else { throw StalkerError.badURL }
        var req = URLRequest(url: url)
        req.timeoutInterval = 25
        let (data, _) = try await URLSession.shared.data(for: req)
        return try JSONSerialization.jsonObject(with: data, options: [])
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
                             logo: c["stream_icon"] as? String,
                             genreId: asStr(c["category_id"]) ?? "",
                             archive: false, cmd: id, epgNow: nil)
        }
    }

    func vodList(catId: String) async -> [CatalogItem] {
        if vodCache == nil {
            let js = (try? await api("get_vod_streams")) ?? []
            let list = js as? [[String: Any]] ?? []
            vodCache = list.map { c in
                let id = asStr(c["stream_id"]) ?? ""
                let name = (c["name"] as? String) ?? ""
                let genres = ((c["genre"] as? String) ?? "").split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
                let rating = asStr(c["rating"])
                var year: Int? = nil
                if let y = Int(asStr(c["year"]) ?? "") { year = y }
                return CatalogItem(id: id, name: name, year: year,
                                   age: (c["rating_mpaa"] as? String) ?? "",
                                   genres: genres, badges: [],
                                   rating: (rating == nil || rating == "0") ? nil : rating,
                                   duration: nil,
                                   poster: c["stream_icon"] as? String,
                                   fanart: c["stream_icon"] as? String,
                                   director: (c["director"] as? String) ?? "",
                                   cast: (c["cast"] as? String) ?? "",
                                   desc: (c["plot"] as? String) ?? "",
                                   cmd: (c["container_extension"] as? String) ?? "mp4",
                                   seasons: [],
                                   provider: asStr(c["category_id"]) ?? "")
            }
        }
        let all = vodCache ?? []
        if catId == "*" || catId == "fav" { return all }
        return all.filter { $0.provider == catId }
    }

    func seriesList(catId: String) async -> [CatalogItem] {
        if seriesCache == nil {
            let js = (try? await api("get_series")) ?? []
            let list = js as? [[String: Any]] ?? []
            seriesCache = list.map { c in
                let id = asStr(c["series_id"]) ?? ""
                let name = (c["name"] as? String) ?? ""
                let genres = ((c["genre"] as? String) ?? "").split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
                var year: Int? = nil
                if let y = Int(asStr(c["year"]) ?? "") { year = y }
                return CatalogItem(id: id, name: name, year: year,
                                   age: (c["age"] as? String) ?? "",
                                   genres: genres, badges: [],
                                   rating: asStr(c["rating"]),
                                   duration: nil,
                                   poster: (c["cover"] as? String) ?? (c["stream_icon"] as? String),
                                   fanart: c["cover"] as? String,
                                   director: "",
                                   cast: (c["cast"] as? String) ?? "",
                                   desc: (c["plot"] as? String) ?? "",
                                   cmd: "",
                                   seasons: [],
                                   provider: asStr(c["category_id"]) ?? "")
            }
        }
        let all = seriesCache ?? []
        if catId == "*" || catId == "fav" { return all }
        return all.filter { $0.provider == catId }
    }

    func epg(streamId: String) async -> [EPGProgram] {
        guard let js = try? await api("get_short_epg", extra: "stream_id=" + streamId + "&limit=10") else { return [] }
        let d = asDict(js)
        let listings = d["epg_listings"] as? [[String: Any]] ?? []
        var out: [EPGProgram] = []
        for it in listings {
            let title = decodeB64((it["title"] as? String) ?? "")
            let desc = decodeB64((it["description"] as? String) ?? "")
            var start = Double(asStr(it["start_timestamp"]) ?? "0") ?? 0
            var stop = Double(asStr(it["stop_timestamp"]) ?? "0") ?? 0
            if start == 0, let s = it["start"] as? String {
                let f = DateFormatter()
                f.dateFormat = "yyyy-MM-dd HH:mm:ss"
                if let dte = f.date(from: s) { start = dte.timeIntervalSince1970 }
            }
            if stop == 0, let s = it["end"] as? String {
                let f = DateFormatter()
                f.dateFormat = "yyyy-MM-dd HH:mm:ss"
                if let dte = f.date(from: s) { stop = dte.timeIntervalSince1970 }
            }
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
        if section == "tv" {
            return URL(string: base + "/live/" + u + "/" + p + "/" + item.id + ".m3u8")
        }
        let ext = item.cmd.isEmpty ? "mp4" : item.cmd
        return URL(string: base + "/movie/" + u + "/" + p + "/" + item.id + "." + ext)
    }
}

// MARK: - Playlist M3U

final class M3uClient {
    let urlString: String
    private var cache: [TVChannel]?

    init(urlString: String) {
        self.urlString = urlString
    }

    func load() async throws -> [TVChannel] {
        if let c = cache { return c }
        guard let url = URL(string: urlString) else { throw StalkerError.badURL }
        var req = URLRequest(url: url)
        req.timeoutInterval = 30
        req.setValue("Mozilla/5.0 (AppleTV)", forHTTPHeaderField: "User-Agent")
        let (data, _) = try await URLSession.shared.data(for: req)
        let text = String(data: data, encoding: .utf8) ?? ""
        let chans = M3uClient.parse(text)
        cache = chans
        return chans
    }

    static func parse(_ text: String) -> [TVChannel] {
        var out: [TVChannel] = []
        var pending: (name: String, logo: String?, group: String)?
        for raw in text.split(whereSeparator: { $0 == "\n" || $0 == "\r" }) {
            let line = String(raw).trimmingCharacters(in: .whitespacesAndNewlines)
            if line.isEmpty { continue }
            if line.hasPrefix("#EXTINF") {
                let name = line.components(separatedBy: ",").last?.trimmingCharacters(in: .whitespaces) ?? ""
                let logo = attr(line, "tvg-logo")
                let group = attr(line, "group-title") ?? ""
                pending = (name, logo, group)
            } else if !line.hasPrefix("#") {
                if let p = pending {
                    let idx = out.count + 1
                    out.append(TVChannel(id: "m3u-\(idx)", name: p.name, logoText: "",
                                         logo: p.logo, genreId: p.group, archive: false,
                                         cmd: line, epgNow: nil))
                    pending = nil
                }
            }
        }
        return out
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
