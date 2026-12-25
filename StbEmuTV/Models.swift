import Foundation

struct Genre: Identifiable, Hashable, Codable {
    let id: String
    let title: String
}

struct EPGProgram: Hashable, Codable {
    let start: TimeInterval
    let stop: TimeInterval
    let title: String
    let desc: String
}

struct TVChannel: Identifiable, Hashable, Codable {
    let id: String
    let name: String
    let logoText: String
    let logo: String?
    let genreId: String
    let archive: Bool
    let cmd: String
    var epgNow: EPGProgram?
}

struct Episode: Identifiable, Hashable, Codable {
    let id: String
    let title: String
    let duration: Int?
    let cmd: String
}

struct Season: Identifiable, Hashable, Codable {
    var id: Int { number }
    let number: Int
    let episodes: [Episode]
}

struct CatalogItem: Identifiable, Hashable, Codable {
    let id: String
    let name: String
    var year: Int? = nil
    var age: String = ""
    var genres: [String] = []
    var badges: [String] = []
    var rating: String? = nil
    var duration: Int? = nil
    var poster: String? = nil
    var fanart: String? = nil
    var director: String = ""
    var cast: String = ""
    var desc: String = ""
    var cmd: String = ""
    var seasons: [Season] = []
    var provider: String = ""

    var badge: String { badges.first ?? "" }
}

struct Profile: Identifiable, Codable, Equatable {
    var id: String
    var name: String
    var portalUrl: String
    var mac: String
    var serial: String
    var deviceId: String
}

struct PlayerChannel: Identifiable, Hashable {
    let id: String
    let title: String
    let subtitle: String
    let section: String
    let cmd: String
}

struct PlayItem: Identifiable {
    let id = UUID()
    let title: String
    let subtitle: String
    let isLive: Bool
    let section: String
    var directURL: URL? = nil
    var item: CatalogItem? = nil
    var channels: [PlayerChannel] = []
    var startIndex: Int = 0
}

enum SourceKind: String, Codable {
    case demo, stalker, xtream, m3u

    var label: String {
        switch self {
        case .demo: return "Démo"
        case .stalker: return "Stalker"
        case .xtream: return "Xtream"
        case .m3u: return "M3U"
        }
    }
}

struct Source: Identifiable, Codable, Equatable {
    var id: String
    var kind: SourceKind
    var name: String
    var url: String
    var mac: String
    var user: String
    var pass: String
}
