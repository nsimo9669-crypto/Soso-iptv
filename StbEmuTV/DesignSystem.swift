import SwiftUI

// ============================================================================
// 2.62 — SYSTÈME DE DESIGN « Haizer » (refonte de l'interface)
// ----------------------------------------------------------------------------
// Feuille de style unique pour tout l'écran : palette, typographie, rayons,
// espacements et composants de base. Les écrans existants peuvent l'adopter
// progressivement sans être réécrits : il suffit de remplacer les valeurs en
// dur par les jetons ci-dessous.
// ============================================================================

enum DS {

    // MARK: Palette

    /// Fond profond (bleu nuit) — remplace le noir plat.
    static let fond = Color(red: 0.031, green: 0.047, blue: 0.090)
    /// Fond secondaire (cartes, panneaux).
    static let fondCarte = Color(red: 0.071, green: 0.098, blue: 0.165)
    /// Fond surélevé (élément sélectionné, survol).
    static let fondSurvol = Color(red: 0.118, green: 0.157, blue: 0.247)
    /// Accent principal (bleu électrique).
    static let accent = Color(red: 0.239, green: 0.518, blue: 0.988)
    /// Accent secondaire (cyan).
    static let accentClair = Color(red: 0.376, green: 0.792, blue: 0.976)
    /// Texte principal.
    static let texte = Color.white
    /// Texte secondaire.
    static let texteDoux = Color(red: 0.690, green: 0.753, blue: 0.871)
    /// Texte tertiaire / désactivé.
    static let texteFaible = Color(red: 0.435, green: 0.494, blue: 0.612)
    /// Succès (en direct, connecté).
    static let succes = Color(red: 0.204, green: 0.827, blue: 0.600)
    /// Alerte.
    static let alerte = Color(red: 0.973, green: 0.443, blue: 0.443)

    // MARK: Dégradés

    /// Dégradé de fond de l'application.
    static let degradeFond = LinearGradient(
        colors: [Color(red: 0.043, green: 0.067, blue: 0.125), fond],
        startPoint: .topLeading, endPoint: .bottomTrailing
    )

    /// Dégradé d'accent (boutons, barre de progression, focus).
    static let degradeAccent = LinearGradient(
        colors: [accent, accentClair],
        startPoint: .leading, endPoint: .trailing
    )

    // MARK: Rayons et espacements

    static let rayonS: CGFloat = 10
    static let rayonM: CGFloat = 16
    static let rayonL: CGFloat = 24
    static let rayonXL: CGFloat = 32

    static let espaceXS: CGFloat = 8
    static let espaceS: CGFloat = 14
    static let espaceM: CGFloat = 22
    static let espaceL: CGFloat = 36
    static let espaceXL: CGFloat = 56

    // MARK: Typographie (échelle tvOS : lisible à 3 mètres)

    static func titre(_ taille: CGFloat = 52) -> Font { .system(size: taille, weight: .bold, design: .rounded) }
    static func sousTitre(_ taille: CGFloat = 30) -> Font { .system(size: taille, weight: .semibold, design: .rounded) }
    static func corps(_ taille: CGFloat = 24) -> Font { .system(size: taille, weight: .regular) }
    static func legende(_ taille: CGFloat = 19) -> Font { .system(size: taille, weight: .medium) }
    static func chiffre(_ taille: CGFloat = 28) -> Font { .system(size: taille, weight: .bold, design: .rounded).monospacedDigit() }
}

// MARK: - Composants de base

/// Carte sombre translucide avec liseré lumineux au focus.
struct DSCarte: ViewModifier {
    var rayon: CGFloat = DS.rayonM
    var survol: Bool = false

    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: rayon, style: .continuous)
                    .fill(survol ? DS.fondSurvol : DS.fondCarte)
            )
            .overlay(
                RoundedRectangle(cornerRadius: rayon, style: .continuous)
                    .strokeBorder(survol ? DS.accent : Color.white.opacity(0.06), lineWidth: survol ? 3 : 1)
            )
            .shadow(color: .black.opacity(survol ? 0.45 : 0.25), radius: survol ? 24 : 10, x: 0, y: survol ? 10 : 4)
    }
}

/// Bouton principal en dégradé d'accent.
struct DSBoutonPrincipal: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(DS.sousTitre(26))
            .foregroundColor(.white)
            .padding(.horizontal, DS.espaceL)
            .padding(.vertical, DS.espaceS)
            .background(
                RoundedRectangle(cornerRadius: DS.rayonM, style: .continuous)
                    .fill(DS.degradeAccent)
            )
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

/// Bouton secondaire discret.
struct DSBoutonSecondaire: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(DS.corps(24))
            .foregroundColor(DS.texteDoux)
            .padding(.horizontal, DS.espaceM)
            .padding(.vertical, DS.espaceS)
            .background(
                RoundedRectangle(cornerRadius: DS.rayonM, style: .continuous)
                    .fill(Color.white.opacity(configuration.isPressed ? 0.16 : 0.08))
            )
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

/// Pastille « EN DIRECT ».
struct DSPastilleDirect: View {
    var body: some View {
        HStack(spacing: 8) {
            Circle().fill(DS.alerte).frame(width: 10, height: 10)
            Text("DIRECT")
                .font(DS.legende(17))
                .foregroundColor(.white)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 7)
        .background(Capsule().fill(Color.black.opacity(0.55)))
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.12), lineWidth: 1))
    }
}

extension View {
    /// Applique le style de carte.
    func dsCarte(rayon: CGFloat = DS.rayonM, survol: Bool = false) -> some View {
        modifier(DSCarte(rayon: rayon, survol: survol))
    }

    /// Fond de l'application (dégradé bleu nuit).
    func dsFond() -> some View {
        background(DS.degradeFond.ignoresSafeArea())
    }
}
