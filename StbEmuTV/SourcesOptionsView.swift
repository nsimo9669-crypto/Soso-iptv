import SwiftUI

/// OPTIONS des sources : on entre ici pour retrouver toutes les sources,
/// puis le menu de chacune (activer, modifier, resynchroniser, déplacer,
/// supprimer).
struct SourcesOptionsView: View {
    @EnvironmentObject var app: AppModel
    @FocusState private var focused: Bool
    @State private var sel: Int = 0

    private var list: [Source] { app.sources }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Button {
                activate()
            } label: {
                ZStack(alignment: .topLeading) {
                    Color.clear
                        .frame(width: 1920, height: 1080)
                        .contentShape(Rectangle())
                    HeaderView(section: "SOURCES", title: "OPTIONS")
                    listPanel
                    footer
                }
                .frame(width: 1920, height: 1080, alignment: .topLeading)
                .contentShape(Rectangle())
            }
            .buttonStyle(BoutonSansEffet())
            .focused($focused)
            .focusEffectDisabled()
            .onMoveCommand { dir in move(dir) }
        }
        .frame(width: 1920, height: 1080, alignment: .topLeading)
        .onExitCommand { app.back() }
        .onAppear {
            clampSel()
            DispatchQueue.main.async { focused = true }
        }
    }

    private func clampSel() {
        let n = list.count
        sel = n == 0 ? 0 : min(max(0, sel), n - 1)
    }

    private var listPanel: some View {
        let all = list
        let total = all.count
        let visibleCount = 7
        let start = total <= visibleCount ? 0 : min(max(0, sel - 3), total - visibleCount)
        let end = min(total, start + visibleCount)
        let slice: [Source] = start < end ? Array(all[start..<end]) : []
        return ZStack(alignment: .top) {
            RoundedRectangle(cornerRadius: 15).fill(Color(hex: 0x08206E, alpha: 0.40))
            VStack(spacing: 15) {
                ForEach(Array(slice.enumerated()), id: \.element.id) { off, s in
                    let idx = start + off
                    RowView(title: s.name.isEmpty ? s.url : s.name,
                            showCat: false,
                            showStar: true,
                            isFav: s.id == app.activeSourceId,
                            selected: idx == sel,
                            value: s.kind.label)
                }
                if total == 0 {
                    Text("Aucune source")
                        .font(.system(size: 25.5, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(width: 660, height: 81)
                }
                Spacer(minLength: 0)
            }
            .padding(15)
        }
        .frame(width: 690, height: 696, alignment: .top)
        .overlay(RoundedRectangle(cornerRadius: 15).stroke(Color(hex: 0x5A96FF, alpha: 0.20), lineWidth: 1.5))
        .offset(x: 615, y: 66)
    }

    private var footer: some View {
        Text("\(list.count) SOURCES · OK : ouvrir le menu de la source")
            .font(.system(size: 22.5, weight: .semibold))
            .foregroundColor(Color(hex: 0xE2ECFF))
            .offset(x: 615, y: 1080 - 110)
    }

    private func move(_ dir: MoveCommandDirection) {
        let n = list.count
        switch dir {
        case .up: sel = max(0, sel - 1)
        case .down: sel = min(max(0, n - 1), sel + 1)
        default: break
        }
    }

    private func activate() {
        let all = list
        guard sel >= 0, sel < all.count else { return }
        app.go(.sourceMenu(id: all[sel].id))
    }
}

/// Menu d'une source : activer, modifier, resynchroniser, déplacer, supprimer.
struct SourceMenuView: View {
    @EnvironmentObject var app: AppModel
    let sourceId: String
    @FocusState private var focused: Bool
    @State private var sel: Int = 0

    private var source: Source? { app.sources.first(where: { $0.id == sourceId }) }

    private var actions: [(id: String, title: String)] {
        var out: [(String, String)] = []
        guard let s = source else { return out }
        if s.id != app.activeSourceId {
            out.append(("activate", "ACTIVER CETTE SOURCE"))
        }
        out.append(("edit", "MODIFIER"))
        out.append(("resync", "RESYNCHRONISER LA PLAYLISTE"))
        out.append(("up", "DÉPLACER VERS LE HAUT"))
        out.append(("down", "DÉPLACER VERS LE BAS"))
        if app.sources.count > 1 {
            out.append(("delete", "SUPPRIMER"))
        }
        out.append(("back", "RETOUR"))
        return out
    }

    var body: some View {
        let acts = actions
        ZStack(alignment: .topLeading) {
            Button {
                activate()
            } label: {
                ZStack(alignment: .topLeading) {
                    Color.clear
                        .frame(width: 1920, height: 1080)
                        .contentShape(Rectangle())
                    HeaderView(section: "SOURCES", title: source.map { $0.name.isEmpty ? $0.url : $0.name } ?? "")
                    details
                    listPanel(acts)
                    hint
                }
                .frame(width: 1920, height: 1080, alignment: .topLeading)
                .contentShape(Rectangle())
            }
            .buttonStyle(BoutonSansEffet())
            .focused($focused)
            .focusEffectDisabled()
            .onMoveCommand { dir in move(dir, acts.count) }
        }
        .frame(width: 1920, height: 1080, alignment: .topLeading)
        .onExitCommand { app.back() }
        .onAppear {
            clampSel(acts.count)
            DispatchQueue.main.async { focused = true }
        }
        .onChange(of: actions.count) { n in clampSel(n) }
    }

    private func clampSel(_ count: Int) {
        sel = count == 0 ? 0 : min(max(0, sel), count - 1)
    }

    private var details: some View {
        let s = source
        return VStack(alignment: .leading, spacing: 9) {
            Text("TYPE : \(s?.kind.label ?? "—")")
                .font(.system(size: 24, weight: .semibold))
                .foregroundColor(.white)
            Text("ADRESSE : \(s?.url ?? "—")")
                .font(.system(size: 24, weight: .semibold))
                .foregroundColor(Color(hex: 0xD7E5FF))
                .lineLimit(1)
            if (s?.kind == .stalker), let m = s?.mac, !m.isEmpty {
                Text("MAC : \(m)")
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundColor(Color(hex: 0xD7E5FF))
            }
            if let s = s, s.id == app.activeSourceId {
                Text("SOURCE ACTIVE")
                    .font(.system(size: 21, weight: .bold))
                    .foregroundColor(Theme.gold)
            }
        }
        .frame(width: 1100, alignment: .leading)
        .offset(x: 225, y: 150)
    }

    private func listPanel(_ acts: [(id: String, title: String)]) -> some View {
        let total = acts.count
        let visibleCount = 7
        let start = total <= visibleCount ? 0 : min(max(0, sel - 3), total - visibleCount)
        let end = min(total, start + visibleCount)
        let slice = start < end ? Array(acts[start..<end]) : []
        return ZStack(alignment: .top) {
            RoundedRectangle(cornerRadius: 15).fill(Color(hex: 0x08206E, alpha: 0.40))
            VStack(spacing: 15) {
                ForEach(Array(slice.enumerated()), id: \.offset) { off, a in
                    let idx = start + off
                    RowView(title: a.title,
                            showCat: false,
                            showStar: false,
                            selected: idx == sel,
                            width: 660,
                            height: 81,
                            fontSize: 24)
                }
                Spacer(minLength: 0)
            }
            .padding(15)
        }
        .frame(width: 690, height: 560, alignment: .top)
        .overlay(RoundedRectangle(cornerRadius: 15).stroke(Color(hex: 0x5A96FF, alpha: 0.20), lineWidth: 1.5))
        .offset(x: 225, y: 330)
    }

    private var hint: some View {
        Text("OK : valider")
            .font(.system(size: 21, weight: .semibold))
            .foregroundColor(Color(hex: 0xCFE2FF))
            .offset(x: 225, y: 1080 - 110)
    }

    private func move(_ dir: MoveCommandDirection, _ count: Int) {
        guard count > 0 else { return }
        switch dir {
        case .up: sel = max(0, sel - 1)
        case .down: sel = min(count - 1, sel + 1)
        default: break
        }
    }

    private func activate() {
        let acts = actions
        guard sel >= 0, sel < acts.count, let s = source else { return }
        switch acts[sel].id {
        case "activate":
            app.activateSource(s)
            app.section = "sources"
            app.goHome()
        case "edit":
            app.go(.sourceForm(id: s.id))
        case "resync":
            app.section = "sources"
            app.resyncSource(s.id)
            app.goHome()
        case "up":
            app.moveSource(s.id, by: -1)
            sel = max(0, sel - 1)
        case "down":
            app.moveSource(s.id, by: 1)
            sel = min(max(0, actions.count - 1), sel + 1)
        case "delete":
            app.deleteSource(s.id)
            app.go(.sourcesOptions)
        default:
            app.back()
        }
    }
}
