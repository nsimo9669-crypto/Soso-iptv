import SwiftUI

/// Accueil du thème STBEmu, calqué sur les photos de l'application d'origine :
/// - une grande colonne en verre bleu au centre, en HAUT, avec le contenu de
///   l'onglet actif (FAVORITE / ALL / catégories…), qui défile ;
/// - en BAS, un carrousel de grandes tuiles photos (TV · VOD · SÉRIES ·
///   FAVORIS · RECHERCHE · SOURCE · RÉGLAGES) : la tuile active est au
///   centre avec un liseré cyan, ses voisines à gauche et à droite ;
/// - la colonne est collée au-dessus de la tuile active ;
/// - le curseur reste TOUJOURS dans la liste (les tuiles ne prennent pas le
///   focus) : haut/bas parcourt les catégories, et gauche/droite passe à la
///   colonne voisine — les 7 colonnes sont côte à côte dans une vue
///   défilante de la largeur d'une colonne, donc le moteur de focus tvOS
///   fait le déplacement nativement, même quand le curseur est sur une
///   catégorie ; la colonne qui prend le focus vient au centre et le
///   carrousel de tuiles tourne ;
/// - horloge en haut à droite, version en bas à droite.
struct StbEmuHomeView: View {

    @ObservedObject var model: AppModel
    @ObservedObject var settings: SettingsStore
    @ObservedObject var library: LibraryStore

    var onNavigate: (Route) -> Void
    var onPlay: (MediaItem) -> Void

    private struct Ligne: Identifiable, Equatable {
        let id: String
        let titre: String
        var route: Route? = nil
        var icone: String = "tv"
        var etoile: Bool = true
        /// Affiche le séparateur « | » entre l'icône et le titre, comme STBEmu.
        var separateur: Bool = false
    }


    /// Ordre du carrousel : TV → VOD → SÉRIES → FAVORIS → RECHERCHE → SOURCE → RÉGLAGES.
    private let onglets: [Onglet] = [
        Onglet(titre: "TV",
               art: "https://sc02.alicdn.com/kf/Aa9e92f87af5446b8bb7e36545d23d057o.png"),
        Onglet(titre: "VOD",
               art: "https://sc02.alicdn.com/kf/A352cb8a0f9bd4b89a1ae212d9552bcf5z.png"),
        Onglet(titre: "SÉRIES",
               art: "https://sc02.alicdn.com/kf/A49d27b7743a54fa791e7c910f5d990ees.png"),
        Onglet(titre: "FAVORIS", art: "", asset: "FavoritesArt"),
        Onglet(titre: "RECHERCHE", art: "", asset: "SearchArt"),
        Onglet(titre: "SOURCE",
               art: "https://sc02.alicdn.com/kf/A541338d2c4104a168d4ccee57424f594t.png"),
        Onglet(titre: "RÉGLAGES",
               art: "https://sc02.alicdn.com/kf/A315db2ccd3a042de9304cf60dda805ffE.png")
    ]

    // MARK: - Géométrie (écran Apple TV 1920 x 1080, proportions des photos)

    private let tileW: CGFloat = 420
    private let tileH: CGFloat = 190
    private let tileGap: CGFloat = 34
    private let tileTop: CGFloat = 748
    private let colW: CGFloat = 560
    private let colH: CGFloat = 604
    private let colTop: CGFloat = 100
    /// Nombre de lignes rendues à la fois (colonne de 604 pt, lignes de 66 pt).
    private let rangeesVisibles = 7

    @State private var actif: Int = 0
    /// Position dans la colonne de l'onglet actif. La colonne est la SEULE
    /// source de vérité : le contenu affiché et la tuile allumée en bas
    /// viennent tous les deux de `actif`, ils ne peuvent donc plus se
    /// désynchroniser.
    @State private var selection: Int = 0
    /// Le panneau garde lui-même le focus : les quatre flèches arrivent
    /// directement ici, sans passer par le moteur de focus de tvOS.
    @FocusState private var focusPrincipal: Bool

