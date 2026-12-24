import Foundation

struct Channel: Codable, Identifiable, Equatable {
    let id: String
    let number: Int
    let name: String
    let logo: String?
    let group: String
    let streamURL: String
    let epgID: String?
    var isRadio: Bool = false

    static func radioFrom(url: String, name: String, group: String, id: String) -> Channel {
        Channel(id: id, number: 0, name: name, logo: nil, group: group,
                streamURL: url, epgID: nil, isRadio: true)
    }
}

struct VODItem: Codable, Identifiable, Equatable {
    let id: String
    let title: String
    let subtitle: String?
    let poster: String?
    let streamURL: String
    var isSeries: Bool = false
    var genre: String?
}
