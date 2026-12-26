import SwiftUI

struct InfoView: View {
    @EnvironmentObject var app: AppModel
    let view: String

    var body: some View {
        ZStack(alignment: .topLeading) {
            HeaderView(section: "INFO", title: "")
            VStack(alignment: .leading, spacing: 15) {
                Text(heading)
                    .font(.system(size: 51, weight: .semibold))
                    .foregroundColor(.white)
                    .padding(.bottom, 9)
                ForEach(Array(lines.enumerated()), id: \.offset) { _, l in
                    Text(l)
                        .font(.system(size: 25.5, weight: .semibold))
                        .foregroundColor(Color(hex: 0xE0E5EC))
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .frame(width: 1140, alignment: .leading)
            .offset(x: 225, y: 165)
        }
        .onExitCommand { app.back() }
    }

    /// Ce que l'appareil sait décoder (affiché dans À propos).
    private func capacites() -> String {
        let c = CapacitesLecture.detecter()
        return "Lecteur : AVFoundation (AVPlayer) + repli libVLC — " + c.resolution
            + " · HEVC Main10 : OUI · AV1 matériel : " + (c.av1 ? "OUI" : "NON")
            + " · HDR : " + (c.hdr ? "DISPONIBLE" : "NON")
            + " · Dolby Atmos : si le flux le porte (E-AC-3)"
    }

    private var heading: String {
        switch view {
        case "apropos": return "À propos"
        case "support": return "Support"
        default: return "Mon profil"
        }
    }

    private var lines: [String] {
        switch view {
        case "apropos":
            return [
                "StbEmuTV — version 1.4",
                "Réédition tvOS de l'interface StbEmuTV Pro 4.4.2.",
                "LIVE avec EPG, VOD, séries, favoris, sources Stalker / Xtream / M3U, réglages audio / image / anti-freeze / anti-adult.",
                "L'application ne fournit aucun service IPTV : saisissez les identifiants de votre propre source.",
                capacites(),
            ]
        case "support":
            return [
                "Cette copie est un projet de reproduction d'interface.",
                "Pour toute question sur un abonnement, contactez votre fournisseur.",
                "Touche Échap pour revenir.",
            ]
        default:
            let s = app.currentSource
            return [
                "Source active : " + (s?.name ?? "—"),
                "Type : " + (s?.kind.label ?? "—"),
                "Adresse : " + (s?.url ?? "—"),
                "État : " + (app.connected ? "connecté (" + app.connectMessage + ")" : "échec — " + app.connectMessage),
            ]
        }
    }
}
