import Foundation

/// Nettoie une adresse de flux renvoyée par un portail IPTV.
enum StreamAddress {

    static let httpSchemes: Set<String> = ["http", "https"]
    static let vlcSchemes: Set<String> = ["udp", "rtp", "rtsp", "rtmps", "rtmp", "mms", "mmsh", "file"]

    static func normalize(_ raw: String) -> String? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        text = decodeEntities(text)
        text = stripQuotes(text)
        if let token = firstURLToken(in: text) { text = token }
        text = stripQuotes(text)
        guard !text.isEmpty else { return nil }
        if text.contains(" ") { text = text.replacingOccurrences(of: " ", with: "%20") }
        guard let scheme = scheme(of: text), scheme.count > 1 else { return nil }
        guard httpSchemes.contains(scheme) || vlcSchemes.contains(scheme) else { return nil }
        if httpSchemes.contains(scheme), (URLComponents(string: text)?.host ?? "").isEmpty {
            return nil
        }
        return text
    }

    static func scheme(of address: String) -> String? {
        guard let separator = address.range(of: "://") else { return nil }
        let candidate = String(address[address.startIndex..<separator.lowerBound]).lowercased()
        guard !candidate.isEmpty,
              candidate.first?.isLetter == true,
              candidate.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "+" || $0 == "." || $0 == "-" })
        else { return nil }
        return candidate
    }

    static func isHTTP(_ address: String) -> Bool {
        guard let scheme = scheme(of: address) else { return false }
        return httpSchemes.contains(scheme)
    }

    private static func stripQuotes(_ text: String) -> String {
        var result = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let marks = CharacterSet(charactersIn: "\"'`«»“” ")
        while let first = result.unicodeScalars.first, marks.contains(first) { result.removeFirst() }
        while let last = result.unicodeScalars.last, marks.contains(last) { result.removeLast() }
        return result
    }

    private static func decodeEntities(_ text: String) -> String {
        text
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&#38;", with: "&")
            .replacingOccurrences(of: "&#x26;", with: "&")
            .replacingOccurrences(of: "\\/", with: "/")
            .replacingOccurrences(of: "&quot;", with: "")
    }

    private static func firstURLToken(in text: String) -> String? {
        guard let range = text.range(of: "[A-Za-z][A-Za-z0-9+.-]*://", options: .regularExpression) else {
            return nil
        }
        var token = String(text[range.lowerBound...])
        if let cut = token.firstIndex(where: { $0 == " " || $0 == "\n" || $0 == "\t" || $0 == "\"" }) {
            token = String(token[token.startIndex..<cut])
        }
        return token
    }
}

/// Flux prêt à lire : adresse nettoyée + en-têtes HTTP du portail.
struct ResolvedStream {
    let url: String
    let headers: [String: String]
}

/// En-têtes envoyés au lecteur pour un portail Stalker (identité MAG).
struct PlaybackIdentity {
    let mac: String
    let token: String
    let base: String

    var headers: [String: String] {
        let encodedMac = mac.replacingOccurrences(of: ":", with: "%3A")
        var h: [String: String] = [
            "User-Agent": "Mozilla/5.0 (QtEmbedded; U; Linux; C) AppleWebKit/533.3 (KHTML, like Gecko) MAG200 stbapp ver: 2 rev: 250 Safari/533.3",
            "X-User-Agent": "Model: MAG270; Link: WiFi",
            "Accept": "*/*"
        ]
        if !base.isEmpty { h["Referer"] = base + "/c/" }
        var cookie = "mac=\(encodedMac); stb_lang=fr; timezone=Europe/Paris; adid=328121453f12d30681f6beb6692575d5"
        if !token.isEmpty {
            cookie += "; token=\(token)"
            h["Authorization"] = "Bearer \(token)"
        }
        h["Cookie"] = cookie
        return h
    }
}
