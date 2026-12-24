import Foundation

final class M3UService {

    struct ParsedPlaylist {
        var channels: [Channel] = []
        var categories: [String] = []
    }

    func fetch(urlString: String) async throws -> ParsedPlaylist {
        let comps = URLComponents(string: urlString)!
        guard let url = comps.url else { throw URLError(.badURL) }
        let (data, _) = try await URLSession.shared.data(from: url)
        return parse(data: data)
    }

    func parse(data: Data) -> ParsedPlaylist {
        guard let text = String(data: data, encoding: .utf8) else { return .init() }
        return parse(text: text)
    }

    func parseFile(at path: String) -> ParsedPlaylist {
        guard let data = FileManager.default.contents(atPath: path) else { return .init() }
        return parse(data: data)
    }

    private func parse(text: String) -> ParsedPlaylist {
        var playlist = ParsedPlaylist()
        var lines = text.split(whereSeparator: { $0.isNewline }).map(String.init)
        var i = 0
        var currentCategory = "Non catégorisé"

        while i < lines.count {
            let line = lines[i].trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("#EXTM3U") { i += 1; continue }

            if line.hasPrefix("#EXTINF:") {
                let info = String(line.dropFirst(8))
                let parts = info.split(separator: ",")
                let attrs = String(parts[0]).split(separator: ",").map(String.init)
                let name = parts.count > 1 ? String(parts[1]) : "Sans titre"

                var tvgID: String?
                var logo: String?
                var group: String?
                for attr in attrs {
                    if let (k, v) = parseAttribute(attr) {
                        switch k {
                        case "tvg-id": tvgID = v
                        case "tvg-logo": logo = v
                        case "group-title": group = v ?? currentCategory
                        default: break
                        }
                    }
                }
                if let g = group { currentCategory = g }

                i += 1
                guard i < lines.count else { break }
                let streamURL = lines[i].trimmingCharacters(in: .whitespaces)
                guard !streamURL.hasPrefix("#") else { i += 1; continue }

                let channel = Channel(
                    id: "m3u-\(UUID().uuidString)",
                    number: playlist.channels.count + 1,
                    name: name,
                    logo: logo,
                    group: currentCategory,
                    streamURL: streamURL,
                    epgID: tvgID,
                    isRadio: false
                )
                playlist.channels.append(channel)
                if !playlist.categories.contains(currentCategory) {
                    playlist.categories.append(currentCategory)
                }
            }
            i += 1
        }
        return playlist
    }

    private func parseAttribute(_ s: String) -> (String, String)? {
        guard let eq = s.firstIndex(of: "=") else { return nil }
        let key = String(s[s.startIndex..<eq]).trimmingCharacters(in: .whitespaces)
        var val = String(s[s.index(after: eq)...])
        if val.hasPrefix("\""), val.hasSuffix("\"") {
            val = String(val.dropFirst().dropLast())
        }
        return (key, val)
    }

    func uploadFile(from source: URL) throws -> String {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        let dest = docs.appendingPathComponent(source.lastPathComponent)
        try FileManager.default.copyItem(at: source, to: dest)
        return dest.path
    }

    func removeFile(at path: String) {
        try? FileManager.default.removeItem(atPath: path)
    }
}
