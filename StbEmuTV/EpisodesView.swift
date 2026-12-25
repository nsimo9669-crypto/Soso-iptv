import SwiftUI

struct EpisodesView: View {
    @EnvironmentObject var app: AppModel
    @State private var sel: Int = 0
    @State private var son: Bool = false
    @State private var accelerateur = Accelerateur()
    @State private var enGrille: Bool = true

    private struct Ligne: Identifiable {
        let season: Int
        let number: Int
        let episode: Episode
        var id: String { "\(season)-\(number)-\(episode.id)" }
    }

    private var item: CatalogItem? { app.episodesItem }

    /// Liste plate et stable : saisons dans l'ordre croissant, puis épisodes
    /// dans l'ordre donné par le portail. L'indice de sélection ne dépend que
    /// de cette liste : il ne « vadrouille » plus d'une saison à l'autre.
    private var rows: [Ligne] {
        guard let it = item else { return [] }
        var out: [Ligne] = []
        for s in it.seasons.sorted(by: { $0.number < $1.number }) {
            for (i, e) in s.episodes.enumerated() {
                out.append(Ligne(season: s.number, number: i + 1, episode: e))
            }
        }
        return out
    }

    private var menuActions: [TVMenuAction] {
        var acts: [TVMenuAction] = []
        if enGrille {
            acts.append(TVMenuAction(title: "AFFICHER EN LISTE", symbol: "list.bullet") {
                enGrille = false
            })
        } else {
            acts.append(TVMenuAction(title: "AFFICHER EN GRILLE", symbol: "square.grid.2x2") {
                enGrille = true
            })
        }
        acts.append(TVMenuAction(title: "SAISON PRÉCÉDENTE", symbol: "arrow.left") {
            changerSaison(-1)
        })
        acts.append(TVMenuAction(title: "SAISON SUIVANTE", symbol: "arrow.right") {
            changerSaison(1)
        })
        return acts
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear
                .frame(width: 1920, height: 1080)
                .contentShape(Rectangle())
            HeaderView(section: "SERIES", title: item?.name ?? "")
            if enGrille {
                grilleEpisodes
            } else {
                leftList
            }
            rightInfo
            footer
        }
        .frame(width: 1920, height: 1080, alignment: .topLeading)
        .navigationSonore(alternance: son, menu: menuActions, onSelect: activateSelected,
                          onMove: { dir in move(dir) })
        .onExitCommand { app.back() }
        .onAppear {
            clampSel()
        }
        .onChange(of: app.episodesItem?.id) { _, _ in
            sel = 0
            accelerateur.reset()
            clampSel()
        }
        .onChange(of: app.player?.id) { _, nouveau in
            if nouveau == nil { son.toggle() }
        }
        .onChange(of: rows.count) { _, _ in
            clampSel()
        }
    }

    private func clampSel() {
        let count = rows.count
        if count == 0 { sel = 0 } else { sel = min(max(0, sel), count - 1) }
    }

    private func saisonCourante() -> Int? {
        rows.indices.contains(sel) ? rows[sel].season : nil
    }

    private func nombreEpisodesSaison(_ s: Int) -> Int {
        rows.filter { $0.season == s }.count
    }

    private func headerSaison() -> some View {
        let s = saisonCourante() ?? 1
        let n = nombreEpisodesSaison(s)
        return HStack(spacing: 10) {
            Text("SAISON \(s)")
                .font(.system(size: 24, weight: .heavy))
                .foregroundColor(.white)
            Text("\(n) épisode\(n > 1 ? "s" : "")")
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(Color(hex: 0xCFE2FF))
            Spacer(minLength: 0)
            Text("MENU (appui long) : liste / saison")
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(.white.opacity(0.45))
        }
        .frame(width: 861, height: 34, alignment: .leading)
    }

    // MARK: - Affichage en grille (comme les séries)

    private var grilleEpisodes: some View {
        let all = rows
        let total = all.count
        let cols = 4
        let totalRows = total == 0 ? 0 : Int(ceil(Double(total) / Double(cols)))
        let currentRow = sel / cols
        let startRow = totalRows <= 3 ? 0 : min(max(0, currentRow - 1), totalRows - 3)
        let endRow = min(totalRows, startRow + 3)
        let startIdx = startRow * cols
        let endIdx = min(total, endRow * cols)
        let slice: [Ligne] = startIdx < endIdx ? Array(all[startIdx..<endIdx]) : []
        let gridCols = Array(repeating: GridItem(.fixed(198), spacing: 22.5, alignment: .top), count: cols)
        return VStack(alignment: .leading, spacing: 14) {
            if total > 0 {
                headerSaison()
                LazyVGrid(columns: gridCols, spacing: 24) {
                    ForEach(Array(slice.enumerated()), id: \.offset) { off, ligne in
                        let idx = startIdx + off
                        carteEpisode(ligne, selected: idx == sel)
                    }
                }
            } else {
                Text("Chargement des épisodes…")
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundColor(.white)
                    .frame(width: 528, height: 81)
            }
        }
        .frame(width: 861, height: 855, alignment: .topLeading)
        .offset(x: 225, y: 150)
    }

    private func carteEpisode(_ ligne: Ligne, selected: Bool) -> some View {
        let ep = ligne.episode
        let reprise = app.resumePosition(for: ep.id)
        let dureeSec = Double((ep.duration ?? 0) * 60)
        let ratio: Double = (dureeSec > 0 && reprise > 10) ? min(1, reprise / dureeSec) : 0
        let couleurs = paletteColors(item?.name ?? "Série")
        let poster = item?.poster
        return ZStack(alignment: .topLeading) {
            LinearGradient(colors: [couleurs[0], couleurs[1], couleurs[2]],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
                .frame(width: 198, height: 230)
            if let poster, !poster.isEmpty {
                CachedImage(url: poster)
                    .frame(width: 198, height: 230)
                    .clipped()
            }
            LinearGradient(colors: [Color.black.opacity(0.05), Color.black.opacity(0.82)],
                           startPoint: .center, endPoint: .bottom)
                .frame(width: 198, height: 230)
            Text("S\(ligne.season) E\(ligne.number)")
                .font(.system(size: 19, weight: .heavy))
                .foregroundColor(Color(hex: 0x0A2A6B))
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(RoundedRectangle(cornerRadius: 6).fill(Color.white))
                .padding(10)
            VStack(alignment: .leading, spacing: 5) {
                Spacer(minLength: 0)
                Text(ep.title)
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(.white)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                HStack(spacing: 8) {
                    if let d = ep.duration {
                        Text("\(d) min")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(Color(hex: 0xD7E5FF))
                    }
                    if reprise > 10 {
                        Text("▶ \(timeString(reprise))")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(Color(hex: 0xFFD700))
                    }
                }
            }
            .padding(10)
            .frame(width: 198, height: 230, alignment: .bottomLeading)
            if ratio > 0 {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Color.black.opacity(0.55)
                        Color(hex: 0xFFD700)
                            .frame(width: max(3, geo.size.width * CGFloat(ratio)))
                    }
                }
                .frame(height: 6)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            }
        }
        .frame(width: 198, height: 230)
        .clipShape(RoundedRectangle(cornerRadius: 9))
        .overlay(RoundedRectangle(cornerRadius: 9)
            .stroke(selected ? Color(hex: 0xFFD700) : Color.clear, lineWidth: 4.5))
        .scaleEffect(selected ? 1.04 : 1.0)
        .animation(.easeOut(duration: 0.1), value: selected)
    }

    // MARK: - Affichage en liste

    private var leftList: some View {
        let all = rows
        let total = all.count
        let visibleCount = 5
        let start = total <= visibleCount ? 0 : min(max(0, sel - 2), total - visibleCount)
        let end = min(total, start + visibleCount)
        let slice: [Ligne] = start < end ? Array(all[start..<end]) : []
        return ZStack(alignment: .top) {
            VStack(spacing: 12) {
                if total == 0 {
                    Text("Chargement des épisodes…")
                        .font(.system(size: 24, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(width: 528, height: 81)
                }
                ForEach(Array(slice.enumerated()), id: \.offset) { off, ligne in
                    let idx = start + off
                    if idx == start || all[idx - 1].season != ligne.season {
                        saisonHeader(ligne.season, nombre: nombreEpisodesSaison(ligne.season))
                    }
                    ligneEpisode(ligne, selected: idx == sel)
                }
                Spacer(minLength: 0)
            }
            .padding(.vertical, 6)
        }
        .frame(width: 528, height: 780, alignment: .top)
        .offset(x: 225, y: 141)
    }

    private func saisonHeader(_ saison: Int, nombre: Int) -> some View {
        HStack(spacing: 10) {
            Text("SAISON \(saison)")
                .font(.system(size: 22, weight: .heavy))
                .foregroundColor(.white)
            Spacer(minLength: 0)
            Text("\(nombre) épisode\(nombre > 1 ? "s" : "")")
                .font(.system(size: 17, weight: .semibold))
                .foregroundColor(Color(hex: 0xCFE2FF))
        }
        .padding(.horizontal, 15)
        .frame(width: 528, height: 40)
        .background(RoundedRectangle(cornerRadius: 7).fill(Color(hex: 0x0A2A6B, alpha: 0.88)))
        .overlay(RoundedRectangle(cornerRadius: 7).stroke(Color(hex: 0x6EA0FF, alpha: 0.35), lineWidth: 1))
    }

    private func ligneEpisode(_ ligne: Ligne, selected: Bool) -> some View {
        let ep = ligne.episode
        let reprise = app.resumePosition(for: ep.id)
        let dureeSec = Double((ep.duration ?? 0) * 60)
        let ratio: Double = (dureeSec > 0 && reprise > 10) ? min(1, reprise / dureeSec) : 0

        return HStack(spacing: 15) {
            ZStack {
                Color.white
                Text("S\(ligne.season) E\(ligne.number)")
                    .font(.system(size: 15, weight: .heavy))
                    .foregroundColor(Color(hex: 0x0A2A6B))
                    .lineLimit(1)
                    .minimumScaleFactor(0.55)
            }
            .frame(width: 88, height: 66)
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6)
                .stroke(selected ? Color.white : Color(hex: 0x6EA0FF, alpha: 0.3), lineWidth: selected ? 3 : 1))

            VStack(alignment: .leading, spacing: 3) {
                Text(ep.title)
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundColor(selected ? Color(hex: 0x0A2A6B) : .white)
                    .lineLimit(1)
                HStack(spacing: 10) {
                    if let d = ep.duration {
                        HStack(spacing: 6) {
                            Image(systemName: "clock").font(.system(size: 15, weight: .semibold))
                            Text("\(d) min").font(.system(size: 17, weight: .semibold))
                        }
                    }
                    if reprise > 10 {
                        HStack(spacing: 6) {
                            Image(systemName: "play.fill").font(.system(size: 14, weight: .bold))
                            Text("Repris à \(timeString(reprise))")
                                .font(.system(size: 17, weight: .bold))
                        }
                        .foregroundColor(selected ? Color(hex: 0x0A2A6B) : Color(hex: 0xFFD700))
                    }
                }
                .foregroundColor(selected ? Color(hex: 0x0A2A6B).opacity(0.85) : Color(hex: 0xD7E5FF))
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 15)
        .frame(width: 528, height: 96)
        .background(
            RoundedRectangle(cornerRadius: 7.5).fill(
                LinearGradient(colors: selected
                               ? [Color.white, Color(hex: 0xEEF4FF)]
                               : [Color(hex: 0x1E63E8), Color(hex: 0x123EA8)],
                               startPoint: .leading, endPoint: .trailing))
        )
        .overlay(RoundedRectangle(cornerRadius: 7.5)
            .stroke(selected ? Color(hex: 0xFFD700) : Color(hex: 0x82B9FF, alpha: 0.22),
                    lineWidth: selected ? 2.5 : 1))
        .overlay(alignment: .bottomLeading) {
            if ratio > 0 {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.25))
                        Capsule().fill(selected ? Color(hex: 0x1E63E8) : Color(hex: 0x38BDF8))
                            .frame(width: max(4, geo.size.width * CGFloat(ratio)))
                    }
                }
                .frame(height: 5)
                .padding(.horizontal, 10)
                .padding(.bottom, 5)
            }
        }
    }

    private func timeString(_ s: Double) -> String {
        let total = max(0, Int(s))
        let h = total / 3600
        let m = (total % 3600) / 60
        let sec = total % 60
        if h > 0 { return String(format: "%d:%02d:%02d", h, m, sec) }
        return String(format: "%02d:%02d", m, sec)
    }

    // MARK: - Fiche de la série

    private var rightInfo: some View {
        let it = item
        let total = rows.count
        let nbSaisons = it?.seasons.count ?? 0
        return VStack(alignment: .leading, spacing: 15) {
            Text((it?.name ?? "") + (it?.year != nil ? " (\(String(it?.year ?? 0)))" : ""))
                .font(.system(size: 45, weight: .semibold))
                .foregroundColor(.white)
            if nbSaisons > 0, total > 0 {
                Text("\(nbSaisons) saison\(nbSaisons > 1 ? "s" : "") · \(total) épisode\(total > 1 ? "s" : "")")
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundColor(Color(hex: 0xCFE2FF))
            }
            if let d = it?.desc, !d.isEmpty {
                Text(d)
                    .font(.system(size: 25.5, weight: .semibold))
                    .foregroundColor(Color(hex: 0xD7E5FF))
            }
            if let d = it?.director, !d.isEmpty {
                Text(d)
                    .font(.system(size: 25.5, weight: .semibold))
                    .foregroundColor(Color(hex: 0xD7E5FF))
            }
            Spacer(minLength: 0)
        }
        .frame(width: 757.5, alignment: .leading)
        .offset(x: 1102.5, y: 99)
    }

    private var footer: some View {
        let total = rows.count
        let pos = total == 0 ? 0 : sel + 1
        let saison = rows.indices.contains(sel) ? "S\(rows[sel].season) E\(rows[sel].number)" : ""
        let aide = enGrille
            ? "▲▼ ◀▶ Choisir   ·   OK Lire"
            : "▲▼ Choisir   ◀ ▶ Saison   ·   OK Lire"
        return Text("\(pos) / \(total) ÉPISODES \(saison)   ·   \(aide)")
            .font(.system(size: 21, weight: .semibold))
            .foregroundColor(Color(hex: 0xE2ECFF))
            .offset(x: 225, y: 1080 - 114)
    }

    // MARK: - Navigation

    private func move(_ dir: MoveCommandDirection) {
        let all = rows
        let count = all.count
        guard count > 0 else { return }
        switch dir {
        case .up:
            let pas = accelerateur.pas(dir)
            sel = max(0, sel - (enGrille ? 4 * pas : pas))
        case .down:
            let pas = accelerateur.pas(dir)
            sel = min(count - 1, sel + (enGrille ? 4 * pas : pas))
        case .left:
            accelerateur.reset()
            if enGrille {
                sel = max(0, sel - 1)
            } else {
                changerSaison(-1)
            }
        case .right:
            accelerateur.reset()
            if enGrille {
                sel = min(count - 1, sel + 1)
            } else {
                changerSaison(1)
            }
        default:
            break
        }
    }

    /// Saut direct en tête de la saison précédente ou suivante.
    private func changerSaison(_ sens: Int) {
        let all = rows
        guard all.indices.contains(sel) else { return }
        let saisonCourante = all[sel].season
        if sens < 0 {
            guard let precedente = all.last(where: { $0.season < saisonCourante })?.season,
                  let i = all.firstIndex(where: { $0.season == precedente }) else { return }
            sel = i
        } else {
            guard let suivante = all.first(where: { $0.season > saisonCourante })?.season,
                  let i = all.firstIndex(where: { $0.season == suivante }) else { return }
            sel = i
        }
    }

    private func activateSelected() {
        let all = rows
        guard sel >= 0, sel < all.count, let it = item else { return }
        accelerateur.reset()
        app.playEpisode(all[sel].episode, seriesName: it.name,
                        saison: all[sel].season, numero: all[sel].number)
    }
}