    /// Cache du contenu des sept colonnes. Sans lui, chaque déplacement du
    /// curseur reconstruisait les sept listes complètes (plusieurs centaines
    /// de lignes à chaque appui sur la télécommande) : c'est la cause
    /// principale du manque de fluidité de cet accueil.
    @State private var memoLignes: [Int: [Ligne]] = [:]
    @State private var memoCle: String = ""
    @State private var cadence = Cadence()
    @State private var versionAffichee = ""

    /// Catégories du portail (Stalker) : elles ne sont pas dans AppModel,
    /// il faut les demander comme le fait l'écran VOD / Séries.
    @StateObject private var genresVod = GenreStore()
    @StateObject private var genresSeries = GenreStore()

    private var sourceStalker: SourceConfig? {
        guard let s = settings.activeSource, s.kind == .stalker else { return nil }
        return s
    }

    // MARK: - Catégories

    private func nomsCategories(kind: ContentKind) -> [String] {
        // Seuls le VOD et les séries ont leur propre liste de genres sur un
        // portail Stalker. Pour le DIRECT, les genres viennent des chaînes
        // elles-mêmes (AppModel) : avant, l'onglet TV affichait la liste des
        // séries, donc un contenu qui n'avait rien à voir avec l'onglet.
        if sourceStalker != nil, kind != .live {
            let store = kind == .vod ? genresVod : genresSeries
            return store.genres.map { $0.name }
                .filter { !library.data.hiddenCategories.contains($0) }
        }
        return library.ordered(model.categories(kind: kind,
                                                hidden: library.data.hiddenCategories,
                                                sort: settings.settings.sortMode,
                                                radio: settings.settings.tvRadio))
            .map { $0.name }
    }

    private func categoriesEnCours(kind: ContentKind) -> Bool {
        guard sourceStalker != nil else { return false }
        let store = kind == .vod ? genresVod : genresSeries
        return !store.ready
    }

    // MARK: - Contenu de la colonne, onglet par onglet

    /// Signature légère de tout ce qui peut modifier le contenu des colonnes.
    /// Elle ne lit que quelques propriétés, alors que le calcul complet des
    /// sept listes parcourt toutes les catégories.
    private var signature: String {
        // Écrit en étapes séparées : une seule expression avec autant de
        // conversions demande au compilateur un temps de vérification de type
        // déraisonnable (il abandonne).
        var parties: [String] = []
        parties.reserveCapacity(11)
        if let source = settings.activeSource {
            parties.append(source.id.uuidString)
            parties.append(source.displayName)
        } else {
            parties.append("-")
        }
        parties.append(settings.settings.sortMode.rawValue)
        parties.append(settings.settings.tvRadio.rawValue)
        parties.append(String(library.data.hiddenCategories.count))
        parties.append(library.data.hiddenCategories.joined(separator: ","))
        parties.append(String(library.data.categoryOrder.count))
        parties.append(String(model.items.count))
        parties.append(String(genresVod.genres.count))
        parties.append(String(genresSeries.genres.count))
        parties.append(genresVod.ready ? "1" : "0")
        parties.append(genresSeries.ready ? "1" : "0")
        return parties.joined(separator: "|")
    }

    private func lignes(pour index: Int) -> [Ligne] {
        // Cache valide : on renvoie la liste déjà construite, sans rien
        // recalculer (c'est ce qui rend les déplacements instantanés).
        if memoCle == signature, let cache = memoLignes[index] { return cache }
        return lignesCalculees(pour: index)
    }

    private func lignesCalculees(pour index: Int) -> [Ligne] {
        // Identifiants préfixés par le numéro d'onglet : unique entre les
        // colonnes (le focus ne peut être que sur une seule ligne).
        lignesBrutes(pour: index).map { l in
            Ligne(id: "\(index)|\(l.id)", titre: l.titre, route: l.route,
                  icone: l.icone, etoile: l.etoile, separateur: l.separateur)
        }
    }

