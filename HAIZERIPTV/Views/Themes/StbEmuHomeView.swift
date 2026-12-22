import SwiftUI

/// Accueil du thème STBEmu (style MAG / STBEmu TV) :
/// panneau de verre bleu centré avec la liste verticale des catégories
/// (FAVORITE, ALL, puis les catégories TV), 3 tuiles TV / VOD / SERIES en bas,
/// horloge en haut à droite et version en bas à droite.
/// Mêmes fonctions et mêmes données que l'accueil Classique.
struct StbEmuHomeView: View {

    @ObservedObject var model: AppModel
    @ObservedObject var settings: SettingsStore
    @ObservedObject var library: LibraryStore

    var onNavigate: (Route) -> Void
    var onPlay: (MediaItem) -> Void

    @State private var now = Date()
    @FocusState private var focused: Int?

    private let clock = Timer.publish(every: 20, on: .main, in: .common).autoconnect()

    // MARK: - Données

    private var categories: [String] {
        let cats = library.ordered(model.categories(
            kind: .live,
            hidden: library.data.hiddenCategories,
            sort: settings.settings.sortMode,
            radio: .all
        ))
        return ["FAVORITE", "ALL"] + cats.map { $0.name }
    }

    private var lignes: [String] {
        Array(categories.prefix(7))
    }

    private var heure: String {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f.string(from: now)
    }

    @MainActor private var versionTexte: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?"
        let themeName = ThemeManager.shared.currentTheme.name
        let switches = UserDefaults.standard.integer(forKey: "haizer_theme_switch_count")
        return "v\(version) · build \(build) — Thème: \(themeName) · T\(switches)"
    }

    // MARK: - Corps

    var body: some View {
        ZStack {
            fond

            VStack(spacing: 0) {
                // Horloge en haut à droite
                HStack {
                    Spacer()
                    Text(heure)
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundColor(.white.opacity(0.92))
                }
                .padding(.horizontal, 46)
                .padding(.top, 26)

                Spacer(minLength: 0)

                // Panneau central des catégories
                panneau
                    .frame(width: 680)

                Spacer(minLength: 0)

                // Tuiles TV / VOD / SERIES
                tuiles
                    .padding(.bottom, 30)
            }

            // Version en bas à droite
            VStack {
                Spacer()
                HStack {
                    Spacer()
                    Text(versionTexte)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(.white.opacity(0.62))
                }
                .padding(.horizontal, 32)
                .padding(.bottom, 14)
            }
        }
        .onReceive(clock) { now = $0 }
    }

    // MARK: - Fond

    private var fond: some View {
        ZStack {
            LinearGradient(colors: [Color(hex: 0x12306E), Color(hex: 0x0B1C46)],
                           startPoint: .top, endPoint: .bottom)
            RadialGradient(colors: [Color(hex: 0x1E6BF1).opacity(0.45), Color.clear],
                           center: .init(x: 0.5, y: 0.05), startRadius: 30, endRadius: 1100)
            RadialGradient(colors: [Color(hex: 0x041744).opacity(0.55), Color.clear],
                           center: .init(x: 0.5, y: 1.0), startRadius: 30, endRadius: 900)
        }
        .ignoresSafeArea()
    }

    // MARK: - Panneau des catégories

    private var panneau: some View {
        VStack(spacing: 8) {
            ForEach(Array(lignes.enumerated()), id: \.offset) { index, nom in
                Button(action: { ouvrir(index, nom) }) {
                    HStack(spacing: 10) {
                        if nom != "FAVORITE" && nom != "ALL" {
                            Image(systemName: "circle.grid.2x2.fill")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(focused == index ? Color(hex: 0x061E54) : Color(hex: 0x67E8F9))
                            Text("|")
                                .font(.system(size: 17, weight: .bold))
                                .foregroundColor(focused == index ? Color(hex: 0x061E54).opacity(0.6) : Color.white.opacity(0.45))
                        }
                        Text(nom)
                            .font(.system(size: 19, weight: .semibold))
                            .lineLimit(1)
                        Spacer()
                        Image(systemName: "star")
                            .font(.system(size: 15, weight: .semibold))
                    }
                    .padding(.horizontal, 18)
                    .frame(height: 50)
                    .foregroundColor(focused == index ? Color(hex: 0x061E54) : .white)
                    .background(
                        RoundedRectangle(cornerRadius: 10)
                            .fill(focused == index ? Color(hex: 0xF1F6FF) : Color.white.opacity(0.10))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 10)
                            .stroke(focused == index ? Color(hex: 0x67E8F9) : Color(hex: 0x96BEF5).opacity(0.22),
                                    lineWidth: focused == index ? 2 : 1)
                    )
                }
                .buttonStyle(.plain)
                .focused($focused, equals: index)
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(LinearGradient(colors: [Color(hex: 0x12306E).opacity(0.92), Color(hex: 0x0B1C46).opacity(0.92)],
                                     startPoint: .top, endPoint: .bottom))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16).stroke(Color(hex: 0x82B9FF).opacity(0.45), lineWidth: 1)
        )
    }

    private func ouvrir(_ index: Int, _ nom: String) {
        if nom == "FAVORITE" { onNavigate(.favorites); return }
        if nom == "ALL" { onNavigate(.liveAt("")); return }
        onNavigate(.liveAt(nom))
    }

    // MARK: - Tuiles du bas

    private struct Tuile: Identifiable {
        let id: String
        let titre: String
        let art: String
        let route: Route
    }

    private let tuilesData: [Tuile] = [
        Tuile(id: "tv", titre: "TV",
              art: "https://sc02.alicdn.com/kf/Aa9e92f87af5446b8bb7e36545d23d057o.png",
              route: .liveAt("")),
        Tuile(id: "vod", titre: "VOD",
              art: "https://sc02.alicdn.com/kf/A352cb8a0f9bd4b89a1ae212d9552bcf5z.png",
              route: .vod),
        Tuile(id: "series", titre: "SERIES",
              art: "https://sc02.alicdn.com/kf/A49d27b7743a54fa791e7c910f5d990ees.png",
              route: .series)
    ]

    private var tuiles: some View {
        HStack(spacing: 26) {
            ForEach(tuilesData) { t in
                Button(action: { onNavigate(t.route) }) {
                    ZStack {
                        RemoteImage(url: t.art, contentMode: .fill)
                            .frame(width: 500, height: 190)
                            .clipped()
                        Text(t.titre)
                            .font(.system(size: 34, weight: .heavy, design: .rounded))
                            .foregroundColor(.white)
                            .shadow(color: .black.opacity(0.65), radius: 6, x: 0, y: 2)
                    }
                    .frame(width: 500, height: 190)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.white.opacity(0.22), lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
        }
    }
}
