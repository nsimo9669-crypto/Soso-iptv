import SwiftUI

/// PORTALS — liste des portails (profils) : un appui simple active le
/// portail, un appui long ouvre toutes les options (modifier, resynchroniser,
/// déplacer, sauvegarder, supprimer).
struct PortalsView: View {
    @EnvironmentObject var app: AppModel
    @State private var son: Bool = false
    @State private var sel: Int = 0
    @State private var accelerateur = Accelerateur()

    private struct PRow {
        let id: String
        let title: String
        let value: String
        let isAdd: Bool
        let active: Bool
    }

    private var rows: [PRow] {
        var out: [PRow] = []
        out.append(PRow(id: "add", title: "+ AJOUTER UN PORTAIL", value: "", isAdd: true, active: false))
        for (i, s) in app.sources.enumerated() {
            out.append(PRow(id: s.id,
                            title: "\(i + 1) | \(s.name.isEmpty ? s.url : s.name)",
                            value: s.url,
                            isAdd: false,
                            active: s.id == app.activeSourceId))
        }
        return out
    }

    private var menuActions: [TVMenuAction] {
        let all = rows
        guard sel >= 0, sel < all.count else { return [] }
        let r = all[sel]
        guard !r.isAdd, let s = app.sources.first(where: { $0.id == r.id }) else { return [] }
        var acts: [TVMenuAction] = []
        if s.id != app.activeSourceId {
            acts.append(TVMenuAction(title: "Activer ce portail", symbol: "checkmark.circle") { activer(s) })
        }
        acts.append(TVMenuAction(title: "Modifier ce portail", symbol: "pencil") { app.go(.sourceForm(id: s.id)) })
        acts.append(TVMenuAction(title: "Resynchroniser la playliste", symbol: "arrow.clockwise") {
            app.resyncSource(s.id)
            app.goHome()
        })
        acts.append(TVMenuAction(title: "Sauvegarder tous les portails", symbol: "icloud.and.arrow.up") {
            app.backupPortals()
        })
        acts.append(TVMenuAction(title: "Déplacer en haut", symbol: "arrow.up.to.line") {
            app.moveSource(s.id, by: -1)
        })
        acts.append(TVMenuAction(title: "Déplacer en bas", symbol: "arrow.down.to.line") {
            app.moveSource(s.id, by: 1)
        })
        if app.sources.count > 1 {
            acts.append(TVMenuAction(title: "Supprimer ce portail", symbol: "trash", destructive: true) {
                app.deleteSource(s.id)
            })
        }
        return acts
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear
                .frame(width: 1920, height: 1080)
                .contentShape(Rectangle())
            HeaderView(section: "PORTALS", title: "")
            listPanel
            footer
        }
        .frame(width: 1920, height: 1080, alignment: .topLeading)
        .navigationSonore(alternance: son, menu: menuActions, onSelect: activerSelection,
                          onMove: { dir in move(dir) })
        .onExitCommand { app.back() }
        .onAppear { clampSel() }
        .onChange(of: rows.count) { _ in clampSel() }
    }

    private func clampSel() {
        let n = rows.count
        sel = n == 0 ? 0 : min(max(0, sel), n - 1)
    }

    private var listPanel: some View {
        let all = rows
        let total = all.count
        let visibleCount = 7
        let start = total <= visibleCount ? 0 : min(max(0, sel - 3), total - visibleCount)
        let end = min(total, start + visibleCount)
        let slice: [PRow] = start < end ? Array(all[start..<end]) : []
        return ZStack(alignment: .top) {
            RoundedRectangle(cornerRadius: 15).fill(Color(hex: 0x1A1E26, alpha: 0.40))
            VStack(spacing: 15) {
                ForEach(Array(slice.enumerated()), id: \.element.id) { off, r in
                    let idx = start + off
                    RowView(title: r.title,
                            showCat: false,
                            showStar: !r.isAdd,
                            isFav: r.active,
                            selected: idx == sel,
                            width: 1180,
                            height: 81,
                            fontSize: 22.5,
                            value: r.value)
                }
                Spacer(minLength: 0)
            }
            .padding(15)
        }
        .frame(width: 1210, height: 696, alignment: .top)
        .overlay(RoundedRectangle(cornerRadius: 15).stroke(Color(hex: 0x6F93BC, alpha: 0.20), lineWidth: 1.5))
        .offset(x: 225, y: 120)
    }

    private var footer: some View {
        Text("OK : activer le portail · maintenir OK : toutes les options · Échap : retour")
            .font(.system(size: 21, weight: .semibold))
            .foregroundColor(Color(hex: 0xC9D2DF))
            .offset(x: 225, y: 1080 - 90)
    }

    private func move(_ dir: MoveCommandDirection) {
        let all = rows
        let n = all.count
        switch dir {
        case .up:
            let pas = accelerateur.pas(dir)
            sel = max(0, sel - pas)
        case .down:
            let pas = accelerateur.pas(dir)
            sel = min(max(0, n - 1), sel + pas)
        default:
            break
        }
    }

    private func activerSelection() {
        accelerateur.reset()
        let all = rows
        guard sel >= 0, sel < all.count else { return }
        let r = all[sel]
        if r.isAdd {
            app.go(.sourceForm(id: ""))
            return
        }
        if let s = app.sources.first(where: { $0.id == r.id }) { activer(s) }
    }

    private func activer(_ s: Source) {
        app.activateSource(s)
        app.section = "live"
        app.goHome()
    }
}