    /// Reconstruit le cache des sept colonnes d'un seul coup, hors du corps
    /// de la vue (l'état ne doit jamais être modifié pendant un rendu).
    private func rafraichirMemo() {
        var table: [Int: [Ligne]] = [:]
        table.reserveCapacity(onglets.count)
        for index in 0..<onglets.count {
            table[index] = lignesCalculees(pour: index)
        }
        memoLignes = table
        memoCle = signature
    }

    private func lignesBrutes(pour index: Int) -> [Ligne] {
        switch index {
        case 0: // TV
            var l: [Ligne] = [
                Ligne(id: "l-fav", titre: "FAVORITE", route: .favorites, icone: "tv", etoile: true),
                Ligne(id: "l-all", titre: "ALL", route: .liveAt(""), icone: "tv", etoile: true)
            ]
            for (i, nom) in nomsCategories(kind: .live).enumerated() {
                l.append(Ligne(id: "l-\(i)-\(nom)", titre: nom, route: .liveAt(nom),
                               icone: "tv", etoile: true, separateur: true))
            }
            return l

        case 1: // VOD
            var l: [Ligne] = [
                Ligne(id: "v-fav", titre: "FAVORITE", route: .favorites, icone: "film", etoile: true),
                Ligne(id: "v-all", titre: "ALL", route: .vod, icone: "film", etoile: true)
            ]
            let cats = nomsCategories(kind: .vod)
            if cats.isEmpty && categoriesEnCours(kind: .vod) {
                l.append(Ligne(id: "v-load", titre: "CHARGEMENT DES CATÉGORIES…",
                               icone: "arrow.triangle.2.circlepath", etoile: false))
            }
            for (i, nom) in cats.enumerated() {
                l.append(Ligne(id: "v-\(i)-\(nom)", titre: nom, route: .vodAt(nom),
                               icone: "tv", etoile: true, separateur: true))
            }
            l.append(Ligne(id: "v-search", titre: "RECHERCHER UN FILM", route: .search,
                           icone: "magnifyingglass", etoile: false))
            return l

        case 2: // SÉRIES
            var l: [Ligne] = [
                Ligne(id: "s-fav", titre: "FAVORITE", route: .favorites, icone: "tv", etoile: true),
                Ligne(id: "s-all", titre: "ALL", route: .series, icone: "tv", etoile: true)
            ]
            let cats = nomsCategories(kind: .series)
            if cats.isEmpty && categoriesEnCours(kind: .series) {
                l.append(Ligne(id: "s-load", titre: "CHARGEMENT DES CATÉGORIES…",
                               icone: "arrow.triangle.2.circlepath", etoile: false))
            }
            for (i, nom) in cats.enumerated() {
                l.append(Ligne(id: "s-\(i)-\(nom)", titre: nom, route: .seriesAt(nom),
                               icone: "tv", etoile: true, separateur: true))
            }
            l.append(Ligne(id: "s-search", titre: "RECHERCHER UNE SÉRIE", route: .search,
                           icone: "magnifyingglass", etoile: false))
            return l

        case 3: // FAVORIS
            return [
                Ligne(id: "f-all", titre: "TOUS LES FAVORIS", route: .favorites, icone: "tv", etoile: true),
                Ligne(id: "f-live", titre: "CHAÎNES FAVORITES", route: .favorites, icone: "tv", etoile: true, separateur: true),
                Ligne(id: "f-vod", titre: "FILMS FAVORIS", route: .favorites, icone: "tv", etoile: true, separateur: true),
                Ligne(id: "f-series", titre: "SÉRIES FAVORITES", route: .favorites, icone: "tv", etoile: true, separateur: true)
            ]

        case 4: // RECHERCHE
            return [
                Ligne(id: "r-all", titre: "RECHERCHER", route: .search, icone: "magnifyingglass", etoile: false),
                Ligne(id: "r-film", titre: "UN FILM", route: .search, icone: "magnifyingglass", etoile: false),
                Ligne(id: "r-serie", titre: "UNE SÉRIE", route: .search, icone: "magnifyingglass", etoile: false),
                Ligne(id: "r-chaine", titre: "UNE CHAÎNE", route: .search, icone: "magnifyingglass", etoile: false)
            ]

        case 5: // SOURCE
            let nom = settings.activeSource?.displayName ?? "Aucune source"
            return [
                Ligne(id: "src-list", titre: "MES SOURCES", route: .sources, icone: "tv", etoile: true, separateur: true),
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

    /// Horloge isolée dans sa propre vue : sinon le rafraîchissement toutes
    /// les 20 s reconstruisait toute la page d'accueil. Le formateur est créé
    /// une seule fois, au lieu d'un `DateFormatter` par rendu.
    private struct HorlogeSTB: View, Equatable {

        /// Toujours « égale » : l'horloge ne dépend d'aucune donnée du parent,
        /// elle ne se redessine donc jamais quand on navigue.
        static func == (a: HorlogeSTB, b: HorlogeSTB) -> Bool { true }

        @State private var maintenant = Date()

        private static let format: DateFormatter = {
            let formateur = DateFormatter()
            formateur.dateFormat = "HH:mm"
            return formateur
        }()

        var body: some View {
            Text(Self.format.string(from: maintenant))
                .font(.system(size: 26, weight: .semibold))
                .foregroundColor(.white.opacity(0.95))
                .onReceive(Timer.publish(every: 20, on: .main, in: .common).autoconnect()) { valeur in
                    maintenant = valeur
                }
        }
    }

    /// Calculée une seule fois, à l'affichage : avant, elle relisait le
    /// Bundle, les réglages et le thème à chaque appui sur la télécommande.
    @MainActor private func calculerVersion() -> String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?"
        let themeName = ThemeManager.shared.currentTheme.name
        let switches = UserDefaults.standard.integer(forKey: "haizer_theme_switch_count")
        return "v\(version) · build \(build) — Thème: \(themeName) · T\(switches)"
    }

    // MARK: - Corps

    var body: some View {
        // Le bouton racine est le seul élément focusable de l'écran : c'est
        // lui qui reçoit OK (son action) et les flèches (onMoveCommand).
        // Un simple `.onTapGesture` sur une vue `.focusable()` ne recevait OK
        // qu'une fois sur deux ; un vrai bouton répond à tous les coups.
        Button(action: valider) {
            GeometryReader { geo in
                let largeur = geo.size.width
                let hauteur = geo.size.height

                ZStack(alignment: .topLeading) {
                    FondSTB().equatable()

                    // Horloge (haut droite)
                    HorlogeSTB().equatable()
                        .padding(.trailing, 46)
                        .frame(width: largeur, alignment: .trailing)
                        .offset(y: 16)

                    // Une seule colonne, celle de l'onglet actif. Plus de vue
                    // défilante de sept colonnes : le contenu ne peut donc plus
                    // provenir d'un autre onglet que celui du curseur. Le
                    // carrousel du bas tourne en boucle (360°) en même temps.
                    colonne
                        .frame(width: colW, height: colH)
                        .offset(x: (largeur - colW) / 2, y: colTop)

                    // Carrousel de tuiles, en bas
                    TuilesSTB(onglets: onglets, actif: actif, largeur: largeur,
                              tileW: tileW, tileH: tileH, tileGap: tileGap)
                        .equatable()
                        .offset(y: tileTop)

                    // Version (bas droite)
                    Text(versionAffichee)
                        .font(.system(size: 18, weight: .medium))
                        .foregroundColor(.white.opacity(0.7))
                        .padding(.trailing, 34)
                        .frame(width: largeur, alignment: .trailing)
                        .offset(y: hauteur - 32)
                }
                .contentShape(Rectangle())
            }
        }
        .buttonStyle(BoutonSansEffet())
        .focused($focusPrincipal)
        .focusEffectDisabled()
        .onMoveCommand(perform: deplacer)
        .onAppear {
            rafraichirMemo()
            bornerSelection()
            versionAffichee = calculerVersion()
            // Le panneau prend le focus tout de suite : les flèches lui
            // arrivent directement, sans dépendre du moteur de focus.
            DispatchQueue.main.async { focusPrincipal = true }
            // Le son est préparé hors du fil d'affichage : le premier appui
            // ne l'attend pas.
            ClickNavigateur.shared.preparer()
        }
        .task(id: settings.activeSource?.id) {
            // Catégories VOD et séries du portail Stalker.
            guard let src = sourceStalker else { return }
            await genresVod.load(source: src, kind: .vod)
            await genresSeries.load(source: src, kind: .series)
        }
        // Les catégories arrivent après le premier affichage (cache disque
        // puis portail) : le cache est reconstruit une fois, pas à chaque
        // déplacement du curseur.
        .onChange(of: signature) { _, _ in
            rafraichirMemo()
            bornerSelection()
        }
        // On quitte l'accueil : le moteur du clic rend la sortie audio au
        // lecteur vidéo.
        .onDisappear { ClickNavigateur.shared.arreter() }
    }

    // Le carrousel de tuiles vit dans sa propre vue (TuilesSTB, en bas de ce
    // fichier) pour ne pas etre reconstruit quand seule la selection bouge.

    // MARK: - Colonnes du contenu

    // MARK: - Colonne du contenu

    /// Lignes de l'onglet actif (liste déjà mise en cache).
    private var lignesActives: [Ligne] {
        lignes(pour: actif)
    }

    /// Fenêtre de lignes rendues : la sélection reste au centre. Comme dans le
    /// sélecteur du direct, une fenêtre glissante coûte bien moins cher qu'un
    /// défilement de plusieurs centaines de lignes.
    private var fenetre: Range<Int> {
        let total = lignesActives.count
        guard total > rangeesVisibles else { return 0..<total }
        let depart = min(max(0, selection - rangeesVisibles / 2), total - rangeesVisibles)
        return depart..<(depart + rangeesVisibles)
    }

    private var colonne: some View {
        let items = lignesActives
        return ZStack(alignment: .top) {
            RoundedRectangle(cornerRadius: 16)
                .fill(LinearGradient(colors: [Color(hex: 0x1B4FB5).opacity(0.55),
                                              Color(hex: 0x10357E).opacity(0.55)],
                                     startPoint: .top, endPoint: .bottom))

            VStack(spacing: 10) {
                ForEach(Array(fenetre), id: \.self) { index in
                    ligneView(items[index], selectionne: index == selection)
                }
                Spacer(minLength: 0)
            }
            .padding(14)
            .frame(height: colH, alignment: .top)
            .clipped()
        }
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color(hex: 0x82B9FF).opacity(0.35), lineWidth: 1))
    }

