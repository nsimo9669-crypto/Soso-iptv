import SwiftUI

/// Une ligne de la colonne « catégories » du sélecteur de direct.
struct BrowseCategorie: Identifiable, Hashable {
    let id: String
    let label: String
    let count: Int?
}

/// Sélecteur à deux colonnes du direct : catégories à gauche, chaînes à droite.
///
/// Le panneau est transparent à gauche, le direct reste visible au travers.
/// Chaque catégorie et chaque chaîne est un vrai `Button` : le moteur de focus
/// natif de tvOS gère les quatre directions (gauche / droite entre les deux
/// colonnes, haut / bas dans la colonne active) et joue le son de navigation
/// habituel d'Apple. Aucune touche n'est interceptée par l'application.
///
/// OK sur une catégorie passe aux chaînes de cette catégorie, OK sur une
/// chaîne la lance. Les listes sont indexées par catégorie une seule fois à
/// l'ouverture : le changement de catégorie est un simple accès au
/// dictionnaire, donc instantané.
struct DirectBrowserView: View {
    let categories: [BrowseCategorie]
    /// Chaînes déjà triées, rangées par catégorie, plus deux entrées spéciales
    /// `__ALL__` et `__FAV__`.
    let groupes: [String: [MediaItem]]
    let favoris: Set<String>
    let identifiantCourant: String
    var onActivity: () -> Void
    var onSelect: (MediaItem) -> Void
    var onClose: () -> Void

    @State private var catIndex: Int
    @State private var chanIndex: Int
    @State private var chaines: [MediaItem]
    @State private var categorieActive: String
    /// Ligne focusée : `"cat-<index>"` pour une catégorie, `"ch-<id>"` pour une
    /// chaîne. C'est le moteur de focus natif qui la déplace.
    @FocusState private var focusID: String?

    // MARK: Géométrie du panneau (écran tvOS 1920 x 1080)

    private let panneauLargeur: CGFloat = 1160
    private let panneauHauteur: CGFloat = 880
    private let largeurCategories: CGFloat = 350
    private let margeInterieure: CGFloat = 26
    private let hauteurEntete: CGFloat = 38
    private let ecartEnteteListe: CGFloat = 10

    private let hauteurCategorie: CGFloat = 54
    private let ecartCategorie: CGFloat = 6

    private let hauteurChaine: CGFloat = 78
    private let ecartChaine: CGFloat = 8

    private var hauteurListe: CGFloat {
        panneauHauteur - 2 * margeInterieure - hauteurEntete - ecartEnteteListe
    }

    init(currentID: String,
         currentCategory: String,
         categories: [BrowseCategorie],
         groupes: [String: [MediaItem]],
         favoris: Set<String>,
         onActivity: @escaping () -> Void,
         onSelect: @escaping (MediaItem) -> Void,
         onClose: @escaping () -> Void) {
        self.categories = categories
        self.groupes = groupes
        self.favoris = favoris
        self.identifiantCourant = currentID
        self.onActivity = onActivity
        self.onSelect = onSelect
        self.onClose = onClose

        // Ouverture sur la catégorie de la chaîne en cours, focus sur cette
        // chaîne : on retrouve tout de suite là où on en est.
        let categorie = categories.contains(where: { $0.id == currentCategory }) ? currentCategory : "__ALL__"
        let liste = groupes[categorie] ?? []
        let position = liste.firstIndex(where: { $0.id == currentID }) ?? 0
        _catIndex = State(initialValue: categories.firstIndex(where: { $0.id == categorie }) ?? 0)
        _chanIndex = State(initialValue: position)
        _chaines = State(initialValue: liste)
        _categorieActive = State(initialValue: categorie)
    }

