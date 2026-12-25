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
    /// Ligne focusée, identifiée par `"<onglet>|<id>"`. C'est le moteur de
    /// focus natif de tvOS qui déplace ce focus d'une ligne à l'autre (et
    /// d'une colonne à l'autre) : c'est lui qui joue le son de navigation.
    @FocusState private var focusLigne: String?

    /// Cache du contenu des sept colonnes. Sans lui, chaque déplacement du
    /// curseur reconstruisait les sept listes complètes (plusieurs centaines
    /// de lignes à chaque appui sur la télécommande) : c'est la cause
    /// principale du manque de fluidité de cet accueil.
    @State private var memoLignes: [Int: [Ligne]] = [:]
    @State private var memoCle: String = ""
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
        let switches = UserDefaults.standard.integer(forKey: "mystb_theme_switch_count")
        return "v\(version) · build \(build) — Thème: \(themeName) · T\(switches)"
    }

    // MARK: - Corps

    var body: some View {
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

                // Les sept colonnes sont côte à côte dans une vue défilante :
                // le moteur de focus natif de tvOS passe de l'une à l'autre
                // avec GAUCHE / DROITE et se déplace dans la liste avec
                // HAUT / BAS. C'est ce déplacement du focus qui déclenche le
                // son de navigation d'Apple.
                colonnes
                    .frame(width: largeur, height: colH)
                    .offset(y: colTop)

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
            .frame(width: largeur, height: hauteur, alignment: .topLeading)
        }
        .onAppear {
            rafraichirMemo()
            versionAffichee = calculerVersion()
            DispatchQueue.main.async {
                if focusLigne == nil, let premiere = lignes(pour: actif).first {
                    focusLigne = premiere.id
                }
            }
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
            let items = lignes(pour: actif)
            if focusLigne == nil || !items.contains(where: { $0.id == focusLigne }) {
                focusLigne = items.first?.id
            }
        }
        // L'onglet actif est celui de la colonne qui contient le focus : le
        // carrousel de tuiles et la colonne défilante restent ainsi toujours
        // sur le même onglet.
        .onChange(of: focusLigne) { _, nouveau in
            guard let nouveau, let barre = nouveau.firstIndex(of: "|"),
                  let index = Int(nouveau[..<barre]) else { return }
            if index != actif { actif = index }
        }
    }

    // MARK: - Colonnes du contenu

    private var colonnes: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 760) {
                    ForEach(0..<onglets.count, id: \.self) { index in
                        colonne(pour: index)
                            .frame(width: colW, height: colH, alignment: .top)
                            .id("col\(index)")
                    }
                }
                .padding(.horizontal, (1920 - colW) / 2)
            }
            .onChange(of: actif) { _, nouveau in
                withAnimation(.easeOut(duration: 0.12)) {
                    proxy.scrollTo("col\(nouveau)", anchor: .center)
                }
            }
        }
    }

    private func colonne(pour index: Int) -> some View {
        let items = lignes(pour: index)
        return ScrollViewReader { proxy in
            ScrollView(.vertical, showsIndicators: false) {
                LazyVStack(spacing: 10) {
                    ForEach(items) { ligne in
                        ligneBouton(ligne)
                            .id(ligne.id)
                    }
                }
                .padding(14)
            }
            .background(
                RoundedRectangle(cornerRadius: 16)
                    .fill(LinearGradient(colors: [Color(hex: 0x1B4FB5).opacity(0.55),
                                                  Color(hex: 0x10357E).opacity(0.55)],
                                         startPoint: .top, endPoint: .bottom))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16)
                    .stroke(Color(hex: 0x82B9FF).opacity(0.35), lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 16))
            // La ligne qui prend le focus reste au centre de la colonne.
            .onChange(of: focusLigne) { _, id in
                guard let id, id.hasPrefix("\(index)|") else { return }
                withAnimation(.easeOut(duration: 0.08)) {
                    proxy.scrollTo(id, anchor: .center)
                }
            }
        }
    }

    @ViewBuilder
    private func ligneBouton(_ ligne: Ligne) -> some View {
        // Chaque ligne est un vrai Button : c'est le moteur de focus de tvOS
        // qui la met au focus et qui émet le son de navigation. Aucun faux
        // clic n'est joué par l'application.
        if ligne.route == nil {
            LigneSTB(ligne: ligne, estFocus: false)
                .equatable()
                .opacity(0.8)
        } else {
            Button {
                valider(ligne)
            } label: {
                LigneSTB(ligne: ligne, estFocus: focusLigne == ligne.id)
                    .equatable()
            }
            .buttonStyle(BoutonSansEffet())
            .focusEffectDisabled()
            .focused($focusLigne, equals: ligne.id)
        }
    }

    private func valider(_ ligne: Ligne) {
        guard let route = ligne.route else { return }
        onNavigate(route)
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