    // MARK: - Télécommande

    /// Toutes les touches arrivent ici, le panneau gardant le focus :
    /// HAUT / BAS parcourent la colonne de l'onglet affiché, GAUCHE / DROITE
    /// font tourner le carrousel sur 360° (après RÉGLAGES on revient sur TV,
    /// et après TV on retombe sur RÉGLAGES dans l'autre sens).
    private func deplacer(_ direction: MoveCommandDirection) {
        ClickNavigateur.shared.clic()
        switch direction {
        case .up:
            guard selection > 0 else { return }
            selection = max(0, selection - cadence.pas(direction))
        case .down:
            let total = lignesActives.count
            guard selection < total - 1 else { return }
            selection = min(total - 1, selection + cadence.pas(direction))
        case .left:
            changerOnglet(pas: -1)
        case .right:
            changerOnglet(pas: 1)
        @unknown default:
            return
        }
    }

    /// Accélération quand la touche est maintenue : le premier appui avance
    /// d'une ligne, puis deux, puis trois. Un appui isolé reste toujours
    /// d'une seule ligne.
    private final class Cadence {
        private var direction: MoveCommandDirection = .up
        private var date = Date.distantPast
        private var pasCourant = 1

        func pas(_ nouvelle: MoveCommandDirection) -> Int {
            let maintenant = Date()
            let ecart = maintenant.timeIntervalSince(date)
            if nouvelle == direction, ecart < 0.18 {
                pasCourant = min(pasCourant + 1, 3)
            } else {
                pasCourant = 1
            }
            direction = nouvelle
            date = maintenant
            return pasCourant
        }
    }

