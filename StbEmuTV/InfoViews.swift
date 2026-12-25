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
                "StbEmuTV — version 1.0",
                "Réédition tvOS de l'interface StbEmuTV Pro 4.4.2.",
                "TV en direct avec EPG, VOD, séries, favoris, multi-profils Stalker.",
                "L'application ne fournit aucun service IPTV : saisissez les identifiants de votre propre portail.",
            ]
        case "support":
            return [
                "Cette copie est un projet de reproduction d'interface.",
                "Pour toute question sur un abonnement, contactez votre fournisseur.",
                "Touche Échap pour revenir.",
            ]
        default:
            let p = app.currentProfile
            return [
                "Nom : " + (p?.name ?? "—"),
                "Portail : " + ((p?.portalUrl ?? "") == "demo" ? "Démonstration (catalogue intégré)" : (p?.portalUrl ?? "—")),
                "Adresse MAC : " + (p?.mac ?? "—"),
                "État : " + (app.connected ? "connecté (" + app.connectMessage + ")" : "échec — " + app.connectMessage),
            ]
        }
    }
}

struct ProfilesView: View {
    @EnvironmentObject var app: AppModel
    @FocusState private var focusedIndex: Int?

    var body: some View {
        ZStack(alignment: .topLeading) {
            HeaderView(section: "INFO", title: "PROFILS")
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 10) {
                    ForEach(Array(app.profiles.enumerated()), id: \.element.id) { i, p in
                        Button {
                            app.activateProfile(p)
                        } label: {
                            RowView(title: p.name.isEmpty ? p.portalUrl : p.name,
                                    showCat: false,
                                    showStar: false,
                                    selected: focusedIndex == i,
                                    width: 440, height: 54, fontSize: 17)
                        }
                        .buttonStyle(PlainButtonStyle())
                        .focused($focusedIndex, equals: i)
                    }
                }
                .padding(10)
            }
            .frame(width: 460, height: 464, alignment: .top)
            .background(RoundedRectangle(cornerRadius: 10).fill(Color(hex: 0x08206E, alpha: 0.40)))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color(hex: 0x5A96FF, alpha: 0.20), lineWidth: 1))
            .offset(x: 150, y: 94)

            VStack(alignment: .leading, spacing: 10) {
                Text("Portails / profils")
                    .font(.system(size: 34, weight: .semibold))
                    .foregroundColor(.white)
                Text("Actif : " + (app.currentProfile?.name ?? "—"))
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(Color(hex: 0xE6EEFF))
                Text("Portail : " + ((app.currentProfile?.portalUrl ?? "") == "demo" ? "Démonstration" : (app.currentProfile?.portalUrl ?? "—")))
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(Color(hex: 0xE6EEFF))
                Text("MAC : " + (app.currentProfile?.mac ?? "—"))
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(Color(hex: 0xE6EEFF))
                Text(app.connected ? "Connexion : OK" : "Connexion : " + app.connectMessage)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(Color(hex: 0xE6EEFF))
                Text("Entrée : activer ce profil.")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(Color(hex: 0xB9CDF5))
                Spacer(minLength: 0)
            }
            .frame(width: 600, alignment: .leading)
            .offset(x: 660, y: 100)
        }
        .onExitCommand { app.back() }
    }
}

struct SettingsView: View {
    @EnvironmentObject var app: AppModel
    @FocusState private var focusedIndex: Int?

    private var rows: [(String, String)] {
        [
            ("Favoris chaînes : \(app.favTV.count)", "none"),
            ("Favoris films : \(app.favVOD.count)", "none"),
            ("Favoris séries : \(app.favSeries.count)", "none"),
            ("Vider les favoris", "clear"),
        ]
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            HeaderView(section: "INFO", title: "PARAMÈTRES")
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 10) {
                    ForEach(Array(rows.enumerated()), id: \.offset) { i, r in
                        Button {
                            if r.1 == "clear" {
                                app.favTV = []
                                app.favVOD = []
                                app.favSeries = []
                                app.saveFavorites()
                            }
                        } label: {
                            RowView(title: r.0, showCat: false, showStar: false,
                                    selected: focusedIndex == i,
                                    width: 440, height: 54, fontSize: 17)
                        }
                        .buttonStyle(PlainButtonStyle())
                        .focused($focusedIndex, equals: i)
                    }
                }
                .padding(10)
            }
            .frame(width: 460, height: 464, alignment: .top)
            .background(RoundedRectangle(cornerRadius: 10).fill(Color(hex: 0x08206E, alpha: 0.40)))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color(hex: 0x5A96FF, alpha: 0.20), lineWidth: 1))
            .offset(x: 150, y: 94)

            Text("Entrée : appliquer.")
                .font(.system(size: 17, weight: .semibold))
                .foregroundColor(Color(hex: 0xB9CDF5))
                .offset(x: 660, y: 120)
        }
        .onExitCommand { app.back() }
    }
}
