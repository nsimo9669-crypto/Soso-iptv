import SwiftUI

/// Accueil du thème STBEmu (style MAG / STBEmu TV) :
/// barre d'onglets horizontale en haut (LIVE TV, VOD, SÉRIES, FAVORIS, RECHERCHE,
/// SOURCE, RÉGLAGES) et, sous l'onglet sélectionné, une colonne verticale
/// (haute, collée à l'onglet) avec le contenu propre à cet onglet.
/// Les onglets ne naviguent pas : tout se choisit dans la colonne.
struct StbEmuHomeView: View {

    @ObservedObject var model: AppModel
    @ObservedObject var settings: SettingsStore
    @ObservedObject var library: LibraryStore

    var onNavigate: (Route) -> Void
    var onPlay: (MediaItem) -> Void

    // MARK: - Onglets

    private struct Onglet: Identifiable {
        let id: String
        let titre: String
    }

    private struct Ligne: Identifiable {
        let id: String
        let titre: String
        let route: Route
    }

    private let onglets: [Onglet] = [
        Onglet(id: "live", titre: "LIVE TV"),
        Onglet(id: "vod", titre: "VOD"),
        Onglet(id: "series", titre: "SÉRIES"),
        Onglet(id: "favorites", titre: "FAVORIS"),
        Onglet(id: "search", titre: "RECHERCHE"),
        Onglet(id: "sources", titre: "SOURCE"),
        Onglet(id: "settings", titre: "RÉGLAGES")
    ]

    @State private var actif: Int = 0
    @State private var now = Date()
    @FocusState private var focusTab: Int?

    private let clock = Timer.publish(every: 20, on: .main, in: .common).autoconnect()

    // MARK: - Données

    private func lignes(pour index: Int) -> [Ligne] {
        switch onglets[index].id {
        case "live":
            let cats = library.ordered(model.categories(
                kind: .live,
                hidden: library.data.hiddenCategories,
                sort: settings.settings.sortMode,
                radio: .all
            ))
            var l: [Ligne] = [
                Ligne(id: "fav", titre: "FAVORITE", route: .favorites),
                Ligne(id: "all", titre: "ALL", route: .liveAt(""))
            ]
            for c in cats.prefix(8) {
                l.append(Ligne(id: "cat-\(c.name)", titre: c.name, route: .liveAt(c.name)))
            }
            return l
        case "vod":
            return [
                Ligne(id: "vod-all", titre: "TOUS LES FILMS", route: .vod),
                Ligne(id: "vod-search", titre: "RECHERCHER UN FILM", route: .search)
            ]
        case "series":
            return [
                Ligne(id: "series-all", titre: "TOUTES LES SÉRIES", route: .series),
                Ligne(id: "series-search", titre: "RECHERCHER UNE SÉRIE", route: .search)
            ]
        case "favorites":
            return [
                Ligne(id: "fav-ch", titre: "CHAÎNES FAVORITES", route: .favorites),
                Ligne(id: "fav-search", titre: "RECHERCHE", route: .search)
            ]
        case "search":
            return [Ligne(id: "search-all", titre: "RECHERCHE GLOBALE", route: .search)]
        case "sources":
            return [Ligne(id: "sources-manage", titre: "GÉRER LES SOURCES", route: .sources)]
        case "settings":
            return [
                Ligne(id: "set-main", titre: "RÉGLAGES", route: .settings),
                Ligne(id: "set-theme", titre: "THÈME", route: .theme),
                Ligne(id: "set-remote", titre: "TÉLÉCOMMANDE", route: .remote),
                Ligne(id: "set-logs", titre: "JOURNAL", route: .logs)
            ]
        default:
            return []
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
                // Horloge en haut à droite
                HStack {
                    Spacer()
                    Text(heure)
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundColor(.white.opacity(0.92))
                }
                .padding(.horizontal, 46)
                .padding(.top, 22)

                // Barre d'onglets + colonne sous l'onglet actif
                HStack(alignment: .top, spacing: 10) {
                    ForEach(Array(onglets.enumerated()), id: \.element.id) { index, onglet in
                        VStack(spacing: 0) {
                            Button(action: { actif = index }) {
                                Text(onglet.titre)
                                    .font(.system(size: 17, weight: .bold))
                                    .lineLimit(1)
                                    .padding(.horizontal, 16)
                                    .frame(height: 46)
                                    .frame(width: 232)
                                    .foregroundColor(actif == index ? Color(hex: 0x061E54) : .white)
                                    .background(
                                        RoundedRectangle(cornerRadius: 10)
                                            .fill(actif == index ? Color(hex: 0xF1F6FF) : Color.white.opacity(0.10))
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 10)
                                            .stroke(actif == index ? Color(hex: 0x67E8F9) : Color(hex: 0x96BEF5).opacity(0.25),
                                                    lineWidth: actif == index ? 2 : 1)
                                    )
                            }
                            .buttonStyle(.plain)
                            .focused($focusTab, equals: index)

                            if actif == index {
                                colonne(pour: index)
                                    .frame(width: 232, height: 600, alignment: .top)
                                    .padding(.top, 6)
                            }
                        }
                        .frame(width: 232, alignment: .top)
                    }
                }
                .padding(.horizontal, 30)
                .padding(.top, 10)

                Spacer(minLength: 0)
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
        .onChange(of: focusTab) { nouveau in
            if let n = nouveau { actif = n }
        }
    }

    // MARK: - Colonne de l'onglet

    private func colonne(pour index: Int) -> some View {
        let items = lignes(pour: index)
        return ScrollView {
            VStack(spacing: 6) {
                ForEach(items) { ligne in
                    Button(action: { onNavigate(ligne.route) }) {
                        HStack(spacing: 10) {
                            if onglets[index].id == "live" && ligne.id.hasPrefix("cat-") {
                                Image(systemName: "circle.grid.2x2.fill")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundColor(Color(hex: 0x67E8F9))
                                Text("|")
                                    .font(.system(size: 15, weight: .bold))
                                    .foregroundColor(.white.opacity(0.45))
                            }
                            Text(ligne.titre)
                                .font(.system(size: 16, weight: .semibold))
                                .lineLimit(1)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(.white.opacity(0.55))
                        }
                        .padding(.horizontal, 14)
                        .frame(height: 46)
                        .foregroundColor(.white)
                        .background(
                            RoundedRectangle(cornerRadius: 9)
                                .fill(Color.white.opacity(0.10))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 9)
                                .stroke(Color(hex: 0x96BEF5).opacity(0.22), lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(10)
        }
        .background(
            RoundedRectangle(cornerRadius: 14)
                .fill(LinearGradient(colors: [Color(hex: 0x12306E).opacity(0.94), Color(hex: 0x0B1C46).opacity(0.94)],
                                     startPoint: .top, endPoint: .bottom))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14).stroke(Color(hex: 0x82B9FF).opacity(0.45), lineWidth: 1)
        )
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
}
