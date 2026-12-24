import Foundation

final class XtreamService {

    struct LiveLine: Decodable {
        let num: Int
        let name: String
        let streamID: Int
        let icon: String?
        let groupTitle: String?
    }

    struct LoginResponse: Decodable {
        let user_info: ShortUser?
        let auth: Int?
    }

    struct ShortUser: Decodable {
        let auth: Int
        let exp_date: Int?
        let max_connections: Int?
        let active_conn: Int?
    }

    private let portal: String
    private let user: String
    private let pass: String
    private var token: String? {
        get {
            guard let data = UserDefaults.standard.data(forKey: "xtream_token"),
                  let obj = try? JSONDecoder().decode(SessionToken.self, from: data) else { return nil }
            return obj.token
        }
        set {
            let obj = SessionToken(token: newValue)
            let data = try? JSONEncoder().encode(obj)
            UserDefaults.standard.set(data, forKey: "xtream_token")
        }
    }

    private struct SessionToken: Codable { let token: String }

    init(portal: String, user: String, pass: String) {
        self.portal = portal.hasSuffix("/") ? String(portal.dropLast()) : portal
        self.user = user
        self.pass = pass
    }

    private func api(_ endpoint: String, params: [URLQueryItem] = []) async throws -> Data {
        var comps = URLComponents(string: "\(portal)/player_api.php/\(endpoint)")!
        var qs = params + [
            URLQueryItem(name: "username", value: user),
            URLQueryItem(name: "password", value: pass)
        ]
        if let t = token { qs.append(URLQueryItem(name: "token", value: t)) }
        comps.queryItems = qs
        let (data, resp) = try await URLSession.shared.data(from: comps.url!)
        if let http = resp as? HTTPURLResponse, http.statusCode >= 400 {
            throw URLError(.badServerResponse)
        }
        return data
    }

    func login() async throws -> Bool {
        let comps = URLComponents(string: "\(portal)/player_api.php")!
        comps.queryItems = [
            URLQueryItem(name: "username", value: user),
            URLQueryItem(name: "password", value: pass)
        ]
        let (data, _) = try await URLSession.shared.data(from: comps.url!)
        struct R: Decodable { let user_info: ShortUser?; let auth: Int? }
        let r = try JSONDecoder().decode(R.self, from: data)
        if let u = r.user_info, u.auth == 0 { return false }
        if let t = try? JSONDecoder().decode(struct F: Decodable { let token: String? }.self, from: data).token {
            token = t
        }
        return r.user_info?.auth == 1
    }

    func isOK() async throws -> Bool {
        let d = try await api("short")
        let r = try JSONDecoder().decode(LoginResponse.self, from: d)
        return r.user_info?.auth == 1
    }

    func liveLines() async throws -> [Channel] {
        guard let token else { throw URLError(.userCancelled) }
        let d = try await api("get_live_streams", params: [
            URLQueryItem(name: "username", value: user),
            URLQueryItem(name: "password", value: pass),
            URLQueryItem(name: "token", value: token)
        ])
        struct R: Decodable { let live_streams: [LiveLine] }
        let r = try JSONDecoder().decode(R.self, from: d)
        return r.live_streams.enumerated().map { i, l in
            Channel(id: "xt-\(l.streamID)", number: l.num ?? i + 1,
                    name: l.name, logo: l.icon, group: l.groupTitle ?? "Général",
                    streamURL: liveStreamURL(l.streamID), epgID: nil)
        }
    }

    func vodItems() async throws -> [VODItem] {
        guard let token else { throw URLError(.userCancelled) }
        let d = try await api("get_vod_streams", params: [
            URLQueryItem(name: "token", value: token)
        ])
        struct R: Decodable { let vod_streams: [VodLine] }
        struct VodLine: Decodable {
            let stream_id: String
            let title: String?
            let container_extension: String?
            let icon: String?
            let plot: String?
            let genre: String?
        }
        let r = try JSONDecoder().decode(R.self, from: d)
        return r.vod_streams.map { v in
            VODItem(id: "vod-\(v.stream_id)", title: v.title ?? "Sans titre",
                    subtitle: v.plot, poster: v.icon,
                    streamURL: vodURL(v.stream_id, ext: v.container_extension ?? "mp4"),
                    isSeries: false, genre: v.genre)
        }
    }

    private func liveStreamURL(_ id: Int) -> String {
        "\(portal)/live/\(user)/\(pass)/\(id).m3u8"
    }

    private func vodURL(_ id: String, ext: String) -> String {
        "\(portal)/movie/\(user)/\(pass)/\(id).\(ext)"
    }
}