    private func changerOnglet(pas: Int) {
        let total = onglets.count
        guard total > 0 else { return }
        let suivant = ((actif + pas) % total + total) % total
        actif = suivant
        // Nouvel onglet : on repart de sa première ligne.
        selection = 0
    }

    private func valider() {
        let items = lignesActives
        guard items.indices.contains(selection) else { return }
        guard let route = items[selection].route else { return }
        ClickNavigateur.shared.clic()
        onNavigate(route)
    }

    /// Les catégories arrivent en plusieurs fois : on garde toujours le
    /// curseur dans les limites de la liste affichée.
    private func bornerSelection() {
        let total = lignes(pour: actif).count
        if total <= 0 { selection = 0; return }
        if selection > total - 1 { selection = total - 1 }
        if selection < 0 { selection = 0 }
    }

    @ViewBuilder
    private func ligneView(_ ligne: Ligne, selectionne: Bool) -> some View {
        // Aucun bouton natif : c'est le panneau qui garde le focus, sinon les
        // flèches seraient avalées par le moteur de focus de tvOS.
        // `equatable()` : quand la sélection bouge, seules les deux lignes
        // concernées (l'ancienne et la nouvelle) sont redessinées.
        if ligne.route == nil {
            LigneSTB(ligne: ligne, estFocus: false)
                .equatable()
                .opacity(0.8)
        } else {
            LigneSTB(ligne: ligne, estFocus: selectionne)
                .equatable()
        }
    }

