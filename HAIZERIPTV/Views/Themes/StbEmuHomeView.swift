import SwiftUI

/// Accueil du thème STBEmu (design des photos) :
/// - grande colonne centrale en verre bleu avec les catégories de l'onglet actif
///   (FAVORITE / ALL / catégories…), collée à l'onglet du bas ;
/// - 4 tuiles-onglets en bas : TV, VOD, SERIES, INFO ;
/// - en passant la télécommande sur un onglet, la colonne change de contenu ;
/// - horloge en haut à droite, version en bas à droite.
struct StbEmuHomeView: View {

    @ObservedObject var model: AppModel
    @ObservedObject var settings: SettingsStore
    @ObservedObject var library: LibraryStore

    var onNavigate: (Route) -> Void
    var onPlay: (MediaItem) -> Void

    private struct Ligne: Identifiable {
        let id: String
        let titre: String
        let route: Route
    }

    private let onglets = ["TV", "VOD", "SERIES", "INFO"]
    private let arts = [
        "https://sc02.alicdn.com/kf/Aa9e92f87af5446b8bb7e36545d23d057o.png",
        "https://sc02.alicdn.com/kf/A352cb8a0f9bd4b89a1ae212d9552bcf5z.png",
        "https://sc02.alicdn.com/kf/A49d27b7743a54fa791e7c910f5d990ees.png",
        "https://sc02.alicdn.com/kf/Af3e2f3b4b1e14b9b8e2c3d4a5b6c7d8e.png"
    ]

    @State private var actif: Int = 0
    @State private var now = Date()
    @FocusState private var focusOnglet: Int?

    private let clock = Timer.publish(every: 20, on: .main, in: .common).autoconnect()

    // MARK: - Contenu de la colonne

    private func lignes(pour index: Int) -> [Ligne] {
        switch index {
        case 0: // TV
            let cats = library.ordered(model.categories(kind: .live, hidden: library.data.hiddenCategories,
                                                         sort: settings.settings.sortMode, radio: .all))
            var l: [Ligne] = [
                Ligne(id: "fav", titre: "FAVORITE", route: .favorites),
                Ligne(id: "all", titre: "ALL", route: .liveAt(""))
            ]
            for c in cats.prefix(7) { l.append(Ligne(id: "c-\(c.name)", titre: c.name, route: .liveAt(c.name))) }
            return l
        case 1: // VOD
            let cats = library.ordered(model.categories(kind: .vod, hidden: library.data.hiddenCategories,
                                                         sort: settings.settings.sortMode, radio: .all))
            var l: [Ligne] = [Ligne(id: "vod-all", titre: "TOUS LES FILMS", route: .vod)]
            for c in cats.prefix(7) { l.append(Ligne(id: "v-\(c.name)", titre: c.name, route: .vod)) }
            return l
        case 2: // SERIES
            let cats = library.ordered(model.categories(kind: .series, hidden: library.data.hiddenCategories,
                                                         sort: settings.settings.sortMode, radio: .all))
            var l: [Ligne] = [Ligne(id: "ser-all", titre: "TOUTES LES SÉRIES", route: .series)]
            for c in cats.prefix(7) { l.append(Ligne(id: "s-\(c.name)", titre: c.name, route: .series)) }
            return l
        default: // INFO
            return [
                Ligne(id: "i-fav", titre: "FAVORIS", route: .favorites),
                Ligne(id: "i-search", titre: "RECHERCHE", route: .search),
                Ligne(id: "i-sources", titre: "SOURCE", route: .sources),
                Ligne(id: "i-settings", titre: "RÉGLAGES", route: .settings),
                Ligne(id: "i-theme", titre: "THÈME", route: .theme),
                Ligne(id: "i-remote", titre: "TÉLÉCOMMANDE", route: .remote),
                Ligne(id: "i-logs", titre: "JOURNAL", route: .logs)
            ]
        }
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
                HStack {
                    Spacer()
                    Text(heure).font(.system(size: 20, weight: .semibold)).foregroundColor(.white.opacity(0.92))
                }
                .padding(.horizontal, 46).padding(.top, 22)

                Spacer(minLength: 0)

                colonne
                    .frame(width: 660, height: 540)

                Spacer(minLength: 0)

                ongletsBas
                    .padding(.bottom, 34)
            }

