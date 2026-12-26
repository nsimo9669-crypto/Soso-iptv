import SwiftUI

/// Écran des séries : d'abord la liste des saisons (SAISON 1, SAISON 2…),
/// puis les épisodes de la saison choisie (ÉPISODE 1, ÉPISODE 2…), avec la
/// reprise de lecture en cours et l'enchaînement automatique vers l'épisode
/// suivant dans le lecteur.
struct EpisodesView: View {
    @EnvironmentObject var app: AppModel
    /// Saison ouverte (nil = écran des saisons).
    @State private var saisonOuverte: Int? = nil
    @State private var sautSaisonUnique: Bool = false
    @State private var sel: Int = 0
    @State private var son: Bool = false
    @State private var accelerateur = Accelerateur()
    @State private var dernierChangementSaison = Date.distantPast

    private struct Ligne: Identifiable {
        let season: Int
        let number: Int
        let episode: Episode
        var id: String { "\(season)-\(number)-\(episode.id)" }
    }

    private var item: CatalogItem? { app.episodesItem }

    private var saisons: [Season] {
        (item?.seasons ?? []).sorted(by: { $0.number < $1.number })
    }

    /// Épisodes de la saison ouverte, dans l'ordre, sans en oublier aucun.
    private var episodes: [Ligne] {
        guard let n = saisonOuverte, let s = saisons.first(where: { $0.number == n }) else { return [] }
        return s.episodes.enumerated().map { i, e in
            Ligne(season: s.number, number: i + 1, episode: e)
        }
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear
                .frame(width: 1920, height: 1080)
                .contentShape(Rectangle())
            HeaderView(section: "SERIES", title: item?.name ?? "")
            if saisonOuverte == nil {
                listeSaisons
            } else {
                listeEpisodes
            }
            footer
        }
        .frame(width: 1920, height: 1080, alignment: .topLeading)
        .navigationSonore(alternance: son, onSelect: activateSelected,
                          onMove: { dir in move(dir) })
        .onExitCommand { retour() }
        .onAppear {
            preparer()
        }
        .onChange(of: app.episodesItem?.id) { _, _ in
            preparer()
        }
        .onChange(of: app.player?.id) { _, nouveau in
            if nouveau == nil { son.toggle() }
        }
        .onChange(of: saisons.count) { _, _ in
            // Les saisons viennent d'arriver : si la série n'en a qu'une on
            // entre directement dans ses épisodes.
            if saisonOuverte == nil, saisons.count == 1, let s = saisons.first {
                saisonOuverte = s.number
                sautSaisonUnique = true
                sel = premierePositionEpisodes()
            }
            clampSel()
        }
    }

    private func preparer() {
        let liste = saisons
        sel = 0
        accelerateur.reset()
        if liste.count == 1, let s = liste.first {
            saisonOuverte = s.number
            sautSaisonUnique = true
            sel = premierePositionEpisodes()
        } else {
            saisonOuverte = nil
            sautSaisonUnique = false
        }
    }

    private func clampSel() {
        let count = saisonOuverte == nil ? saisons.count : episodes.count
        if count == 0 { sel = 0 } else { sel = min(max(0, sel), count - 1) }
    }

    private func titreEcran() -> String {
        if let n = saisonOuverte {
            let count = episodes.count
            return "SAISON \(n)  ·  \(count) épisode\(count > 1 ? "s" : "")"
        }
        let count = saisons.count
        return "\(count) saison\(count > 1 ? "s" : "")"
    }

    // MARK: - Liste des saisons

    private var listeSaisons: some View {
        let all = saisons
        let total = all.count
        let visibleCount = 6
        let start = total <= visibleCount ? 0 : min(max(0, sel - 2), total - visibleCount)
        let end = min(total, start + visibleCount)
        let slice: [Season] = start < end ? Array(all[start..<end]) : []
        return VStack(alignment: .leading, spacing: 16) {
            titreSection(titreEcran())
            VStack(spacing: 12) {
                if total == 0 {
                    Text("Chargement des saisons…")
                        .font(.system(size: 24, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(width: 1260, height: 88, alignment: .leading)
                }
                ForEach(Array(slice.enumerated()), id: \.offset) { off, s in
                    let idx = start + off
                    saisonRow(s, selected: idx == sel)
                }
            }
            Spacer(minLength: 0)
        }
        .frame(width: 1260, alignment: .leading)
        .offset(x: 225, y: 132)
    }

    private func saisonRow(_ s: Season, selected: Bool) -> some View {
        let n = s.episodes.count
        let enCours = s.episodes.contains { app.resumePosition(for: $0.id) > 10 }
        var valeur = "\(n) épisode\(n > 1 ? "s" : "")"
        if enCours { valeur += "  ·  ▶ en cours" }
        return RowView(title: "SAISON \(s.number)", showCat: false, showStar: false,
                       selected: selected, width: 1260, height: 88, fontSize: 28, value: valeur)
    }

    // MARK: - Liste des épisodes de la saison ouverte

    private var listeEpisodes: some View {
        let all = episodes
        let total = all.count
        let visibleCount = 6
        let start = total <= visibleCount ? 0 : min(max(0, sel - 2), total - visibleCount)
        let end = min(total, start + visibleCount)
        let slice: [Ligne] = start < end ? Array(all[start..<end]) : []
        return VStack(alignment: .leading, spacing: 16) {
            titreSection(titreEcran())
            VStack(spacing: 12) {
                if total == 0 {
                    Text("Aucun épisode pour cette saison.")
                        .font(.system(size: 24, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(width: 1260, height: 88, alignment: .leading)
                }
                ForEach(Array(slice.enumerated()), id: \.offset) { off, ligne in
                    let idx = start + off
                    episodeRow(ligne, selected: idx == sel)
                }
            }
            Spacer(minLength: 0)
        }
        .frame(width: 1260, alignment: .leading)
        .offset(x: 225, y: 132)
    }

    private func episodeRow(_ ligne: Ligne, selected: Bool) -> some View {
        let ep = ligne.episode
        let reprise = app.resumePosition(for: ep.id)
        let dureeSec = Double((ep.duration ?? 0) * 60)
        let ratio: Double = (dureeSec > 0 && reprise > 10) ? min(1, reprise / dureeSec) : 0
        let nom = nomEpisode(ep, saison: ligne.season, numero: ligne.number)
        let titre = nom.isEmpty ? "ÉPISODE \(ligne.number)" : "ÉPISODE \(ligne.number)  ·  \(nom)"
        var valeur = ""
        if let d = ep.duration { valeur = "\(d) min" }
        if reprise > 10 {
            let r = timeString(reprise)
            valeur = valeur.isEmpty ? "▶ repris à \(r)" : valeur + "  ·  ▶ repris à \(r)"
        }
        return RowView(title: titre, showCat: false, showStar: false,
                       selected: selected, width: 1260, height: 88, fontSize: 26, value: valeur)
            .overlay(alignment: .bottomLeading) {
                if ratio > 0 {
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.white.opacity(0.22))
                            Capsule().fill(selected ? Color(hex: 0x3E76B0) : Color(hex: 0xE0A94A))
                                .frame(width: max(4, geo.size.width * CGFloat(ratio)))
                        }
                    }
                    .frame(height: 5)
                    .padding(.horizontal, 12)
                    .padding(.bottom, 5)
                }
            }
    }

    /// Nom propre de l'épisode, sans le préfixe « Série — S1 ».
    private func nomEpisode(_ ep: Episode, saison: Int, numero: Int) -> String {
        var t = ep.title
        if let r = t.range(of: " — S\(saison) ") {
            t = String(t[r.upperBound...])
        }
        t = t.trimmingCharacters(in: .whitespacesAndNewlines)
        let plie = t.folding(options: .diacriticInsensitive, locale: nil).lowercased()
        let generiques = ["episode \(numero)", "e\(numero)", "s\(saison) e\(numero)", "s\(saison)e\(numero)"]
        if t.isEmpty || generiques.contains(plie) { return "" }
        return t
    }

    private func titreSection(_ t: String) -> some View {
        Text(t)
            .font(.system(size: 36, weight: .bold))
            .foregroundColor(.white)
            .frame(width: 1260, height: 44, alignment: .leading)
    }

    private func timeString(_ s: Double) -> String {
        let total = max(0, Int(s))
        let h = total / 3600
        let m = (total % 3600) / 60
        let sec = total % 60
        if h > 0 { return String(format: "%d:%02d:%02d", h, m, sec) }
        return String(format: "%02d:%02d", m, sec)
    }

    private var footer: some View {
        let total = saisonOuverte == nil ? saisons.count : episodes.count
        let pos = total == 0 ? 0 : sel + 1
        let nom = saisonOuverte == nil ? "SAISONS" : "ÉPISODES"
        let aide = saisonOuverte == nil
            ? "▲▼ Choisir   ·   OK Ouvrir   ·   Échap Retour"
            : "▲▼ Choisir   ◀ ▶ Saison   ·   OK Lire   ·   Échap Saisons"
        return Text("\(pos) / \(total) \(nom)   ·   \(aide)")
            .font(.system(size: 21, weight: .semibold))
            .foregroundColor(Color(hex: 0xDDE3EC))
            .offset(x: 225, y: 1080 - 114)
    }

    // MARK: - Navigation

    private func move(_ dir: MoveCommandDirection) {
        if saisonOuverte == nil {
            let count = saisons.count
            guard count > 0 else { return }
            switch dir {
            case .up:
                let pas = accelerateur.pas(dir)
                sel = max(0, sel - pas)
            case .down:
                let pas = accelerateur.pas(dir)
                sel = min(count - 1, sel + pas)
            default:
                break
            }
            return
        }
        let count = episodes.count
        guard count > 0 else { return }
        switch dir {
        case .up:
            let pas = accelerateur.pas(dir)
            sel = max(0, sel - pas)
        case .down:
            let pas = accelerateur.pas(dir)
            sel = min(count - 1, sel + pas)
        case .left:
            accelerateur.reset()
            changerSaison(-1)
        case .right:
            accelerateur.reset()
            changerSaison(1)
        default:
            break
        }
    }

    /// Saison précédente / suivante, avec anti-rebond : le balayage de la
    /// télécommande peut produire deux mouvements d'affilée.
    private func changerSaison(_ sens: Int) {
        let maintenant = Date()
        guard maintenant.timeIntervalSince(dernierChangementSaison) > 0.35 else { return }
        dernierChangementSaison = maintenant
        guard let actuelle = saisonOuverte, let i = saisons.firstIndex(where: { $0.number == actuelle }) else { return }
        let j = i + sens
        guard j >= 0, j < saisons.count else { return }
        saisonOuverte = saisons[j].number
        sautSaisonUnique = false
        sel = premierePositionEpisodes()
    }

    /// Première position utile dans la saison ouverte : l'épisode en cours
    /// s'il y en a un, sinon le début de la saison.
    private func premierePositionEpisodes() -> Int {
        let eps = episodes
        if let i = eps.firstIndex(where: { app.resumePosition(for: $0.episode.id) > 10 }) { return i }
        return 0
    }

    private func activateSelected() {
        accelerateur.reset()
        if saisonOuverte == nil {
            let list = saisons
            guard sel >= 0, sel < list.count else { return }
            saisonOuverte = list[sel].number
            sautSaisonUnique = false
            sel = premierePositionEpisodes()
            return
        }
        let all = episodes
        guard sel >= 0, sel < all.count, let it = item else { return }
        app.playEpisode(all[sel].episode, seriesName: it.name,
                        saison: all[sel].season, numero: all[sel].number)
    }

    private func retour() {
        if let n = saisonOuverte, !sautSaisonUnique {
            saisonOuverte = nil
            sel = saisons.firstIndex(where: { $0.number == n }) ?? 0
            accelerateur.reset()
        } else {
            app.back()
        }
    }
}
