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

    /// Résolu une seule fois (thread-safe) : appelé depuis la file
    /// d'écriture et depuis le fil principal en même temps.
    private static let dossier: URL? = {
        guard let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first else { return nil }
        let dir = base.appendingPathComponent("CatalogCache", isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }()

    private static func folder() -> URL? { dossier }

    private static let writeQueue = DispatchQueue(label: "catalog.cache.write", qos: .utility)

    private static func file(for sourceId: String) -> URL? {
        let safe = sourceId.replacingOccurrences(of: "/", with: "_")
        return folder()?.appendingPathComponent("catalog-\(safe).plist")
    }

    private static func legacyFile(for sourceId: String) -> URL? {
        let safe = sourceId.replacingOccurrences(of: "/", with: "_")
        return folder()?.appendingPathComponent("catalog-\(safe).json")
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
    }

    static func loadAsync(sourceId: String, completion: @escaping (CatalogSnapshot?) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            let snap = load(sourceId: sourceId)
            DispatchQueue.main.async { completion(snap) }
        }
    }
}
