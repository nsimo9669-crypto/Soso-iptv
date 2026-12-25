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
    /// Identifiant du flux côté portail (stream_id) et numéro d'épisode :
    /// servent à construire un lien de lecture par épisode.
    var streamId: String? = nil
    var numero: Int? = nil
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
    /// Date d'ajout au catalogue (secondes Unix), quand le portail la donne.
    var added: Int? = nil
    /// Flux précis à lire (épisode de série) quand le portail en distingue.
    var streamId: String? = nil

    var badge: String { badges.first ?? "" }
}

/// Lit la date d'ajout d'un titre : horodatage Unix (s ou ms) ou texte
/// `AAAA-MM-JJ HH:MM:SS`, `AAAA-MM-JJ`, `AAAA-MM-JJTHH:MM:SS`, `JJ/MM/AAAA`.
func parseAddedDate(_ raw: Any?) -> Int? {
    if let n = raw as? NSNumber {
        let v = n.doubleValue
        if v > 0 { return normalizeTimestamp(v) }
        return nil
    }
    guard let brut = (raw as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !brut.isEmpty else { return nil }
    if let nombre = Double(brut), nombre > 0 { return normalizeTimestamp(nombre) }
    let formats = ["yyyy-MM-dd HH:mm:ss", "yyyy-MM-dd'T'HH:mm:ss", "yyyy-MM-dd", "dd/MM/yyyy"]
    let f = DateFormatter()
    f.locale = Locale(identifier: "en_US_POSIX")
    f.timeZone = TimeZone.current
    for format in formats {
        f.dateFormat = format
        if let d = f.date(from: brut) { return Int(d.timeIntervalSince1970) }
    }
    return nil
}

private func normalizeTimestamp(_ v: Double) -> Int? {
    let s = v > 1_000_000_000_000 ? v / 1000 : v
    guard s > 1_000_000_000 else { return nil }
    return Int(s)
}

/// Réglages de l'application (persistés en UserDefaults).
struct AppSettings: Codable, Equatable {
    var audioLanguage: String = "original"
    var subtitles: String = "off"
    var aspect: String = "auto"
    var picture: String = "standard"
    var buffer: String = "normal"
    var hardwareDecode: Bool = true
    var adultFilter: Bool = false
    /// Disparition automatique du bandeau d'infos (secondes).
    var osdHide: Int = 5
    /// Affichage de l'horloge en haut à droite.
    var clockShow: Bool = true
    /// Filtre des bouquets par pays : "all" (tous) ou "fr_ar" (France +
    /// monde arabe uniquement). Activé par défaut.
    var countryFilter: String = "fr_ar"

    init() {}

    /// Décodage tolérant : les réglages ajoutés plus tard gardent leur valeur
    /// par défaut sur une sauvegarde plus ancienne.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        audioLanguage = try c.decodeIfPresent(String.self, forKey: .audioLanguage) ?? "original"
        subtitles = try c.decodeIfPresent(String.self, forKey: .subtitles) ?? "off"
        aspect = try c.decodeIfPresent(String.self, forKey: .aspect) ?? "auto"
        picture = try c.decodeIfPresent(String.self, forKey: .picture) ?? "standard"
        buffer = try c.decodeIfPresent(String.self, forKey: .buffer) ?? "normal"
        hardwareDecode = try c.decodeIfPresent(Bool.self, forKey: .hardwareDecode) ?? true
        adultFilter = try c.decodeIfPresent(Bool.self, forKey: .adultFilter) ?? false
        osdHide = try c.decodeIfPresent(Int.self, forKey: .osdHide) ?? 5
        clockShow = try c.decodeIfPresent(Bool.self, forKey: .clockShow) ?? true
        countryFilter = try c.decodeIfPresent(String.self, forKey: .countryFilter) ?? "fr_ar"
    }

    static let osdChoices: [(String, String)] = [("3", "3"), ("5", "5"), ("7", "7")]
    static let countryChoices: [(String, String)] = [("all", "TOUS"), ("fr_ar", "FRANCE + ARABE")]

    static let audioChoices: [(String, String)] = [
        ("original", "ORIGINALE"), ("fr", "FRANÇAIS"), ("en", "ANGLAIS"), ("ar", "ARABE"), ("es", "ESPAGNOL")
    ]
    static let subtitleChoices: [(String, String)] = [
        ("off", "AUCUN"), ("fr", "FRANÇAIS"), ("en", "ANGLAIS")
    ]
    static let aspectChoices: [(String, String)] = [
        ("auto", "AUTO"), ("16:9", "16:9"), ("4:3", "4:3"), ("fill", "REMPLIR")
    ]
    static let pictureChoices: [(String, String)] = [
        ("standard", "STANDARD"), ("vivid", "VIF"), ("cinema", "CINÉMA")
    ]
    static let bufferChoices: [(String, String)] = [
        ("fast", "ULTRA RAPIDE"), ("normal", "ÉQUILIBRÉ"), ("antifreeze", "ANTI-FREEZE")
    ]

    static func label(_ choices: [(String, String)], _ v: String) -> String {
        choices.first { $0.0 == v }?.1 ?? (choices.first?.1 ?? v)
    }

    static func next(_ choices: [(String, String)], _ v: String) -> String {
        guard let i = choices.firstIndex(where: { $0.0 == v }) else { return choices.first?.0 ?? v }
        return choices[(i + 1) % choices.count].0
    }

    /// Code langue libVLC (`:audio-language` / `:sub-language`).
    static func langCode(_ id: String) -> String {
        switch id {
        case "fr": return "fre,fr,fra"
        case "en": return "eng,en"
        case "ar": return "ara,ar"
        case "es": return "spa,es"
        default: return ""
        }
    }

    var audioLabel: String { AppSettings.label(AppSettings.audioChoices, audioLanguage) }
    var subtitlesLabel: String { AppSettings.label(AppSettings.subtitleChoices, subtitles) }
    var aspectLabel: String { AppSettings.label(AppSettings.aspectChoices, aspect) }
    var pictureLabel: String { AppSettings.label(AppSettings.pictureChoices, picture) }
    var bufferLabel: String { AppSettings.label(AppSettings.bufferChoices, buffer) }
    var hardwareLabel: String { hardwareDecode ? "OUI" : "NON" }
    var adultLabel: String { adultFilter ? "OUI" : "NON" }
    var osdLabel: String { "\(osdHide)" }
    var clockLabel: String { clockShow ? "AFFICHER" : "MASQUER" }
    var countryLabel: String { AppSettings.label(AppSettings.countryChoices, countryFilter) }
}

