import Foundation

/// Lecture des playlists M3U / M3U8.
struct M3UService {

    let source: SourceConfig

    func load() async throws -> [MediaItem] {
        let text = try await Http.text(trimmedURL)
        let items = M3UParser.parse(text, source: source)
        if items.isEmpty {
            throw LoadError("Playlist vide ou illisible. Vérifie le lien M3U.")
        }
        return items
    }

    private var trimmedURL: String {
        source.m3uURL.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

enum M3UParser {

    static func parse(_ text: String, source: SourceConfig) -> [MediaItem] {
        var items: [MediaItem] = []
        var pending: [String: String] = [:]
        var pendingName = ""
        var pendingGroup = ""
        var groupDirective = ""

        let lines = text.components(separatedBy: .newlines)

        for rawLine in lines {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.isEmpty { continue }

            if line.uppercased().hasPrefix("#EXTINF") {
                pending = attributes(of: line)
                pendingGroup = pending["group-title"] ?? groupDirective
                // Le nom suit la virgule qui FERMЕ les attributs (hors guillemets) :
                // la dernière virgule de la ligne tronquait les noms avec virgule
                // (« Bad Boys, The Return »).
                var enGuillemets = false
                var nameIndex: String.Index? = nil
                for (i, c) in line.enumerated() where c == "," || c == "\"" {
                    if c == "\"" { enGuillemets.toggle() }
                    else if !enGuillemets { nameIndex = line.index(line.startIndex, offsetBy: i); break }
                }
                if let start = nameIndex {
                    pendingName = String(line[line.index(after: start)...]).trimmingCharacters(in: .whitespaces)
                }
                if pendingName.isEmpty { pendingName = pending["tvg-name"] ?? "" }
                continue
            }

            if line.uppercased().hasPrefix("#EXTGRP:") {
                groupDirective = String(line.dropFirst("#EXTGRP:".count)).trimmingCharacters(in: .whitespaces)
                continue
            }

            if line.hasPrefix("#") { continue }

            // ligne d'URL
            // rtsp / rtmp / udp / mms : libVLC les lit, AVPlayer non. Le
            // filtre « http » du parsing les jetait du catalogue.
            let minces = line.lowercased()
            let lisible = ["http://", "https://", "rtsp://", "rtmp://", "udp://", "rtp://", "mms://"]
            guard lisible.contains(where: { minces.hasPrefix($0) }) else { continue }
            let propreURL = line.replacingOccurrences(of: " ", with: "%20")
            let name = cleanName(pendingName.isEmpty ? URL(string: propreURL)?.lastPathComponent ?? "Chaîne" : pendingName)
            let category = pendingGroup.isEmpty ? "Toutes les chaînes" : cleanName(pendingGroup)
            let kind = contentType(url: line, category: category, name: name)
            let isRadio = looksLikeRadio(name: name, category: category)

            var item = MediaItem(
                id: "m3u-\(stableHash(line))",
                sourceID: source.id,
                kind: kind,
                name: name,
                category: category,
                logo: pending["tvg-logo"] ?? pending["logo"] ?? "",
                url: line
            )
            item.isRadio = isRadio
            item.number = items.count + 1
            if !(pending["tvg-id"] ?? "").isEmpty { item.extensionHint = "epg" }
            items.append(item)

            pending = [:]
            pendingName = ""
            pendingGroup = groupDirective
        }

        return items
    }

    static func attributes(of line: String) -> [String: String] {
        var result: [String: String] = [:]
        guard let regex = try? NSRegularExpression(pattern: "([A-Za-z0-9_-]+)=\"([^\"]*)\"") else { return result }
        let range = NSRange(line.startIndex..., in: line)
        for match in regex.matches(in: line, options: [], range: range) {
            guard match.numberOfRanges == 3,
                  let keyRange = Range(match.range(at: 1), in: line),
                  let valueRange = Range(match.range(at: 2), in: line) else { continue }
            result[String(line[keyRange]).lowercased()] = String(line[valueRange])
        }
        return result
    }

    static func contentType(url: String, category: String, name: String) -> ContentKind {
        let lowerCategory = category.lowercased()
        if lowerCategory.contains("serie") || lowerCategory.contains("série") || lowerCategory.contains("saison") {
            return .series
        }
        let path = URL(string: url)?.path.lowercased() ?? url.lowercased()
        let vodExtensions = [".mp4", ".mkv", ".avi", ".mov", ".m4v", ".webm", ".wmv", ".flv"]
        if vodExtensions.contains(where: { path.hasSuffix($0) }) {
            // Un conteneur vidéo = film seulement si la catégorie le dit ;
            // sinon c'est un direct (le .ts du live n'est PAS un film).
            let estVod = lowerCategory.contains("vod") || lowerCategory.contains("film")
                || lowerCategory.contains("cinema") || lowerCategory.contains("cinéma")
            return estVod ? .vod : .live
        }
        if lowerCategory.contains("vod") || lowerCategory.contains("film") || lowerCategory.contains("cinema") || lowerCategory.contains("cinéma") {
            return .vod
        }
        return .live
    }
}