    /// Une ligne de la colonne. Vue séparée et Equatable : SwiftUI ne
    /// redessine pas les lignes dont l'état n'a pas changé.
    private struct LigneSTB: View, Equatable {

        let ligne: Ligne
        let estFocus: Bool

        var body: some View {
            contenu
        }

        private var contenu: some View {
        HStack(spacing: 10) {
            Image(systemName: ligne.icone)
                .font(.system(size: 20, weight: .bold))
                .foregroundColor(estFocus ? Color(hex: 0x061E54) : Color(hex: 0x8FC2FF))
                .frame(width: 24)
            if ligne.separateur {
                Text("|")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundColor(estFocus ? Color(hex: 0x061E54).opacity(0.6) : .white.opacity(0.45))
            }
            Text(ligne.titre)
                .font(.system(size: 27, weight: .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Spacer(minLength: 0)
            if ligne.route != nil {
                Image(systemName: ligne.etoile ? (estFocus ? "star.fill" : "star") : "chevron.right")
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundColor(estFocus ? Color(hex: 0x1B4FB5) : .white.opacity(0.85))
            }
        }
        .padding(.horizontal, 16)
        .frame(height: 66)
        .foregroundColor(estFocus ? Color(hex: 0x061E54) : .white)
        .background(
            RoundedRectangle(cornerRadius: 9)
                .fill(estFocus ? Color.white : Color.white.opacity(0.10))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 9)
                .stroke(estFocus ? Color(hex: 0x67E8F9) : Color(hex: 0x96BEF5).opacity(0.30),
                        lineWidth: estFocus ? 2 : 1)
        )
        }
    }

}

/// Fond de l'accueil STBEmu. Vue séparée et Equatable qui se déclare toujours
/// égale à elle-même : SwiftUI ne la reconstruit jamais quand on se déplace
/// dans la liste. Le rendu en texture (`drawingGroup`) a été retiré : sur
/// tvOS il recréait la texture à chaque image, ce qui coûtait plus cher que
/// les trois dégradés eux-mêmes.
private struct FondSTB: View, Equatable {

