import Foundation
import CryptoKit
import Combine

/// Contrôle parental (2.84) : un code PIN à 4 chiffres protège l'accès aux
/// réglages et la lecture des chaînes / catégories verrouillées.
///
/// Le PIN n'est jamais stocké en clair : seul son empreinte SHA-256 salée
/// reste dans UserDefaults. Les verrous (catégories, chaînes) sont des noms /
/// identifiants, conservés séparément pour ne pas toucher au catalogue.
final class ParentalControl: ObservableObject {

    static let shared = ParentalControl()

    private let defaults = UserDefaults.standard
    private enum Keys {
        static let enabled = "haizer.parental.enabled"
        static let categories = "haizer.parental.categories"
        static let items = "haizer.parental.items"
        static let pinHash = "haizer.parental.pinhash"
        static let pinSalt = "haizer.parental.pinsalt"
    }

    @Published var enabled: Bool {
        didSet { defaults.set(enabled, forKey: Keys.enabled) }
    }

    /// Catégories d'images / contenus verrouillés (nom de catégorie).
    @Published var lockedCategories: Set<String> {
        didSet { defaults.set(Array(lockedCategories).sorted(), forKey: Keys.categories) }
    }

    /// Chaînes verrouillées : identifiant -> nom affiché (pour la liste des réglages).
    @Published var lockedItemNames: [String: String] {
        didSet { defaults.set(lockedItemNames, forKey: Keys.items) }
    }

    private init() {
        enabled = defaults.bool(forKey: Keys.enabled)
        lockedCategories = Set(defaults.stringArray(forKey: Keys.categories) ?? [])
        lockedItemNames = (defaults.dictionary(forKey: Keys.items) as? [String: String]) ?? [:]
    }

    // MARK: Code PIN

    var hasPin: Bool {
        guard let hash = defaults.string(forKey: Keys.pinHash) else { return false }
        return !hash.isEmpty
    }

    private static func empreinte(_ pin: String, salt: String) -> String {
        let digest = SHA256.hash(data: Data("\(salt):\(pin)".utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    /// Enregistre un nouveau code PIN (4 chiffres décimaux).
    @discardableResult
    func setPin(_ pin: String) -> Bool {
        let propre = pin.trimmingCharacters(in: .whitespacesAndNewlines)
        // Chiffres ASCII uniquement : isNumber laisserait passer les chiffres
        // arabes/indiens (٤, ४…), impossibles à ressaisir au clavier de l'app.
        guard propre.count == 4, propre.unicodeScalars.allSatisfy({ $0 >= "0" && $0 <= "9" }) else { return false }
        let salt = UUID().uuidString
        defaults.set(salt, forKey: Keys.pinSalt)
        defaults.set(Self.empreinte(propre, salt: salt), forKey: Keys.pinHash)
        return true
    }

    /// Vérifie le code PIN. Échec fermé : sans empreinte enregistrée, aucun
    /// code n'est accepté (le code a disparu → le verrou reste verrouillé,
    /// pas le contraire).
    func verify(_ pin: String) -> Bool {
        guard let hash = defaults.string(forKey: Keys.pinHash), !hash.isEmpty else { return false }
        let propre = pin.trimmingCharacters(in: .whitespacesAndNewlines)
        let salt = defaults.string(forKey: Keys.pinSalt) ?? ""
        // Comparaison en temps constant : la longueur est déjà fixée (64 hex),
        // le SHA-256 n'offre pas d'oracle de plus ici.
        let candidate = Self.empreinte(propre, salt: salt)
        var diff = 0
        for (a, b) in zip(candidate.unicodeScalars, hash.unicodeScalars) { diff |= Int(a.value ^ b.value) }
        return diff == 0
    }

    /// Efface le code et désactive le contrôle.
    func removePin() {
        defaults.removeObject(forKey: Keys.pinHash)
        defaults.removeObject(forKey: Keys.pinSalt)
        enabled = false
    }

    // MARK: Verrous

    func isLocked(_ item: MediaItem) -> Bool {
        guard enabled else { return false }
        if lockedItemNames[item.id] != nil { return true }
        if lockedCategories.contains(item.category) { return true }
        return false
    }

    func isCategoryLocked(_ name: String) -> Bool {
        enabled && lockedCategories.contains(name)
    }

    func isItemLocked(_ id: String) -> Bool {
        enabled && lockedItemNames[id] != nil
    }

    func toggleCategory(_ name: String) {
        if lockedCategories.contains(name) {
            lockedCategories.remove(name)
        } else {
            lockedCategories.insert(name)
        }
    }

    func toggleItem(_ item: MediaItem) {
        if lockedItemNames[item.id] != nil {
            lockedItemNames.removeValue(forKey: item.id)
        } else {
            lockedItemNames[item.id] = item.name
        }
    }

    func unlockItem(_ id: String) {
        lockedItemNames.removeValue(forKey: id)
    }

    func unlockCategory(_ name: String) {
        lockedCategories.remove(name)
    }
}
