import SwiftUI

/// Accueil du thème STBEmu (design des photos) :
/// - barre d'onglets TOUT EN HAUT, défilante : l'onglet actif reste centré
///   sous le curseur ; gauche/droite change d'onglet immédiatement ;
/// - une grande colonne en verre bleu, collée SOUS l'onglet actif (même
///   largeur, toute la hauteur disponible), avec TOUT le contenu de cet
///   onglet (toutes les catégories live, VOD, séries…) ;
/// - quand le curseur est DANS la colonne, gauche/droite passe directement
///   à l'onglet voisin (la colonne change, l'onglet se recentre), sans
///   remonter sur la barre ; haut/bas parcourt la colonne, et remonter
///   au-dessus du premier élément rend la main à la barre d'onglets ;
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
        var route: Route? = nil
        var icone: String = "tv"
        var etoile: Bool = true
    }

    private struct Onglet {
        let titre: String
        let icone: String
    }

    /// Tous les onglets de base de l'application.
    private let onglets: [Onglet] = [
        Onglet(titre: "LIVE TV", icone: "tv"),
        Onglet(titre: "VOD", icone: "film"),
        Onglet(titre: "SÉRIES", icone: "play.rectangle"),
        Onglet(titre: "FAVORIS", icone: "star"),
        Onglet(titre: "RECHERCHE", icone: "magnifyingglass"),
        Onglet(titre: "SOURCE", icone: "antenna.radiowaves.left.and.right"),
        Onglet(titre: "RÉGLAGES", icone: "gearshape")
    ]

    // MARK: - Géométrie (écran Apple TV 1920 x 1080)

    private let tabW: CGFloat = 420
    private let tabH: CGFloat = 66
    private let tabGap: CGFloat = 14
    private let tabTop: CGFloat = 56

    @State private var actif: Int = 0
    @State private var now = Date()
    @FocusState private var focusTab: Int?
    @FocusState private var focusLigne: String?

    /// Catégories du portail (Stalker) : elles ne sont pas dans AppModel,
    /// il faut les demander comme le fait l'écran VOD / Séries.
    @StateObject private var genresVod = GenreStore()
    @StateObject private var genresSeries = GenreStore()

    private let clock = Timer.publish(every: 20, on: .main, in: .common).autoconnect()

    private var sourceStalker: SourceConfig? {
        guard let s = settings.activeSource, s.kind == .stalker else { return nil }
        return s
    }

    // MARK: - Catégories d'un onglet

    private func nomsCategories(kind: ContentKind) -> [String] {
        if sourceStalker != nil {
            let store = kind == .vod ? genresVod : genresSeries
            return store.genres.map { $0.name }
                .filter { !library.data.hiddenCategories.contains($0) }
        }
        return library.ordered(model.categories(kind: kind,
                                                hidden: library.data.hiddenCategories,
                                                sort: settings.settings.sortMode,
                                                radio: .all))
            .map { $0.name }
    }

    private func categoriesEnCours(kind: ContentKind) -> Bool {
        guard sourceStalker != nil else { return false }
        let store = kind == .vod ? genresVod : genresSeries
        return !store.ready
    }

    // MARK: - Contenu de la colonne, onglet par onglet

    private func lignes(pour index: Int) -> [Ligne] {
        switch index {
        case 0: // LIVE TV
            let cats = nomsCategories(kind: .live)
            var l: [Ligne] = [
                Ligne(id: "l-fav", titre: "FAVORITE", route: .favorites, icone: "star.fill"),
                Ligne(id: "l-all", titre: "ALL", route: .liveAt(""), icone: "tv")
            ]
            for (i, nom) in cats.enumerated() {
                l.append(Ligne(id: "l-\(i)-\(nom)", titre: nom, route: .liveAt(nom), icone: "tv"))
            }
            return l

        case 1: // VOD
            var l: [Ligne] = [
                Ligne(id: "v-all", titre: "TOUS LES FILMS", route: .vod, icone: "film", etoile: false)
            ]
            let cats = nomsCategories(kind: .vod)
            if cats.isEmpty && categoriesEnCours(kind: .vod) {
                l.append(Ligne(id: "v-load", titre: "CHARGEMENT DES CATÉGORIES…",
                               icone: "arrow.triangle.2.circlepath", etoile: false))
            }
            for (i, nom) in cats.enumerated() {
                l.append(Ligne(id: "v-\(i)-\(nom)", titre: nom, route: .vodAt(nom),
                               icone: "folder.fill", etoile: false))
            }
            l.append(Ligne(id: "v-search", titre: "RECHERCHER UN FILM", route: .search,
                           icone: "magnifyingglass", etoile: false))
            return l

        case 2: // SÉRIES
            var l: [Ligne] = [
                Ligne(id: "s-all", titre: "TOUTES LES SÉRIES", route: .series,
                      icone: "play.rectangle", etoile: false)
            ]
            let cats = nomsCategories(kind: .series)
            if cats.isEmpty && categoriesEnCours(kind: .series) {
                l.append(Ligne(id: "s-load", titre: "CHARGEMENT DES CATÉGORIES…",
                               icone: "arrow.triangle.2.circlepath", etoile: false))
            }
            for (i, nom) in cats.enumerated() {
                l.append(Ligne(id: "s-\(i)-\(nom)", titre: nom, route: .seriesAt(nom),
                               icone: "folder.fill", etoile: false))
            }
            l.append(Ligne(id: "s-search", titre: "RECHERCHER UNE SÉRIE", route: .search,
                           icone: "magnifyingglass", etoile: false))
            return l

        case 3: // FAVORIS
            return [
                Ligne(id: "f-all", titre: "TOUS LES FAVORIS", route: .favorites, icone: "star.fill"),
                Ligne(id: "f-live", titre: "CHAÎNES FAVORITES", route: .favorites, icone: "tv"),
                Ligne(id: "f-vod", titre: "FILMS FAVORIS", route: .favorites, icone: "film"),
                Ligne(id: "f-series", titre: "SÉRIES FAVORITES", route: .favorites, icone: "play.rectangle")
            ]

        case 4: // RECHERCHE
            return [
                Ligne(id: "r-all", titre: "RECHERCHER", route: .search, icone: "magnifyingglass", etoile: false),
                Ligne(id: "r-film", titre: "UN FILM", route: .search, icone: "film", etoile: false),
                Ligne(id: "r-serie", titre: "UNE SÉRIE", route: .search, icone: "play.rectangle", etoile: false),
                Ligne(id: "r-chaine", titre: "UNE CHAÎNE", route: .search, icone: "tv", etoile: false)
            ]

        case 5: // SOURCE
            let nom = settings.activeSource?.displayName ?? "Aucune source"
            return [
                Ligne(id: "src-list", titre: "MES SOURCES", route: .sources, icone: "antenna.radiowaves.left.and.right", etoile: false),
                Ligne(id: "src-add", titre: "AJOUTER UNE SOURCE", route: .sources, icone: "plus.circle.fill", etoile: false),
                Ligne(id: "src-cur", titre: "ACTIVE : \(nom)", route: .sources, icone: "dot.radiowaves.left.and.right", etoile: false)
            ]

        default: // RÉGLAGES
            return [
                Ligne(id: "p-gen", titre: "RÉGLAGES GÉNÉRAUX", route: .settings, icone: "gearshape", etoile: false),
                Ligne(id: "p-theme", titre: "THÈME", route: .theme, icone: "paintpalette.fill", etoile: false),
                Ligne(id: "p-remote", titre: "TÉLÉCOMMANDE", route: .remote, icone: "appletvremote.gen1", etoile: false),
                Ligne(id: "p-logs", titre: "JOURNAL", route: .logs, icone: "doc.text.fill", etoile: false)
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
        GeometryReader { geo in
            let largeur = geo.size.width
            let hauteur = geo.size.height
            let colTop = tabTop + tabH + 10
            let colH = max(200, hauteur - colTop - 34)
            let colW = tabW

            ZStack(alignment: .topLeading) {
                fond

                // Horloge (haut droite)
                Text(heure)
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundColor(.white.opacity(0.92))
                    .padding(.trailing, 46)
                    .frame(width: largeur, alignment: .trailing)
                    .offset(y: 18)

                // Barre d'onglets défilante, centrée sur l'onglet actif
                barreOnglets(largeur: largeur)
                    .offset(y: tabTop)

                // Colonne du contenu, collée sous l'onglet actif (centré) et
                // sur toute la hauteur de l'écran.
                colonne
                    .frame(width: colW, height: colH)
                    .offset(x: (largeur - colW) / 2, y: colTop)

                // Version (bas droite)
                Text(versionTexte)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundColor(.white.opacity(0.62))
                    .padding(.trailing, 32)
                    .frame(width: largeur, alignment: .trailing)
                    .offset(y: hauteur - 30)
            }
        }
        .onReceive(clock) { now = $0 }
        .defaultFocus($focusTab, 0)
        .onAppear {
            // Filet de sécurité : si le focus par défaut n'a pas pris (retour
            // d'un écran), on pose le curseur sur l'onglet actif.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
                if focusTab == nil && focusLigne == nil { focusTab = actif }
            }
        }
        .task(id: settings.activeSource?.id) {
            // Catégories VOD et séries du portail Stalker : sans cela la
            // colonne n'affichait que « Tous les films / Toutes les séries ».
            guard let src = sourceStalker else { return }
            await genresVod.load(source: src, kind: .vod)
            await genresSeries.load(source: src, kind: .series)
        }
    }

    // MARK: - Barre d'onglets

    private func barreOnglets(largeur: CGFloat) -> some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: tabGap) {
                    ForEach(Array(onglets.enumerated()), id: \.offset) { index, onglet in
                        boutonOnglet(index: index, onglet: onglet)
                            .id(index)
                    }
                }
                // Marge de chaque côté : n'importe quel onglet peut venir au centre.
                .padding(.horizontal, max(0, (largeur - tabW) / 2))
                .padding(.vertical, 10)
            }
            .scrollClipDisabled()
            .frame(width: largeur, height: tabH + 20)
            .focusSection()
            .onChange(of: focusTab) { _, nouveau in
                guard let n = nouveau else { return }
                if n != actif { actif = n }
            }
            .onChange(of: actif) { _, n in
                withAnimation(.easeInOut(duration: 0.22)) {
                    proxy.scrollTo(n, anchor: .center)
                }
            }
        }
    }

    private func boutonOnglet(index: Int, onglet: Onglet) -> some View {
        let estFocus = focusTab == index
        let estActif = actif == index
        return Button {
            actif = index
        } label: {
            HStack(spacing: 10) {
                Image(systemName: onglet.icone)
                    .font(.system(size: 22, weight: .bold))
                Text(onglet.titre)
                    .font(.system(size: 28, weight: .heavy, design: .rounded))
                    .kerning(0.6)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .foregroundColor(estFocus ? Color(hex: 0x061E54) : .white)
            .frame(width: tabW, height: tabH)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(estFocus ? Color.white
                          : Color(hex: 0x1B4FA8).opacity(estActif ? 0.95 : 0.55))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(estActif ? Color(hex: 0x67E8F9) : Color.white.opacity(0.22),
                            lineWidth: estActif ? 3 : 1)
            )
            .scaleEffect(estFocus ? 1.05 : 1.0)
            .animation(.easeOut(duration: 0.12), value: estFocus)
        }
        .buttonStyle(.plain)
        .focused($focusTab, equals: index)
    }

    // MARK: - Colonne du contenu

    private var colonne: some View {
        let items = lignes(pour: actif)
        return ScrollView {
            VStack(spacing: 8) {
                ForEach(items) { ligne in
                    ligneView(ligne)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity)
        }
        .id(actif)
        .focusSection()
        // Curseur dans la liste : gauche/droite passe à l'onglet voisin.
        .onMoveCommand { direction in
            switch direction {
            case .left: basculerColonne(-1)
            case .right: basculerColonne(1)
            default: break
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(LinearGradient(colors: [Color(hex: 0x12306E).opacity(0.96), Color(hex: 0x0B1C46).opacity(0.96)],
                                     startPoint: .top, endPoint: .bottom))
        )
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color(hex: 0x82B9FF).opacity(0.45), lineWidth: 1))
    }

    /// Change d'onglet depuis la colonne (gauche/droite) et garde le curseur
    /// dans la nouvelle colonne, sur son premier élément.
    private func basculerColonne(_ delta: Int) {
        let cible = actif + delta
        guard onglets.indices.contains(cible) else { return }
        actif = cible
        let premiere = lignes(pour: cible).first(where: { $0.route != nil })?.id
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.09) {
            if let premiere { focusLigne = premiere }
        }
    }

    @ViewBuilder
    private func ligneView(_ ligne: Ligne) -> some View {
        let estFocus = focusLigne == ligne.id
        if let route = ligne.route {
            Button(action: { onNavigate(route) }) {
                contenuLigne(ligne, estFocus: estFocus)
            }
            .buttonStyle(.plain)
            .focused($focusLigne, equals: ligne.id)
        } else {
            contenuLigne(ligne, estFocus: false)
                .opacity(0.75)
        }
    }

    private func contenuLigne(_ ligne: Ligne, estFocus: Bool) -> some View {
        HStack(spacing: 12) {
            Image(systemName: ligne.icone)
                .font(.system(size: 21, weight: .bold))
                .foregroundColor(estFocus ? Color(hex: 0x061E54) : Color(hex: 0x67E8F9))
                .frame(width: 26)
            Text(ligne.titre)
                .font(.system(size: 27, weight: .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Spacer(minLength: 0)
            if ligne.route != nil {
                Image(systemName: ligne.etoile ? (estFocus ? "star.fill" : "star") : "chevron.right")
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundColor(estFocus ? Color(hex: 0x061E54) : .white.opacity(0.85))
            }
        }
        .padding(.horizontal, 16)
        .frame(height: 68)
        .foregroundColor(estFocus ? Color(hex: 0x061E54) : .white)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(estFocus ? Color.white : Color(hex: 0x2A63C8).opacity(0.55))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(estFocus ? Color(hex: 0x67E8F9) : Color(hex: 0x96BEF5).opacity(0.22),
                        lineWidth: estFocus ? 2 : 1)
        )
        .animation(.easeOut(duration: 0.10), value: estFocus)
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
