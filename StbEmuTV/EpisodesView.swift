import SwiftUI

struct EpisodesView: View {
    @EnvironmentObject var app: AppModel
    @State private var sel: Int = 0
    @State private var son: Bool = false
    @State private var accelerateur = Accelerateur()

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

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear
                .frame(width: 1920, height: 1080)
                .contentShape(Rectangle())
            HeaderView(section: "SERIES", title: item?.name ?? "")
            leftList
            rightInfo
            footer
        }
        .frame(width: 1920, height: 1080, alignment: .topLeading)
        .navigationSonore(alternance: son, onSelect: activateSelected,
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

    // MARK: - Liste des épisodes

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
                        saisonHeader(ligne.season, nombre: all.filter { $0.season == ligne.season }.count)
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
                            .frame(width: max(4, geo.size.width * ratio))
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
        .frame(width: 1059, alignment: .leading)
        .offset(x: 804, y: 105)
    }

    private var footer: some View {
        let total = rows.count
        let pos = total == 0 ? 0 : sel + 1
        let saison = rows.indices.contains(sel) ? "S\(rows[sel].season) E\(rows[sel].number)" : ""
        return Text("\(pos) / \(total) ÉPISODES \(saison)   ·   ▲▼ Choisir   ◀ ▶ Saison   OK Lire")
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
        app.playEpisode(all[sel].episode, seriesName: it.name)
    }
}
