import Foundation

final class StalkerService {

    struct LoginResponse: Decodable {
        let success: Bool
        let session_id: String?
        let user_id: Int?
    }

    struct ChannelResponse: Decodable {
        let channels: [ChannelItem]
    }

    struct ChannelItem: Decodable {
        let id: Int
        let name: String
        let category_id: Int
        let category_name: String?
        let icon: String?
        let stream_id: Int?
        let number: Int?
        let epg_channel_id: Int?
    }

    private let portal: String
    private let user: String
    private let pass: String
    private var sessionID: String?

    init(portal: String, user: String, pass: String) {
        self.portal = portal.hasSuffix("/") ? String(portal.dropLast()) : portal
        self.user = user
        self.pass = pass
    }

    private func url(_ path: String, query: [URLQueryItem] = []) throws -> URL {
        var comps = URLComponents(string: "\(portal)/\(path)")!
        var qs = [
            URLQueryItem(name: "username", value: user),
            URLQueryItem(name: "password", value: pass)
        ]
        if let sid = sessionID { qs.append(URLQueryItem(name: "session_id", value: sid)) }
        qs.append(contentsOf: query)
        comps.queryItems = qs
        guard let u = comps.url else { throw URLError(.badURL) }
        return u
    }

    private func post(_ path: String, query: [URLQueryItem] = []) async throws -> Data {
        let u = try url(path, query: query)
        var req = URLRequest(url: u)
        req.httpMethod = "POST"
        let (data, resp) = try await URLSession.shared.data(for: req)
        if let http = resp as? HTTPURLResponse, http.statusCode >= 400 {
            throw URLError(.badServerResponse)
        }
        return data
    }

    func login() async throws -> LoginResponse {
        let d = try await post("portal_api.php", query: [
            URLQueryItem(name: "action", value: "user_auth")
        ])
        let r = try JSONDecoder().decode(LoginResponse.self, from: d)
        if r.success, let sid = r.session_id { sessionID = sid }
        return r
    }

    func isOK() async throws -> Bool {
        let d = try await post("portal_api.php", query: [
            URLQueryItem(name: "action", value: "user_info")
        ])
        let r = try JSONDecoder().decode(LoginResponse.self, from: d)
        return r.success
    }

    func liveChannels() async throws -> [Channel] {
        let d = try await post("portal_api.php", query: [
            URLQueryItem(name: "action", value: "get_channels")
        ])
        let r = try JSONDecoder().decode(ChannelResponse.self, from: d)
        return r.channels.map { c in
            Channel(id: "st-\(c.id)", number: c.number ?? c.id,
                    name: c.name, logo: c.icon, group: c.category_name ?? "Général",
                    streamURL: streamURL(c.id), epgID: c.epg_channel_id.map(String.init))
        }
    }

    private func streamURL(_ id: Int) -> String {
        "\(portal)/get.php?username=\(user)&password=\(pass)&type=m3u_plus&output_format=m3u8&stream_id=\(id)"
    }
}
