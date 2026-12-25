import SwiftUI

struct EpisodesView: View {
    @EnvironmentObject var app: AppModel
    @State private var sel: Int = 0
    @State private var son: Bool = false
    @State private var accelerateur = Accelerateur()

    private var item: CatalogItem? { app.episodesItem }

    private var rows: [(season: Int, episode: Episode)] {
        guard let it = item else { return [] }
        var out: [(season: Int, episode: Episode)] = []
        for s in it.seasons {
            for e in s.episodes { out.append((s.number, e)) }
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
        .onChange(of: app.player?.id) { nouveau in
            if nouveau == nil { son.toggle() }
        }
        .onChange(of: rows.count) { _ in
            sel = 0
            clampSel()
        }
    }

    private func clampSel() {
        let count = rows.count
        if count == 0 { sel = 0 } else { sel = min(max(0, sel), count - 1) }
    }

    private var leftList: some View {
        let all = rows
        let total = all.count
        // Group by season for better navigation
        let grouped = Dictionary(grouping: all) { $0.season }
        let sortedKeys = grouped.keys.sorted(by: <)
        let visibleCount = 4  // show 4 season headers at a time
        let startKey = total == 0 ? 0 : min(max(0, sel / visibleCount), sortedKeys.count - visibleCount)
        let endKey = min(sortedKeys.count, startKey + visibleCount)
        let currentKeys = Array(sortedKeys[startKey..<endKey])
        
        return ZStack(alignment: .top) {
            VStack(spacing: 18) {
                if total == 0 {
                    Text("Chargement des épisodes…")
                        .font(.system(size: 24, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(width: 528, height: 81)
                }
                // Navigation par saisons
                ForEach(Array(currentKeys.enumerated()), id: \.element) { secIdx, season in
                    let episodes = grouped[season]!.sorted { $0.number < $1.number }
                    // Header de saison avec indication du nombre d'épisodes
                    HStack {
                        Text("SAISON \(season)")
                            .font(.system(size: 24, weight: .bold))
                            .foregroundColor(.white)
                            .frame(width: 528, height: 48)
                            .background(RoundedRectangle(cornerRadius: 9).fill(Color(hex: 0x0A2A6B, alpha: 0.7)))
                        Spacer(minLength: 0)
                        Text("\(grouped[season]!.count) eps")
                            .font(.system(size: 18, weight: .medium))
                            .foregroundColor(.white.opacity(0.6))
                    }
                    // Liste des épisodes de cette saison
                    ForEach(Array(episodes.enumerated()), id: \.offset) { off, ep in
                        let idx = (sortedKeys.firstIndex(of: season) ?? 0) * visibleCount + off + (startKey * visibleCount)
                        if idx == sel {
                            epRowSelected(idx, ep, season)
                        } else {
                            epRowNormal(idx, ep, season)
                        }
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.vertical, 6)
        }
        .frame(width: 528, height: 780, alignment: .top)
        .offset(x: 225, y: 141)
    }

    private func epRowSelected(_ idx: Int, _ ep: Episode, _ season: Int) -> some View {
        HStack(spacing: 15) {
            ZStack {
                Color.white
                Text("E\(idx + 1)")
                    .font(.system(size: 19.5, weight: .bold))
                    .foregroundColor(Color(hex: 0x0A2A6B))
            }
            .frame(width: 66, height: 66)
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.white, lineWidth: 3))
            
            VStack(alignment: .leading, spacing: 3) {
                Text(ep.title)
                    .font(.system(size: 22.5, weight: .semibold))
                    .foregroundColor(.white)
                    .lineLimit(1)
                if let d = ep.duration {
                    HStack(spacing: 7.5) {
                        Image(systemName: "clock").font(.system(size: 16.5, weight: .semibold))
                        Text("\(d) min").font(.system(size: 18, weight: .semibold))
                    }
                    .foregroundColor(Color(hex: 0xF2F7FF))
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 15)
        .frame(width: 528, height: 96)
        .background(
            RoundedRectangle(cornerRadius: 7.5).fill(Color(hex: 0xFFD700, alpha: 0.8))
        )
        .overlay(RoundedRectangle(cornerRadius: 7.5).stroke(Color.white, lineWidth: 2))
    }
    
    private func epRowNormal(_ idx: Int, _ ep: Episode, _ season: Int) -> some View {
        HStack(spacing: 15) {
            ZStack {
                Color.white
                Text("E\(idx + 1)")
                    .font(.system(size: 19.5, weight: .bold))
                    .foregroundColor(Color(hex: 0x0A2A6B))
            }
            .frame(width: 66, height: 66)
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color(hex: 0x6EA0FF, alpha: 0.22), lineWidth: 1))
            
            VStack(alignment: .leading, spacing: 3) {
                Text(ep.title)
                    .font(.system(size: 22.5, weight: .semibold))
                    .foregroundColor(.white)
                    .lineLimit(1)
                if let d = ep.duration {
                    HStack(spacing: 7.5) {
                        Image(systemName: "clock").font(.system(size: 16.5, weight: .semibold))
                        Text("\(d) min").font(.system(size: 18, weight: .semibold))
                    }
                    .foregroundColor(Color(hex: 0xD7E5FF))
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 15)
        .frame(width: 528, height: 96)
        .background(
            RoundedRectangle(cornerRadius: 7.5).fill(
                LinearGradient(colors: [Color(hex: 0x1E63E8), Color(hex: 0x123EA8)],
                               startPoint: .leading, endPoint: .trailing))
        )
        .overlay(RoundedRectangle(cornerRadius: 7.5).stroke(Color(hex: 0x82B9FF, alpha: 0.22), lineWidth: 1))
    }

    private var rightInfo: some View {
        let it = item
        return VStack(alignment: .leading, spacing: 15) {
            Text((it?.name ?? "") + (it?.year != nil ? " (\(String(it?.year ?? 0)))" : ""))
                .font(.system(size: 45, weight: .semibold))
                .foregroundColor(.white)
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
        Text("\(rows.count) ÉPISODES.")
            .font(.system(size: 22.5, weight: .semibold))
            .foregroundColor(Color(hex: 0xE2ECFF))
            .offset(x: 225, y: 1080 - 114)
    }

    private func move(_ dir: MoveCommandDirection) {
        let count = rows.count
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
    }

    private func activateSelected() {
        let all = rows
        guard sel >= 0, sel < all.count, let it = item else { return }
        app.playEpisode(all[sel].episode, seriesName: it.name)
    }
}
