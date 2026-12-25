import SwiftUI

struct AddSourceView: View {
    @EnvironmentObject var app: AppModel

    @State private var kind: SourceKind = .stalker
    @State private var name: String = ""
    @State private var url: String = ""
    @State private var mac: String = "00:1A:79:00:00:00"
    @State private var user: String = ""
    @State private var pass: String = ""

    var body: some View {
        ZStack(alignment: .topLeading) {
            HeaderView(section: "SOURCES", title: "NOUVELLE SOURCE")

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

                Button {
                    save()
                } label: {
                    Text("ENREGISTRER LA SOURCE")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(Color(hex: 0x0A2A6B))
                        .padding(.horizontal, 22)
                        .frame(height: 54)
                        .background(RoundedRectangle(cornerRadius: 6).fill(Color.white))
                }
                .buttonStyle(PlainButtonStyle())
                .padding(.top, 8)

                Spacer(minLength: 0)
            }
            .padding(.leading, 150)
            .padding(.top, 104)
        }
        .onExitCommand { app.back() }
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

    private func save() {
        let trimmed = url.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return }
        let s = Source(id: UUID().uuidString, kind: kind,
                       name: name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? trimmed : name,
                       url: trimmed,
                       mac: mac.trimmingCharacters(in: .whitespacesAndNewlines).uppercased(),
                       user: user.trimmingCharacters(in: .whitespacesAndNewlines),
                       pass: pass)
        app.addSource(s)
        app.section = "sources"
        app.goHome()
    }
}
