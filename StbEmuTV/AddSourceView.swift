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

            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 12) {
                    typeButton(.stalker, "STALKER")
                    typeButton(.xtream, "XTREAM")
                    typeButton(.m3u, "LIEN M3U")
                }
                .padding(.bottom, 4)

                field("Nom", text: $name)

                field(urlLabel, text: $url)

                if kind == .stalker {
                    field("Adresse MAC", text: $mac)
                }
                if kind == .xtream {
                    field("Utilisateur", text: $user)
                    field("Mot de passe", text: $pass)
                }

                HStack(spacing: 14) {
                    Button {
                        save()
                    } label: {
                        actionLabel("ENREGISTRER", bg: .white, fg: Color(hex: 0x0A2A6B))
                    }
                    .buttonStyle(PlainButtonStyle())

                    if !isNew {
                        Button {
                            deleteCurrent()
                        } label: {
                            actionLabel("SUPPRIMER", bg: Color(hex: 0xB81F1F), fg: .white)
                        }
                        .buttonStyle(PlainButtonStyle())
                    }

                    Button {
                        app.back()
                    } label: {
                        actionLabel("ANNULER", bg: Color(hex: 0x1A54D6, alpha: 0.7), fg: .white)
                    }
                    .buttonStyle(PlainButtonStyle())
                }
                .padding(.top, 8)

                if app.loading {
                    ProgressBarView(progress: app.loadProgress, status: app.loadStatus, width: 700)
                        .padding(.top, 14)
                } else if saved {
                    if app.connected {
                        Text("Source enregistrée.")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundColor(Color(hex: 0x9CF0B0))
                    } else {
                        Text("Échec : " + app.connectMessage)
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundColor(Color(hex: 0xFF8A7A))
                    }
                }
                if !errorMsg.isEmpty {
                    Text(errorMsg)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(Color(hex: 0xFF8A7A))
                }

                Spacer(minLength: 0)
            }
            .padding(.leading, 150)
            .padding(.top, 104)
        }
        .onAppear { prefill() }
        .onChange(of: app.loading) { l in
            if saved && !l && app.connected {
                app.goHome()
            }
        }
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
        HStack(spacing: 14) {
            Text(label.uppercased())
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(Color(hex: 0xCFE0FF))
                .frame(width: 230, alignment: .leading)
            TextField("", text: text)
                .textFieldStyle(PlainTextFieldStyle())
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(.white)
                .padding(.horizontal, 12)
                .frame(width: 620, height: 46)
                .background(RoundedRectangle(cornerRadius: 5).fill(Color(hex: 0x051650, alpha: 0.8)))
                .overlay(RoundedRectangle(cornerRadius: 5).stroke(Color(hex: 0x78AAFF, alpha: 0.45), lineWidth: 1))
        }
    }

    private func typeButton(_ k: SourceKind, _ label: String) -> some View {
        Button {
            kind = k
        } label: {
            Text(label)
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(kind == k ? Theme.selText : .white)
                .frame(width: 180, height: 46)
                .background(RoundedRectangle(cornerRadius: 6).fill(kind == k ? Color.white : Color(hex: 0x1A54D6, alpha: 0.7)))
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color(hex: 0x78AAFF, alpha: 0.35), lineWidth: 1))
        }
        .buttonStyle(PlainButtonStyle())
    }

    private func actionLabel(_ text: String, bg: Color, fg: Color) -> some View {
        Text(text)
            .font(.system(size: 17, weight: .semibold))
            .foregroundColor(fg)
            .padding(.horizontal, 20)
            .frame(height: 50)
            .background(RoundedRectangle(cornerRadius: 6).fill(bg))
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
            let s = Source(id: UUID().uuidString, kind: kind,
                           name: cleanName.isEmpty ? trimmed : cleanName,
                           url: trimmed, mac: cleanMac, user: cleanUser, pass: pass)
            saved = true
            app.addSource(s)
            if !app.loading { app.goHome() }
        } else {
            let s = Source(id: sourceId, kind: kind,
                           name: cleanName.isEmpty ? trimmed : cleanName,
                           url: trimmed, mac: cleanMac, user: cleanUser, pass: pass)
            saved = true
            app.updateSource(s)
            if !app.loading { app.goHome() }
        }
    }

    private func deleteCurrent() {
        if isNew { return }
        app.deleteSource(sourceId)
        app.goHome()
    }
}
