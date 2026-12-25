import SwiftUI

struct SourceFormView: View {
    @EnvironmentObject var app: AppModel
    let sourceId: String          // "" = nouvelle source

    @State private var loaded = false
    @State private var kind: SourceKind = .stalker
    @State private var name: String = ""
    @State private var url: String = ""
    @State private var mac: String = "00:1A:79:00:00:00"
    @State private var user: String = ""
    @State private var pass: String = ""
    @State private var errorMsg: String = ""
    @State private var saved = false

    private var isNew: Bool { sourceId.isEmpty }

    var body: some View {
        ZStack(alignment: .topLeading) {
            HeaderView(section: "SOURCES", title: isNew ? "NOUVELLE SOURCE" : "MODIFIER LA SOURCE")

            VStack(alignment: .leading, spacing: 24) {
                HStack(spacing: 18) {
                    typeButton(.stalker, "STALKER")
                    typeButton(.xtream, "XTREAM")
                    typeButton(.m3u, "LIEN M3U")
                }
                .padding(.bottom, 6)

                field("Nom", text: $name)

                field(urlLabel, text: $url)

                if kind == .stalker {
                    field("Adresse MAC", text: $mac)
                }
                if kind == .xtream {
                    field("Utilisateur", text: $user)
                    field("Mot de passe", text: $pass)
                }

                HStack(spacing: 21) {
                    Button {
                        save()
                    } label: {
                        actionLabel("ENREGISTRER", bg: .white, fg: Color(hex: 0x0A2A6B))
                    }
                    .buttonStyle(BoutonSansEffet())

                    if !isNew {
                        Button {
                            deleteCurrent()
                        } label: {
                            actionLabel("SUPPRIMER", bg: Color(hex: 0xB81F1F), fg: .white)
                        }
                        .buttonStyle(BoutonSansEffet())
                    }

                    Button {
                        app.back()
                    } label: {
                        actionLabel("ANNULER", bg: Color(hex: 0x1A54D6, alpha: 0.7), fg: .white)
                    }
                    .buttonStyle(BoutonSansEffet())
                }
                .padding(.top, 12)

                if app.loading {
                    ProgressBarView(progress: app.loadProgress, status: app.loadStatus, width: 1050)
                        .padding(.top, 21)
                } else if saved {
                    if app.connected {
                        Text("Source enregistrée.")
                            .font(.system(size: 25.5, weight: .semibold))
                            .foregroundColor(Color(hex: 0x9CF0B0))
                    } else {
                        Text("Échec : " + app.connectMessage)
                            .font(.system(size: 25.5, weight: .semibold))
                            .foregroundColor(Color(hex: 0xFF8A7A))
                    }
                }
                if !errorMsg.isEmpty {
                    Text(errorMsg)
                        .font(.system(size: 24, weight: .semibold))
                        .foregroundColor(Color(hex: 0xFF8A7A))
                }

                Spacer(minLength: 0)
            }
            .padding(.leading, 225)
            .padding(.top, 156)
        }
        .onAppear { prefill() }
        .onExitCommand { app.back() }
    }

    private func prefill() {
        guard !loaded else { return }
        loaded = true
        if let s = app.sources.first(where: { $0.id == sourceId }) {
            kind = s.kind
            name = s.name
            url = s.url
            mac = s.mac
            user = s.user
            pass = s.pass
        }
    }

    private var urlLabel: String {
        switch kind {
        case .m3u: return "Lien M3U"
        case .xtream: return "Adresse (http://host:port)"
        default: return "URL du portail"
        }
    }

    private func field(_ label: String, text: Binding<String>) -> some View {
        HStack(spacing: 21) {
            Text(label.uppercased())
                .font(.system(size: 22.5, weight: .semibold))
                .foregroundColor(Color(hex: 0xCFE0FF))
                .frame(width: 345, alignment: .leading)
            TextField("", text: text)
                .textFieldStyle(PlainTextFieldStyle())
                .font(.system(size: 27, weight: .semibold))
                .foregroundColor(.white)
                .padding(.horizontal, 18)
                .frame(width: 930, height: 69)
                .background(RoundedRectangle(cornerRadius: 7.5).fill(Color(hex: 0x051650, alpha: 0.8)))
                .overlay(RoundedRectangle(cornerRadius: 7.5).stroke(Color(hex: 0x78AAFF, alpha: 0.45), lineWidth: 1.5))
        }
    }

    private func typeButton(_ k: SourceKind, _ label: String) -> some View {
        Button {
            kind = k
        } label: {
            Text(label)
                .font(.system(size: 24, weight: .semibold))
                .foregroundColor(kind == k ? Theme.selText : .white)
                .frame(width: 270, height: 69)
                .background(RoundedRectangle(cornerRadius: 9).fill(kind == k ? Color.white : Color(hex: 0x1A54D6, alpha: 0.7)))
                .overlay(RoundedRectangle(cornerRadius: 9).stroke(Color(hex: 0x78AAFF, alpha: 0.35), lineWidth: 1.5))
        }
        .buttonStyle(BoutonSansEffet())
    }

    private func actionLabel(_ text: String, bg: Color, fg: Color) -> some View {
        Text(text)
            .font(.system(size: 25.5, weight: .semibold))
            .foregroundColor(fg)
            .padding(.horizontal, 30)
            .frame(height: 75)
            .background(RoundedRectangle(cornerRadius: 9).fill(bg))
    }

    private func save() {
        errorMsg = ""
        let trimmed = url.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            errorMsg = "Adresse requise"
            return
        }
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanMac = mac.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        let cleanUser = user.trimmingCharacters(in: .whitespacesAndNewlines)
        if isNew {
            var s = Source(id: UUID().uuidString, kind: kind,
                           name: cleanName.isEmpty ? trimmed : cleanName,
                           url: trimmed, mac: cleanMac, user: cleanUser, pass: pass)
            // Un lien get.php / player_api.php collé en « LIEN M3U » passe par
            // l'API Xtream, bien plus rapide qu'un téléchargement complet de
            // playlist (même détection que Haizer).
            if kind == .m3u, let xt = XtreamClient.fromPlaylistURL(trimmed) {
                s.kind = .xtream
                s.url = xt.base
                s.user = xt.user
                s.pass = xt.pass
            }
            saved = true
            app.addSource(s)
            // Retour immédiat à l'accueil : l'import tourne derrière, avec la
            // barre de progression en haut de l'écran.
            app.goHome()
        } else {
            var s = Source(id: sourceId, kind: kind,
                           name: cleanName.isEmpty ? trimmed : cleanName,
                           url: trimmed, mac: cleanMac, user: cleanUser, pass: pass)
            if kind == .m3u, let xt = XtreamClient.fromPlaylistURL(trimmed) {
                s.kind = .xtream
                s.url = xt.base
                s.user = xt.user
                s.pass = xt.pass
            }
            saved = true
            app.updateSource(s)
            app.goHome()
        }
    }

    private func deleteCurrent() {
        if isNew { return }
        app.deleteSource(sourceId)
        app.goHome()
    }
}
