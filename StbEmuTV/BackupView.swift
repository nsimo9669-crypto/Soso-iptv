import SwiftUI

/// BACKUP — sauvegarde / restauration des portails (profils) sur l'Apple TV.
struct BackupView: View {
    @EnvironmentObject var app: AppModel
    @State private var son: Bool = false
    @State private var sel: Int = 0

    private let lignes: [(id: String, title: String, sub: String)] = [
        ("save", "SAUVEGARDER LES PORTAILS", "Écrire tous les profils sur l'Apple TV"),
        ("restore", "RESTAURER LES PORTAILS", "Relire la dernière sauvegarde")
    ]

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear
                .frame(width: 1920, height: 1080)
                .contentShape(Rectangle())
            HeaderView(section: "BACKUP", title: "PROFILS")
            VStack(alignment: .leading, spacing: 15) {
                ForEach(Array(lignes.enumerated()), id: \.offset) { idx, l in
                    HStack(spacing: 15) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(l.title)
                                .font(.system(size: 26, weight: .bold))
                                .foregroundColor(idx == sel ? Color(hex: 0x0A2A6B) : .white)
                            Text(l.sub)
                                .font(.system(size: 16.5, weight: .semibold))
                                .foregroundColor(idx == sel ? Color(hex: 0x0A2A6B).opacity(0.8) : Color(hex: 0xCFE2FF))
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 21)
                    .frame(width: 900, height: 91)
                    .background(RoundedRectangle(cornerRadius: 10).fill(idx == sel ? Color.white : Color(hex: 0x1A54D6, alpha: 0.45)))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color(hex: 0x78AAFF, alpha: idx == sel ? 0 : 0.25), lineWidth: 1))
                }
                if !app.backupMessage.isEmpty {
                    Text(app.backupMessage)
                        .font(.system(size: 24, weight: .semibold))
                        .foregroundColor(Color(hex: 0x9CF0B0))
                        .padding(.top, 12)
                } else {
                    Text("\(app.sources.count) portail(s) enregistré(s) sur cet Apple TV.")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundColor(Color(hex: 0xCFE2FF))
                        .padding(.top, 12)
                }
                Spacer(minLength: 0)
            }
            .frame(width: 900, alignment: .leading)
            .offset(x: 225, y: 160)
        }
        .frame(width: 1920, height: 1080, alignment: .topLeading)
        .navigationSonore(alternance: son, onSelect: activate,
                          onMove: { dir in move(dir) })
        .onExitCommand { app.back() }
    }

    private func move(_ dir: MoveCommandDirection) {
        switch dir {
        case .up: sel = max(0, sel - 1)
        case .down: sel = min(lignes.count - 1, sel + 1)
        default: break
        }
    }

    private func activate() {
        if sel == 0 { app.backupPortals() } else { app.restorePortals() }
    }
}
