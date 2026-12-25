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

enum CatalogCache {

    private static func folder() -> URL? {
        guard let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first else { return nil }
        let dir = base.appendingPathComponent("CatalogCache", isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    private static func file(for sourceId: String) -> URL? {
        let safe = sourceId.replacingOccurrences(of: "/", with: "_")
        return folder()?.appendingPathComponent("catalog-\(safe).json")
    }

    static func save(sourceId: String, snapshot: CatalogSnapshot) {
        guard let url = file(for: sourceId) else { return }
        DispatchQueue.global(qos: .utility).async {
            if let data = try? JSONEncoder().encode(snapshot) {
                try? data.write(to: url, options: .atomic)
            }
        }
    }

    static func load(sourceId: String) -> CatalogSnapshot? {
        guard let url = file(for: sourceId), let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(CatalogSnapshot.self, from: data)
    }

    static func hasCache(sourceId: String) -> Bool {
        guard let url = file(for: sourceId) else { return false }
        return FileManager.default.fileExists(atPath: url.path)
    }

    static func remove(sourceId: String) {
        guard let url = file(for: sourceId) else { return }
        try? FileManager.default.removeItem(at: url)
    }

    static func loadAsync(sourceId: String, completion: @escaping (CatalogSnapshot?) -> Void) {
        guard let url = file(for: sourceId) else { completion(nil); return }
        DispatchQueue.global(qos: .userInitiated).async {
            var snap: CatalogSnapshot? = nil
            if let data = try? Data(contentsOf: url) {
                snap = try? JSONDecoder().decode(CatalogSnapshot.self, from: data)
            }
            DispatchQueue.main.async { completion(snap) }
        }
    }
}
