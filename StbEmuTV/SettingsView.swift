import SwiftUI

/// Préférences de l'application (menu de gauche : RÉGLAGES), présentées par
/// rubriques comme sur l'ancienne interface : LIVE TV, VOD / séries, lecteur
/// vidéo, général.
struct SettingsView: View {
    @EnvironmentObject var app: AppModel
    @State private var son: Bool = false
    @State private var sel: Int = 1
    @State private var accelerateur = Accelerateur()

    private struct Line: Identifiable {
        let id: String
        let header: Bool
        let title: String
        let value: String
    }

    private var lines: [Line] {
        [
            Line(id: "h1", header: true, title: "TÉLÉVISION EN DIRECT", value: ""),
            Line(id: "reg_audio", header: false, title: "Langue audio", value: app.settings.audioLabel),
            Line(id: "reg_sub", header: false, title: "Sous-titres", value: app.settings.subtitlesLabel),
            Line(id: "reg_osd", header: false, title: "Masquer le bandeau après (secondes)", value: app.settings.osdLabel),
            Line(id: "h2", header: true, title: "VIDÉOS À LA DEMANDE / SÉRIES", value: ""),
            Line(id: "reg_aspect", header: false, title: "Format d'image", value: app.settings.aspectLabel),
            Line(id: "h3", header: true, title: "LECTEUR VIDÉO", value: ""),
            Line(id: "reg_picture", header: false, title: "Mode image", value: app.settings.pictureLabel),
            Line(id: "reg_buffer", header: false, title: "Tampon anti-freeze", value: app.settings.bufferLabel),
            Line(id: "reg_hwdec", header: false, title: "Décodage matériel", value: app.settings.hardwareLabel),
            Line(id: "h4", header: true, title: "GÉNÉRAL", value: ""),
            Line(id: "reg_adult", header: false, title: "Filtre anti-adult", value: app.settings.adultLabel),
            Line(id: "reg_pays", header: false, title: "Filtre de bouquets (pays)", value: app.settings.countryLabel),
            Line(id: "reg_diag", header: false, title: "Bouquets affichés / chargés", value: app.diagnosticBouquets),
            Line(id: "reafficher", header: false, title: "Réafficher toutes les catégories", value: ""),
            Line(id: "reg_clock", header: false, title: "Horloge à l'écran", value: app.settings.clockLabel),
            Line(id: "apropos", header: false, title: "À propos", value: ""),
            Line(id: "reset", header: false, title: "Réinitialiser les réglages", value: "")
        ]
    }

    private var selectables: [Int] {
        let l = lines
        return l.indices.filter { !l[$0].header }
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear
                .frame(width: 1920, height: 1080)
                .contentShape(Rectangle())
            HeaderView(section: "RÉGLAGES", title: "PRÉFÉRENCES")
            panel
            footer
        }
        .frame(width: 1920, height: 1080, alignment: .topLeading)
        .navigationSonore(alternance: son, onSelect: activate,
                          onMove: { dir in move(dir) })
        .onExitCommand { app.back() }
        .onAppear { sel = selectables.first ?? 0 }
    }

    private var panel: some View {
        let all = lines
        return VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(all.enumerated()), id: \.element.id) { idx, l in
                if l.header {
                    Text(l.title)
                        .font(.system(size: 18, weight: .bold))
                        .foregroundColor(Color(hex: 0xC9D2DF).opacity(0.9))
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .padding(.top, 10)
                } else {
                    rowLine(l, selected: idx == sel)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(18)
        .frame(width: 1220, alignment: .leading)
        .offset(x: 430, y: 130)
    }

    private func rowLine(_ l: Line, selected: Bool) -> some View {
        HStack(spacing: 12) {
            Text(l.title)
                .font(.system(size: 23, weight: .semibold))
                .foregroundColor(selected ? Color(hex: 0x14171C) : .white)
                .lineLimit(1)
            Spacer(minLength: 0)
            if !l.value.isEmpty {
                Text(l.value)
                    .font(.system(size: 23, weight: .bold))
                    .foregroundColor(selected ? Color(hex: 0x14171C) : Color(hex: 0x9CC0DA))
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, 18)
        .frame(width: 1184, height: 58)
        .background(RoundedRectangle(cornerRadius: 8).fill(selected ? Color.white : Color(hex: 0x3A6EA5, alpha: 0.30)))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color(hex: 0x86A2C6, alpha: selected ? 0 : 0.22), lineWidth: 1))
    }

    private var footer: some View {
        Text("OK : changer la valeur · maintenir OK : défiler vite · Échap : retour")
            .font(.system(size: 21, weight: .semibold))
            .foregroundColor(Color(hex: 0xC9D2DF))
            .offset(x: 225, y: 1080 - 70)
    }

    private func move(_ dir: MoveCommandDirection) {
        let dispo = selectables
        let all = lines
        guard !dispo.isEmpty else { return }
        let pos = dispo.firstIndex(where: { all[$0].id == (all.indices.contains(sel) ? all[sel].id : "") }) ?? 0
        switch dir {
        case .up:
            let pas = accelerateur.pas(dir)
            sel = dispo[max(0, pos - pas)]
        case .down:
            let pas = accelerateur.pas(dir)
            sel = dispo[min(dispo.count - 1, pos + pas)]
        default:
            break
        }
    }

    private func activate() {
        accelerateur.reset()
        let all = lines
        guard sel >= 0, sel < all.count else { return }
        let l = all[sel]
        switch l.id {
        case "apropos": app.go(.info(view: "apropos"))
        case "reafficher": app.toutReafficher()
        case "reset": app.resetSettings()
        default: app.cycleSetting(l.id)
        }
    }
}
