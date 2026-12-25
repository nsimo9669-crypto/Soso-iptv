import Foundation

/// Accueil intelligent : mémorise, uniquement sur l'appareil, les chaînes
/// regardées à chaque heure de la journée pour proposer les plus regardées
/// en ce moment (aucune IA, aucun envoi sur Internet).
final class Habitudes {
    static let shared = Habitudes()
    private let cle = "habitudes.chaines"
    private init() {}

    private func lire() -> [String: [String: Int]] {
        guard let data = UserDefaults.standard.data(forKey: cle),
              let map = try? JSONDecoder().decode([String: [String: Int]].self, from: data) else {
            return [:]
        }
        return map
    }

    private func ecrire(_ map: [String: [String: Int]]) {
        if let data = try? JSONEncoder().encode(map) {
            UserDefaults.standard.set(data, forKey: cle)
        }
    }

    private var heure: String {
        String(Calendar.current.component(.hour, from: Date()))
    }

    /// Compte un visionnage de la chaîne pour l'heure courante.
    func noter(chaine id: String) {
        guard !id.isEmpty else { return }
        var data = lire()
        data[heure, default: [:]][id, default: 0] += 1
        ecrire(data)
    }

    /// Chaînes les plus regardées à cette heure-ci ; à défaut de données
    /// pour cette heure, les plus regardées toutes heures confondues.
    func suggestions(max: Int = 10) -> [String] {
        var data = lire()[heure] ?? [:]
        if data.isEmpty {
            for (_, d) in lire() {
                for (k, v) in d { data[k, default: 0] += v }
            }
        }
        return data.sorted { $0.value > $1.value }.prefix(max).map { $0.key }
    }
}
