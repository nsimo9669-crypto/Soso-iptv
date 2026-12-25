import Foundation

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
    let endpoint: String
    let mac: String
    let serial: String
    let deviceId: String
    private(set) var token: String = ""
    private var channelsCache: [TVChannel]?

    init(profile: Profile) {
        var raw = profile.portalUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        while raw.hasSuffix("/") { raw.removeLast() }
        let lower = raw.lowercased()
        if lower.hasSuffix("portal.php") || lower.contains("load.php") {
            endpoint = raw
            base = raw
        } else {
            base = raw
            endpoint = raw + "/portal.php"
        }
        mac = profile.mac.isEmpty ? "00:1A:79:00:00:00" : profile.mac.uppercased()
        serial = profile.serial
        deviceId = profile.deviceId
    }

    // MARK: - Requête brute

    private func call(_ params: [String: String]) async throws -> Any {
        guard var comps = URLComponents(string: endpoint) else { throw StalkerError.badURL }
        var items = comps.queryItems ?? []
        for (k, v) in params { items.append(URLQueryItem(name: k, value: v)) }
        items.append(URLQueryItem(name: "JsHttpRequest", value: "1-xml"))
        comps.queryItems = items
        guard let url = comps.url else { throw StalkerError.badURL }
        var req = URLRequest(url: url)
        req.timeoutInterval = 20
        req.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        req.setValue("mac=" + mac + "; stb_lang=fr; timezone=Europe/Paris", forHTTPHeaderField: "Cookie")
        req.setValue("Mozilla/5.0 (QtEmbedded; U; Linux; C) AppleWebKit/533.3 (KHTML, like Gecko) MAG200 stbapp ver: 2 rev: 250 Safari/533.3", forHTTPHeaderField: "User-Agent")
        let (data, _) = try await URLSession.shared.data(for: req)
        let obj = try JSONSerialization.jsonObject(with: data, options: [])
        if let dict = obj as? [String: Any], let js = dict["js"] { return js }
        return obj
    }

    private func dict(_ a: Any?) -> [String: Any] { (a as? [String: Any]) ?? [:] }

    private func str(_ a: Any?) -> String? {
        if let s = a as? String { return s }
        if let n = a as? NSNumber { return n.stringValue }
        return nil
    }

    private func num(_ a: Any?) -> Double {
        if let n = a as? NSNumber { return n.doubleValue }
        if let s = a as? String { return Double(s) ?? 0 }
        return 0
    }

    private func listOfDicts(_ a: Any?) -> [[String: Any]] {
        if let l = a as? [[String: Any]] { return l }
        if let d = a as? [String: Any] {
            if let l = d["data"] as? [[String: Any]] { return l }
            if let dd = d["data"] as? [String: Any] {
                return dd.values.compactMap { $0 as? [String: Any] }
            }
        }
        return []
    }

    private func program(_ p: [String: Any]) -> EPGProgram? {
        let start = num(p["start_timestamp"]) > 0 ? num(p["start_timestamp"]) : num(p["time"])
        var stop = num(p["stop_timestamp"]) > 0 ? num(p["stop_timestamp"]) : num(p["time_to"])
        if stop <= start { stop = start + 1800 }
        let title = (p["name"] as? String) ?? (p["title"] as? String) ?? ""
        if title.isEmpty { return nil }
        return EPGProgram(start: start, stop: stop, title: title, desc: (p["descr"] as? String) ?? "")
    }

    // MARK: - API

    func connect() async throws -> String {
        let hs = try await call(["type": "stb", "action": "handshake", "token": "", "prehash": "0"])
        guard let t = str(dict(hs)["token"]), !t.isEmpty else { throw StalkerError.handshake }
        token = t
        let stamp = String(Int(Date().timeIntervalSince1970))
        let prof = try await call([
            "type": "stb", "action": "get_profile", "hd": "1", "sn": serial,
            "stb_type": "MAG250", "client_type": "STB", "ver": "ImageDescription: 0",
            "image_version": "218", "video_out": "hdmi", "device_id": deviceId,
            "device_id2": deviceId, "signature": "", "timestamp": stamp,
            "hw_version": "1.7-BD-00", "hw_version_2": "1.7-BD-00", "metrics": "{}",
        ])
        let p = dict(prof)
        return (p["name"] as? String) ?? (p["fname"] as? String) ?? mac
    }

    func genres(_ section: String) async throws -> [Genre] {
        let type = section == "tv" ? "itv" : section
        let action = section == "tv" ? "get_genres" : "get_categories"
        let js = try await call(["type": type, "action": action])
        return listOfDicts(js).compactMap { g in
            guard let id = str(g["id"]), id != "0" else { return nil }
            let title = (g["title"] as? String) ?? (g["name"] as? String) ?? ""
            if title.isEmpty { return nil }
            return Genre(id: id, title: title)
        }
    }

    func channels() async throws -> [TVChannel] {
        if let c = channelsCache { return c }
        let js = try await call(["type": "itv", "action": "get_all_channels"])
        var nowMap: [String: EPGProgram] = [:]
        if let epgJs = try? await call(["type": "itv", "action": "get_epg_info", "period": "3"]) {
            let d = dict(dict(epgJs)["data"])
            for (k, v) in d {
                if let p = v as? [String: Any], let pr = program(p) { nowMap[k] = pr }
            }
        }
        let list = listOfDicts(js).enumerated().map { (i, c) -> TVChannel in
            let id = str(c["id"]) ?? "\(i)"
            let genre = str(c["genre_id"]) ?? str(c["tv_genre_id"]) ?? ""
            let archive = str(c["archive"]) == "1" || num(c["tv_archive_duration"]) > 0
            return TVChannel(id: id, name: (c["name"] as? String) ?? "", logoText: "",
                             logo: c["logo"] as? String, genreId: genre, archive: archive,
                             cmd: (c["cmd"] as? String) ?? "", epgNow: nowMap[id])
        }
        channelsCache = list
        return list
    }

    func tvEpg(_ channelId: String) async -> [EPGProgram] {
        guard let js = try? await call(["type": "itv", "action": "get_short_epg", "ch_id": channelId, "size": "10"]) else { return [] }
        var out: [EPGProgram] = []
        if let l = js as? [[String: Any]] {
            out = l.compactMap(program)
        } else {
            let d = dict(js)
            if let l = d["data"] as? [[String: Any]] { out = l.compactMap(program) }
            else if let dd = d["data"] as? [String: Any] {
                for (_, v) in dd {
                    if let p = v as? [String: Any], let pr = program(p) { out.append(pr) }
                }
            }
        }
        return out.sorted { $0.start < $1.start }
    }

    private func normalize(_ p: [String: Any]) -> CatalogItem {
        let id = str(p["id"]) ?? ""
        let name = (p["name"] as? String) ?? (p["o_name"] as? String) ?? ""
        var year: Int? = nil
        if let y = Int(num(p["year"])) as Int? { if y > 1900 { year = y } }
        let genresStr = (p["genres_str"] as? String) ?? ""
        let genres = genresStr.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        var badges: [String] = []
        if str(p["censored"]) == "1" { badges.append("ADULT") }
        if let r = p["rating_imdb"] as? String, !r.isEmpty { badges.append("★ " + r) }
        let cmdField: String
        if let c = p["cmd"] as? String { cmdField = c }
        else if let cmds = p["cmds"] as? [[String: Any]], let first = cmds.first {
            cmdField = (first["url"] as? String) ?? ""
        } else { cmdField = "" }
        return CatalogItem(id: id, name: name, year: year,
                           age: (p["age"] as? String) ?? (p["rating_mpaa"] as? String) ?? "",
                           genres: genres, badges: badges,
                           rating: p["rating_imdb"] as? String,
                           duration: Int(num(p["time"])) > 0 ? Int(num(p["time"])) : nil,
                           poster: (p["screenshot_uri"] as? String) ?? (p["cover"] as? String),
                           fanart: (p["screenshot_uri"] as? String) ?? (p["cover"] as? String),
                           director: (p["director"] as? String) ?? "",
                           cast: (p["actors"] as? String) ?? "",
                           desc: (p["description"] as? String) ?? "",
                           cmd: cmdField, seasons: [], provider: "")
    }

    func list(section: String, catId: String, page: Int) async throws -> (items: [CatalogItem], total: Int) {
        let params: [String: String] = [
            "type": section, "action": "get_ordered_list",
            "category": catId == "fav" ? "*" : catId,
            "genre": "", "year": "", "search": "",
            "sortby": "added", "fav": catId == "fav" ? "1" : "0",
            "hd": "0", "not_ended": "0", "p": "\(page + 1)",
        ]
        let js = try await call(params)
        let d = dict(dict(js)["data"])
        let items = d["data"] as? [[String: Any]] ?? []
        let total = Int(num(d["total_items"]))
        return (items.map { normalize($0) }, total > 0 ? total : items.count)
    }

    func info(section: String, item: CatalogItem) async -> CatalogItem {
        do {
            if section == "vod" {
                let js = try await call(["type": "vod", "action": "get_vod_info", "vod_id": item.id])
                let d = dict(dict(js)["data"])
                var out = item
                let n = normalize(d)
                out.director = n.director.isEmpty ? out.director : n.director
                out.cast = n.cast.isEmpty ? out.cast : n.cast
                out.desc = n.desc.isEmpty ? out.desc : n.desc
                out.rating = n.rating ?? out.rating
                if let screens = d["screenshots"] as? [String], let first = screens.first {
                    out.fanart = first
                    if out.poster == nil { out.poster = first }
                }
                return out
            }
            if section == "series" {
                let js = try await call(["type": "series", "action": "get_series_info", "series_id": item.id])
                let root = dict(js)
                var out = item
                let d = dict(root["data"])
                let n = normalize(d)
                out.desc = n.desc.isEmpty ? out.desc : n.desc
                var seasons: [Season] = []
                if let rawSeasons = root["seasons"] as? [[String: Any]] {
                    for (i, s) in rawSeasons.enumerated() {
                        let number = Int(num(s["season_number"])) > 0 ? Int(num(s["season_number"])) : i + 1
                        let rawEps = (s["episodes"] as? [[String: Any]]) ?? (s["series"] as? [[String: Any]]) ?? []
                        let eps: [Episode] = rawEps.map { e in
                            let eid = str(e["id"]) ?? ""
                            let nm = (e["name"] as? String) ?? ""
                            let cmd = (e["cmd"] as? String) ?? ""
                            return Episode(id: eid, title: "\(item.name) — S\(number) \(nm)",
                                           duration: Int(num(e["time"])) > 0 ? Int(num(e["time"])) : nil,
                                           cmd: cmd)
                        }
                        seasons.append(Season(number: number, episodes: eps))
                    }
                }
                out.seasons = seasons
                return out
            }
        } catch {
            return item
        }
        return item
    }

    func link(section: String, item: CatalogItem) async throws -> URL? {
        let cmd = item.cmd
        if cmd.isEmpty { return nil }
        var params: [String: String]
        if section == "tv" {
            params = ["type": "itv", "action": "create_link", "cmd": cmd, "forced_storage": "undefined", "disable_ad": "0", "download": "0"]
        } else {
            params = ["type": "vod", "action": "create_link", "cmd": cmd, "series": "0", "forced_storage": "0", "disable_ad": "0", "download": "0"]
        }
        let js = try await call(params)
        var raw = (dict(js)["cmd"] as? String) ?? ""
        if let r = raw.range(of: " ") { raw = String(raw[r.upperBound...]) }
        raw = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return URL(string: raw)
    }
}
