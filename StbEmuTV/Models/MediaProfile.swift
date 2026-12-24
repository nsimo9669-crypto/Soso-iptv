import Foundation

enum ProfileKind: String, Codable {
    case stalker
    case xtream
    case m3u
    case m3uFile
}

struct MediaProfile: Codable, Identifiable, Equatable {
    var id: String = UUID().uuidString
    var name: String
    var kind: ProfileKind
    var portalURL: String?
    var username: String?
    var password: String?
    var m3uURL: String?
    var m3uFile: String?

    var requiresCredentials: Bool { kind == .stalker || kind == .xtream }
    var usesM3U: Bool { kind == .m3u || kind == .m3uFile }

    var summary: String {
        switch kind {
        case .stalker:  return "Stalker · \(portalURL ?? "")"
        case .xtream:   return "Xtream · \(portalURL ?? "")"
        case .m3u:      return "M3U · \(m3uURL ?? "")"
        case .m3uFile:  return "M3U · \(m3uFile ?? "fichier local")"
        }
    }
}