    static func == (a: FondSTB, b: FondSTB) -> Bool { true }

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(hex: 0x1C55C8), Color(hex: 0x0B2364)], startPoint: .top, endPoint: .bottom)
            RadialGradient(colors: [Color(hex: 0x2E7BE8).opacity(0.55), Color.clear],
                           center: .init(x: 0.5, y: 0.0), startRadius: 40, endRadius: 1200)
            RadialGradient(colors: [Color(hex: 0x051538).opacity(0.55), Color.clear],
                           center: .init(x: 0.5, y: 1.0), startRadius: 40, endRadius: 1000)
        }
        .ignoresSafeArea()
    }
}

/// Style neutre pour le bouton racine de l'accueil : il doit rester
/// strictement invisible à l'écran (aucun assombrissement à l'appui).
private struct BoutonSansEffet: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
    }
}

/// Carrousel de tuiles du bas. Vue séparée et Equatable : quand on descend
/// dans la liste (seule la sélection change), SwiftUI ne la recalcule pas du
/// tout. Elle ne dépend que de l'onglet actif.
private struct TuilesSTB: View, Equatable {

    let onglets: [Onglet]
    let actif: Int
    let largeur: CGFloat
    let tileW: CGFloat
    let tileH: CGFloat
    let tileGap: CGFloat

    static func == (a: TuilesSTB, b: TuilesSTB) -> Bool {
        a.actif == b.actif && a.largeur == b.largeur && a.onglets.count == b.onglets.count
    }

    private var vision: [Int] {
        let n = onglets.count
        return [(actif - 1 + n) % n, actif, (actif + 1) % n]
    }

    private func decalage(_ index: Int) -> Int {
        let n = onglets.count
        if index == actif { return 0 }
        if index == (actif - 1 + n) % n { return -1 }
        return 1
    }

    var body: some View {
        ZStack {
            ForEach(vision, id: \.self) { index in
                tuile(index)
                    .offset(x: CGFloat(decalage(index)) * (tileW + tileGap))
            }
        }
        .frame(width: largeur, height: tileH)
        .animation(.easeOut(duration: 0.12), value: actif)
    }

    /// Tuile d'illustration : elle ne prend JAMAIS le focus (le curseur reste
    /// dans la liste) ; elle reflète seulement l'onglet actif.
    @ViewBuilder
    private func tuile(_ index: Int) -> some View {
        let estActif = actif == index
        let o = onglets[index]
        ZStack {
            if let asset = o.asset {
                Image(asset)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } else {
                RemoteImage(url: o.art, contentMode: .fill)
            }
            Text(o.titre)
                .font(.system(size: 46, weight: .heavy, design: .rounded))
                .foregroundColor(.white)
                .shadow(color: .black.opacity(0.6), radius: 6, x: 0, y: 2)
                .lineLimit(1)
                .minimumScaleFactor(0.55)
                .padding(.horizontal, 14)
        }
        .frame(width: tileW, height: tileH)
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .stroke(estActif ? Color(hex: 0x67E8F9) : Color.white.opacity(0.22),
                        lineWidth: estActif ? 4 : 1)
        )
    }
}

/// Un onglet du carrousel : son libelle et l'illustration de sa tuile.
private struct Onglet {
    let titre: String
    let art: String
    var asset: String? = nil
}
