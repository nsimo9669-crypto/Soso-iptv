import SwiftUI

struct EpisodesView: View {
    @EnvironmentObject var app: AppModel
    @State private var sel: Int = 0
    @FocusState private var focused: Bool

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
            Button {
                activateSelected()
            } label: {
                ZStack(alignment: .topLeading) {
                    Color.clear
                        .frame(width: 1280, height: 720)
                        .contentShape(Rectangle())
                    HeaderView(section: "SERIES", title: item?.name ?? "")
                    leftList
                    rightInfo
                    footer
                }
                .frame(width: 1280, height: 720, alignment: .topLeading)
                .contentShape(Rectangle())
            }
            .buttonStyle(PlainButtonStyle())
            .focused($focused)
            .focusEffectDisabled()
            .onMoveCommand { dir in move(dir) }
        }
        .frame(width: 1280, height: 720, alignment: .topLeading)
        .onExitCommand { app.back() }
        .onAppear {
            DispatchQueue.main.async { focused = true }
            clampSel()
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
        let visibleCount = 5
        let start = total <= visibleCount ? 0 : min(max(0, sel - 2), total - visibleCount)
        let end = min(total, start + visibleCount)
        let slice: [(season: Int, episode: Episode)] = start < end ? Array(all[start..<end]) : []
        return ZStack(alignment: .top) {
            VStack(spacing: 8) {
                if total == 0 {
                    Text("Chargement des épisodes…")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(width: 352, height: 54)
                }
                ForEach(Array(slice.enumerated()), id: \.offset) { off, row in
                    let idx = start + off
                    if idx == 0 || all[idx].season != all[idx - 1].season {
                        HStack {
                            Text("SAISON \(row.season)")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundColor(.white)
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 12)
                        .frame(width: 352, height: 36)
                        .background(RoundedRectangle(cornerRadius: 5).fill(Color(hex: 0x092678, alpha: 0.55)))
                        .overlay(RoundedRectangle(cornerRadius: 5).stroke(Color(hex: 0x6EA0FF, alpha: 0.30), lineWidth: 1))
                    }
                    epRow(idx, row.episode)
                }
                Spacer(minLength: 0)
            }
            .padding(.vertical, 4)
        }
        .frame(width: 352, height: 520, alignment: .top)
        .offset(x: 150, y: 94)
    }

    private func epRow(_ i: Int, _ ep: Episode) -> some View {
        let isSel = i == sel
        return HStack(spacing: 10) {
            ZStack {
                Color.white
                Text("E\(i + 1)")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(Color(hex: 0x0A2A6B))
            }
            .frame(width: 44, height: 44)
            .clipShape(RoundedRectangle(cornerRadius: 4))

            VStack(alignment: .leading, spacing: 2) {
                Text(ep.title)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(.white)
                    .lineLimit(1)
                if let d = ep.duration {
                    HStack(spacing: 5) {
                        Image(systemName: "clock").font(.system(size: 11, weight: .semibold))
                        Text("\(d) min").font(.system(size: 12, weight: .semibold))
                    }
                    .foregroundColor(isSel ? Color(hex: 0xF2F7FF) : Color(hex: 0xD7E5FF))
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .frame(width: 352, height: 64)
        .background(
            RoundedRectangle(cornerRadius: 5).fill(
                LinearGradient(colors: isSel ? [Color(hex: 0x6EA3FF), Color(hex: 0x2A63DC)] : [Color(hex: 0x1E63E8), Color(hex: 0x123EA8)],
                               startPoint: .leading, endPoint: .trailing))
        )
        .overlay(RoundedRectangle(cornerRadius: 5).stroke(isSel ? Color.white : Color(hex: 0x82B9FF, alpha: 0.22), lineWidth: isSel ? 2 : 1))
    }

    private var rightInfo: some View {
        let it = item
        return VStack(alignment: .leading, spacing: 10) {
            Text((it?.name ?? "") + (it?.year != nil ? " (\(String(it?.year ?? 0)))" : ""))
                .font(.system(size: 30, weight: .semibold))
                .foregroundColor(.white)
            if let d = it?.desc, !d.isEmpty {
                Text(d)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(Color(hex: 0xD7E5FF))
            }
            if let d = it?.director, !d.isEmpty {
                Text(d)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(Color(hex: 0xD7E5FF))
            }
            Spacer(minLength: 0)
        }
        .frame(width: 706, alignment: .leading)
        .offset(x: 536, y: 70)
    }

    private var footer: some View {
        Text("\(rows.count) ÉPISODES.")
            .font(.system(size: 15, weight: .semibold))
            .foregroundColor(Color(hex: 0xE2ECFF))
            .offset(x: 150, y: 720 - 76)
    }

    private func move(_ dir: MoveCommandDirection) {
        let count = rows.count
        guard count > 0 else { return }
        switch dir {
        case .up:
            sel = max(0, sel - 1)
        case .down:
            sel = min(count - 1, sel + 1)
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