            VStack {
                Spacer()
                HStack {
                    Spacer()
                    Text(versionTexte).font(.system(size: 14, weight: .medium)).foregroundColor(.white.opacity(0.62))
                }
                .padding(.horizontal, 32).padding(.bottom, 14)
            }
        }
        .onReceive(clock) { now = $0 }
        .onChange(of: focusOnglet) { nouveau in
            if let n = nouveau { actif = n }
        }
    }

    // MARK: - Colonne centrale

    private var colonne: some View {
        let items = lignes(pour: actif)
        return ScrollView {
            VStack(spacing: 8) {
                ForEach(items) { ligne in
                    Button(action: { onNavigate(ligne.route) }) {
                        HStack(spacing: 10) {
                            if actif == 0 && ligne.id.hasPrefix("c-") {
                                Image(systemName: "circle.grid.2x2.fill")
                                    .font(.system(size: 12, weight: .semibold)).foregroundColor(Color(hex: 0x67E8F9))
                                Text("|").font(.system(size: 15, weight: .bold)).foregroundColor(.white.opacity(0.45))
                            }
                            Text(ligne.titre).font(.system(size: 18, weight: .semibold)).lineLimit(1)
                            Spacer()
                            Image(systemName: "star").font(.system(size: 14, weight: .semibold))
                        }
                        .padding(.horizontal, 16)
                        .frame(height: 50)
                        .foregroundColor(.white)
                        .background(RoundedRectangle(cornerRadius: 9).fill(Color.white.opacity(0.10)))
                        .overlay(RoundedRectangle(cornerRadius: 9).stroke(Color(hex: 0x96BEF5).opacity(0.22), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(12)
        }
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(LinearGradient(colors: [Color(hex: 0x12306E).opacity(0.94), Color(hex: 0x0B1C46).opacity(0.94)],
                                     startPoint: .top, endPoint: .bottom))
        )
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color(hex: 0x82B9FF).opacity(0.45), lineWidth: 1))
    }

    // MARK: - Onglets du bas (tuiles)

    private var ongletsBas: some View {
        HStack(spacing: 26) {
            ForEach(Array(onglets.enumerated()), id: \.offset) { index, titre in
                Button(action: { actif = index }) {
                    ZStack {
                        if index < 3 {
                            RemoteImage(url: arts[index], contentMode: .fill)
                                .frame(width: 470, height: 170).clipped()
                        } else {
                            LinearGradient(colors: [Color(hex: 0x1E6BF1), Color(hex: 0x0B1C46)],
                                           startPoint: .topLeading, endPoint: .bottomTrailing)
                                .frame(width: 470, height: 170)
                        }
                        Text(titre)
                            .font(.system(size: 34, weight: .heavy, design: .rounded))
                            .foregroundColor(.white)
                            .shadow(color: .black.opacity(0.65), radius: 6, x: 0, y: 2)
                    }
                    .frame(width: 470, height: 170)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                    .overlay(RoundedRectangle(cornerRadius: 14)
                        .stroke(actif == index ? Color(hex: 0x67E8F9) : Color.white.opacity(0.22),
                                lineWidth: actif == index ? 3 : 1))
                }
                .buttonStyle(.plain)
                .focused($focusOnglet, equals: index)
            }
        }
    }

    // MARK: - Fond

    private var fond: some View {
        ZStack {
            LinearGradient(colors: [Color(hex: 0x12306E), Color(hex: 0x0B1C46)], startPoint: .top, endPoint: .bottom)
            RadialGradient(colors: [Color(hex: 0x1E6BF1).opacity(0.45), Color.clear],
                           center: .init(x: 0.5, y: 0.05), startRadius: 30, endRadius: 1100)
            RadialGradient(colors: [Color(hex: 0x041744).opacity(0.55), Color.clear],
                           center: .init(x: 0.5, y: 1.0), startRadius: 30, endRadius: 900)
        }
        .ignoresSafeArea()
    }
}
