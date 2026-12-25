import SwiftUI

struct EpisodesView: View {
    @EnvironmentObject var app: AppModel
    @State private var sel: Int = 0
    @FocusState private var focus: EpFocus?

    enum EpFocus: Hashable { case ep(Int) }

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
            HeaderView(section: "SERIES", title: item?.name ?? "")
            leftList
            rightInfo
            footer
        }
        .onExitCommand { app.back() }
    }

    private var leftList: some View {
        ScrollViewReader { proxy in
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 8) {
                    if let it = item {
                        ForEach(it.seasons) { season in
                            HStack {
                                Text("SAISON \(season.number)")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundColor(.white)
                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, 12)
                            .frame(width: 352, height: 40)
                            .background(RoundedRectangle(cornerRadius: 5).fill(Color(hex: 0x092678, alpha: 0.55)))
                            .overlay(RoundedRectangle(cornerRadius: 5).stroke(Color(hex: 0x6EA0FF, alpha: 0.30), lineWidth: 1))

                            ForEach(season.episodes) { ep in
                                let idx = rowIndex(ep.id)
                                Button {
                                    sel = idx
                                    app.playEpisode(ep, seriesName: it.name)
                                } label: {
                                    epRow(idx, ep)
                                }
                                .buttonStyle(PlainButtonStyle())
                                .focused($focus, equals: .ep(idx))
                                .id(idx)
                            }
                        }
                    }
                }
                .padding(.vertical, 4)
            }
            .frame(width: 352, height: 520, alignment: .top)
            .offset(x: 150, y: 94)
            .onChange(of: focus) { f in
                if case .ep(let i) = f {
                    sel = i
                    withAnimation(.easeOut(duration: 0.15)) { proxy.scrollTo(i, anchor: .center) }
                }
            }
        }
    }

    private func rowIndex(_ epId: String) -> Int {
        rows.firstIndex { $0.episode.id == epId } ?? 0
    }

    private func epRow(_ i: Int, _ ep: Episode) -> some View {
        let isSel = focus == .ep(i)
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
}