    var body: some View {
        ZStack(alignment: .leading) {
            HStack(alignment: .top, spacing: 24) {
                colonneCategories
                    .frame(width: largeurCategories)
                colonneChaines
                    .frame(maxWidth: .infinity)
            }
            .padding(margeInterieure)
            .frame(width: panneauLargeur, height: panneauHauteur, alignment: .topLeading)
            .background(
                // Panneau transparent : le direct reste visible au travers.
                RoundedRectangle(cornerRadius: 26)
                    .fill(Color.black.opacity(0.26))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 26)
                    .stroke(Color.white.opacity(0.10), lineWidth: 1)
            )
            .padding(.leading, 64)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .onAppear {
            // Laisse la vue entrer dans la hiérarchie avant de donner le
            // focus : sinon l'affectation est perdue à l'ouverture.
            DispatchQueue.main.async {
                if focusID == nil {
                    if chaines.contains(where: { $0.id == identifiantCourant }) {
                        focusID = "ch-\(identifiantCourant)"
                    } else if let premiere = chaines.first {
                        focusID = "ch-\(premiere.id)"
                    } else if !categories.isEmpty {
                        focusID = "cat-\(min(catIndex, categories.count - 1))"
                    }
                }
            }
        }
        // Le déplacement du focus dans les catégories met à jour la colonne
        // des chaînes, comme avant.
        .onChange(of: focusID) { _, id in
            guard let id else { return }
            if id.hasPrefix("cat-"), let index = Int(id.dropFirst(4)),
               categories.indices.contains(index) {
                catIndex = index
                if categorieActive != categories[index].id {
                    appliquerCategorie()
                }
                onActivity()
            } else if id.hasPrefix("ch-"),
                      let index = chaines.firstIndex(where: { "ch-\($0.id)" == id }) {
                chanIndex = index
                onActivity()
            }
        }
        .onExitCommand(perform: onClose)
    }