/// Contenu de la sauvegarde des portails (menu BACKUP).
struct PortalBackup: Codable {
    var savedAt: Double
    var sources: [Source]
    var active: String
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

/// Épisode replacé dans sa saison (liste plate utilisée pour l'affichage
/// des épisodes et pour l'enchaînement automatique).
struct EpisodeRef: Codable, Hashable, Identifiable {
    let episode: Episode
    let season: Int
    let number: Int
    var id: String { "\(season)-\(number)-\(episode.id)" }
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
    /// Série en cours : nom, liste complète des épisodes et position.
    var seriesName: String = ""
    var episodes: [EpisodeRef] = []
    var episodeIndex: Int = -1
    /// Lancé depuis « Continuer à regarder » : reprendre sans redemander.
    var reprendreDirect: Bool = false

    /// Clé de reprise de lecture (VOD, épisodes) : vide pour le direct.
    var resumeKey: String {
        if isLive { return "" }
        return item?.id ?? ""
    }

    /// Épisode suivant dans la série, s'il existe.
    var episodeSuivant: (ref: EpisodeRef, index: Int)? {
        guard !episodes.isEmpty, episodeIndex >= 0, episodeIndex + 1 < episodes.count else { return nil }
        return (episodes[episodeIndex + 1], episodeIndex + 1)
    }
}

/// Film ou épisode commencé, affiché dans « Continuer à regarder ».
struct Reprise: Identifiable, Codable {
    let key: String
    let section: String
    let titre: String
    let detail: String
    let position: Double
    let duree: Double
    let item: CatalogItem
    let episodes: [EpisodeRef]
    let episodeIndex: Int
    let date: Double
    var id: String { key }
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
