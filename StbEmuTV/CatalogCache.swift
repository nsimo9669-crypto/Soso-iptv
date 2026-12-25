import Foundation

/// Catalogue complet mis en cache sur le disque par source : à l'ouverture,
/// la VOD, les séries et les chaînes s'affichent immédiatement pendant que la
/// mise à jour du portail tourne en arrière-plan.
struct CatalogSnapshot: Codable {
    var savedAt: TimeInterval
    var tvGenres: [Genre]
    var vodGenres: [Genre]
    var seriesGenres: [Genre]
    var channels: [TVChannel]
    var vodAll: [CatalogItem]
    var seriesAll: [CatalogItem]
}

/// Une page de catégorie VOD / séries (Stalker) telle que le portail la rend.
struct CachedPage: Codable {
    var savedAt: Double
    var total: Int
    var perPage: Int
    var items: [CatalogItem]
}

enum CatalogCache {

    /// Dossier de cache retenu : cherche le premier emplacement où l'écriture
    /// réussit VRAIMENT. Sur tvOS, le dossier Caches est purgé par le système
    /// (le catalogue disparaissait au redémarrage) et Application Support
    /// refuse parfois un sous-dossier pour une application installée hors
    /// App Store : on teste donc chaque emplacement par une écriture réelle,
    /// Application Support d'abord (celui qui survit aux relances).
    private static let dossier: URL? = {
        let fm = FileManager.default
        var bases: [URL] = []
        for d in [FileManager.SearchPathDirectory.applicationSupportDirectory,
                  .documentDirectory, .cachesDirectory] {
            if let base = fm.urls(for: d, in: .userDomainMask).first { bases.append(base) }
        }
        let home = URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true)
        bases.append(home.appendingPathComponent("Library", isDirectory: true))
        bases.append(home)
        bases.append(URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true))
        for base in bases {
            let dir = base.appendingPathComponent("CatalogCache", isDirectory: true)
            do {
                try fm.createDirectory(at: dir, withIntermediateDirectories: true)
                let sonde = dir.appendingPathComponent(".ecriture-test")
                try Data("ok".utf8).write(to: sonde, options: .atomic)
                _ = try Data(contentsOf: sonde)
                try? fm.removeItem(at: sonde)
                return dir
            } catch {
                continue
            }
        }
        return nil
    }()

    private static func folder() -> URL? { dossier }

    private static let writeQueue = DispatchQueue(label: "catalog.cache.write", qos: .utility)

    private static func safe(_ raw: String) -> String {
        raw.replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: ":", with: "_")
            .replacingOccurrences(of: " ", with: "_")
    }

    private static func file(for sourceId: String) -> URL? {
        folder()?.appendingPathComponent("catalog-\(safe(sourceId)).plist")
    }

    private static func legacyFile(for sourceId: String) -> URL? {
        folder()?.appendingPathComponent("catalog-\(safe(sourceId)).json")
    }

    private static func pagesFolder() -> URL? {
        guard let dir = folder()?.appendingPathComponent("pages", isDirectory: true) else { return nil }
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    private static func pageFile(sourceId: String, section: String, genre: String, page: Int) -> URL? {
        pagesFolder()?.appendingPathComponent("\(safe(sourceId))-\(safe(section))-\(safe(genre))-p\(page).plist")
    }

    /// Plist binaire : bien plus rapide à décoder que du JSON sur Apple TV.
    static func save(sourceId: String, snapshot: CatalogSnapshot) {
        guard let url = file(for: sourceId) else { return }
        writeQueue.async {
            let encoder = PropertyListEncoder()
            encoder.outputFormat = .binary
            if let data = try? encoder.encode(snapshot) {
                try? data.write(to: url, options: .atomic)
            }
        }
    }

    static func load(sourceId: String) -> CatalogSnapshot? {
        if let url = file(for: sourceId), let data = try? Data(contentsOf: url),
           let snap = try? PropertyListDecoder().decode(CatalogSnapshot.self, from: data) {
            return snap
        }
        if let url = legacyFile(for: sourceId), let data = try? Data(contentsOf: url) {
            return try? JSONDecoder().decode(CatalogSnapshot.self, from: data)
        }
        return nil
    }

    static func hasCache(sourceId: String) -> Bool {
        var exists = false
        if let url = file(for: sourceId) { exists = FileManager.default.fileExists(atPath: url.path) }
        if !exists, let url = legacyFile(for: sourceId) { exists = FileManager.default.fileExists(atPath: url.path) }
        return exists
    }

    static func remove(sourceId: String) {
        if let url = file(for: sourceId) { try? FileManager.default.removeItem(at: url) }
        if let url = legacyFile(for: sourceId) { try? FileManager.default.removeItem(at: url) }
        if let dir = pagesFolder() {
            let prefix = safe(sourceId) + "-"
            if let files = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) {
                for f in files where f.lastPathComponent.hasPrefix(prefix) {
                    try? FileManager.default.removeItem(at: f)
                }
            }
        }
    }

    static func loadAsync(sourceId: String, completion: @escaping (CatalogSnapshot?) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            let snap = load(sourceId: sourceId)
            DispatchQueue.main.async { completion(snap) }
        }
    }

    // MARK: - Pages VOD / séries (chargées à la demande, comme STBEmu)

    static func loadPage(sourceId: String, section: String, genre: String, page: Int) -> CachedPage? {
        guard let url = pageFile(sourceId: sourceId, section: section, genre: genre, page: page),
              let data = try? Data(contentsOf: url),
              let box = try? PropertyListDecoder().decode(CachedPage.self, from: data) else { return nil }
        return box
    }

    static func savePage(sourceId: String, section: String, genre: String, page: Int, box: CachedPage) {
        guard let url = pageFile(sourceId: sourceId, section: section, genre: genre, page: page) else { return }
        writeQueue.async {
            let encoder = PropertyListEncoder()
            encoder.outputFormat = .binary
            if let data = try? encoder.encode(box) {
                try? data.write(to: url, options: .atomic)
            }
        }
    }
}
