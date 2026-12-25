import SwiftUI

struct InfoView: View {
    @EnvironmentObject var app: AppModel
    let view: String

    var body: some View {
        ZStack(alignment: .topLeading) {
            HeaderView(section: "INFO", title: "")
            VStack(alignment: .leading, spacing: 10) {
                Text(heading)
                    .font(.system(size: 34, weight: .semibold))
                    .foregroundColor(.white)
                    .padding(.bottom, 6)
                ForEach(Array(lines.enumerated()), id: \.offset) { _, l in
                    Text(l)
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(Color(hex: 0xE6EEFF))
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .frame(width: 760, alignment: .leading)
            .offset(x: 150, y: 110)
        }
        .onExitCommand { app.back() }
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
                "StbEmuTV — version 1.2",
                "Réédition tvOS de l'interface StbEmuTV Pro 4.4.2.",
                "LIVE avec EPG, VOD, séries, favoris, sources Stalker / Xtream / M3U.",
                "L'application ne fournit aucun service IPTV : saisissez les identifiants de votre propre source.",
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