    private func appliquerCategorie() {
        guard categories.indices.contains(catIndex) else { return }
        // 2.56 : changement de categorie sans animation. Le LazyVStack
        // animait le remplacement de toutes les lignes : la colonne de
        // chaines « sautait » a chaque changement de categorie rapide.
        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            categorieActive = categories[catIndex].id
            chaines = groupes[categorieActive] ?? []
            chanIndex = 0
        }
    }

    // MARK: Colonnes

    private var colonneCategories: some View {
        VStack(alignment: .leading, spacing: ecartEnteteListe) {
            entete("square.grid.2x2.fill", "CATÉGORIES", detail: nil, nombre: nil)

            ScrollViewReader { proxy in
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVStack(alignment: .leading, spacing: ecartCategorie) {
                        ForEach(Array(categories.enumerated()), id: \.element.id) { index, _ in
                            boutonCategorie(index)
                                .id("cat-\(index)")
                        }
                    }
                }
                .frame(height: hauteurListe)
                .clipped()
                .onChange(of: focusID) { _, id in
                    guard let id, id.hasPrefix("cat-") else { return }
                    // 2.56 : defilement sans animation. L'animation sur
                    // chaque deplacement de focus faisait « sauter » la
                    // liste quand on naviguait vite dans la zapette.
                    var tx = Transaction()
                    tx.disablesAnimations = true
                    withTransaction(tx) {
                        proxy.scrollTo(id, anchor: .center)
                    }
                }
            }
        }
        .frame(height: hauteurListe + hauteurEntete + ecartEnteteListe, alignment: .top)
    }

    private func boutonCategorie(_ index: Int) -> some View {
        let categorie = categories[index]
        let selectionnee = index == catIndex
        let active = focusID == "cat-\(index)"
        return Button {
            catIndex = index
            appliquerCategorie()
            if let premiere = chaines.first {
                focusID = "ch-\(premiere.id)"
            }
            onActivity()
        } label: {
            HStack(spacing: 10) {
                Text(categorie.label)
                    .font(.system(size: 23, weight: active ? .bold : .medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Spacer(minLength: 6)
                if let compte = categorie.count, compte > 0 {
                    Text("\(compte)")
                        .font(.system(size: 18, weight: .semibold))
                        .monospacedDigit()
                        .opacity(active ? 0.9 : 0.65)
                }
            }
            .foregroundStyle(.white.opacity(active ? 1 : (selectionnee ? 0.9 : 0.72)))
            .padding(.horizontal, 14)
            .frame(height: hauteurCategorie)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(active ? Color.white.opacity(0.30)
                                 : (selectionnee ? Color.white.opacity(0.13) : Color.clear))
            )
        }
        .buttonStyle(BoutonSansEffetDirect())
        .focusEffectDisabled()
        .focused($focusID, equals: "cat-\(index)")
    }

    private var colonneChaines: some View {
        VStack(alignment: .leading, spacing: ecartEnteteListe) {
            entete("tv.fill", "CHAÎNES", detail: libelleCategorieActive, nombre: chaines.count)

            if chaines.isEmpty {
                Text("Aucune chaîne dans cette catégorie")
                    .font(.system(size: 24, weight: .medium))
                    .foregroundStyle(.white.opacity(0.7))
                    .padding(.top, 46)
                    .padding(.leading, 12)
                Spacer(minLength: 0)
            } else {
                ScrollViewReader { proxy in
                    ScrollView(.vertical, showsIndicators: false) {
                        LazyVStack(alignment: .leading, spacing: ecartChaine) {
                            ForEach(Array(chaines.enumerated()), id: \.element.id) { index, chaine in
                                boutonChaine(index, chaine)
                                    .id("ch-\(chaine.id)")
                            }
                        }
                    }
                    .frame(height: hauteurListe)
                    .clipped()
                    .onChange(of: focusID) { _, id in
                        guard let id, id.hasPrefix("ch-") else { return }
                        withAnimation(.easeOut(duration: 0.05)) {
                            proxy.scrollTo(id, anchor: .center)
                        }
                    }
                }
            }
        }
        .frame(height: hauteurListe + hauteurEntete + ecartEnteteListe, alignment: .top)
    }

    private func boutonChaine(_ index: Int, _ chaine: MediaItem) -> some View {
        let enCours = chaine.id == identifiantCourant
        let selectionnee = index == chanIndex
        let active = focusID == "ch-\(chaine.id)"
        return Button {
            onSelect(chaine)
        } label: {
            HStack(spacing: 14) {
                if !chaine.displayNumber.isEmpty {
                    Text(chaine.displayNumber)
                        .font(.system(size: 20, weight: .heavy))
                        .foregroundStyle(Palette.focusCyan)
                        .frame(minWidth: 56, alignment: .trailing)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(chaine.name)
                        .font(.system(size: 25, weight: active || enCours ? .bold : .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    if !chaine.currentProgram.isEmpty {
                        Text(chaine.currentProgram)
                            .font(.system(size: 17))
                            .foregroundStyle(.white.opacity(0.65))
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 8)
                if favoris.contains(chaine.id) {
                    Image(systemName: "star.fill")
                        .font(.system(size: 18))
                        .foregroundStyle(.yellow)
                }
                if enCours {
                    Text("EN COURS")
                        .font(.system(size: 14, weight: .heavy))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(Palette.focusCyan, in: Capsule())
                }
            }
            .padding(.horizontal, 16)
            .frame(height: hauteurChaine)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(active ? Color.white.opacity(0.30)
                                 : (selectionnee ? Color.white.opacity(0.13) : Color.clear))
            )
            .clipped()
        }
        .buttonStyle(BoutonSansEffetDirect())
        .focusEffectDisabled()
        .focused($focusID, equals: "ch-\(chaine.id)")
    }

    private var libelleCategorieActive: String {
        categories.first(where: { $0.id == categorieActive })?.label ?? "Toutes les chaînes"
    }

    private func entete(_ symbole: String, _ titre: String, detail: String?, nombre: Int?) -> some View {
        HStack(spacing: 10) {
            Image(systemName: symbole)
                .font(.system(size: 20))
            Text(titre)
                .font(.system(size: 23, weight: .heavy))
            if let detail {
                Text(detail)
                    .font(.system(size: 19, weight: .medium))
                    .foregroundStyle(.white.opacity(0.7))
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            if let nombre {
                Text("\(nombre)")
                    .font(.system(size: 19, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(.white.opacity(0.7))
            }
        }
        .foregroundStyle(.white.opacity(0.88))
        .padding(.horizontal, 6)
        .frame(height: hauteurEntete)
    }
}

/// Style neutre : le panneau garde exactement le même aspect qu'avant, sans
/// l'effet de focus natif de tvOS (la ligne focusée est dessinée par le code).
private struct BoutonSansEffetDirect: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
    }
}
