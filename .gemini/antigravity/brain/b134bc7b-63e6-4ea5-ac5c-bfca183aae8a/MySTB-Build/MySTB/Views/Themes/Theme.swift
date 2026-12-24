//
//  Theme.swift
//  MySTB
//
//  Dark theme recréé à partir des mesures d'interface StbEmu Pro (1280×577, tvOS).
//  Palette extraite de 9 captures : fond #000000, primary #000080, accent #0040c0/#4080c0.
//  Structure : bande haute noire, sidebar gauche très foncé, grille de chaînes, lecteur bas.
//

import SwiftUI

// MARK: - Couleurs StbEmu Pro mesurées
struct StbEmuColors {
    // Fond uniforme
    static let background = Color(red: 0/255, green: 0/255, blue: 0/255)
    // Primary action / éléments sélectionnés
    static let primary = Color(red: 0/255, green: 0/255, blue: 128/255)
    // Accent secondaire (bannières, highlights)
    static let accent = Color(red: 0/255, green: 64/255, blue: 192/255)
    // Texte principal (contraste sur fond noir)
    static let textPrimary = Color.white
    // Texte secondaire / désactivé
    static let textSecondary = Color(red: 180/255, green: 180/255, blue: 180/255)
    // Barres de séparation
    static let separator = Color(red: 64/255, green: 64/255, blue: 64/255)
    // Effet de lueur / ombre subtile
    static let shadow = Color.black.opacity(0.3)
}

// MARK: - Largeurs de grille (mesurées verticalement sur 8 strips)
// 8 strips verticales → grille de chaînes avec N colonnes
// Strip 1 (x≈0.0-0.12) : sidebar / menu latéral (br ~16-26)
// Strip 2-5 (x≈0.12-0.55) : zone contenu principal (grille de chaînes)
// Strip 6-8 (x≈0.55-1.0) : zone droite / player / footer
struct StbEmuLayout {
    // Largeur sidebar en fraction de écran
    static let sidebarWidthFraction: CGFloat = 0.15
    // Largeur grille en fraction de écran (reste)
    static let gridWidthFraction: CGFloat = 0.85
    // Hauteur en-tête (top bar) en pixels approximatif (sur 577 de height)
    static let headerHeight: CGFloat = 44
    // Hauteur footer / player bar
    static let footerHeight: CGFloat = 60
}

// MARK: - Police / Typographie
struct StbEmuFonts {
    // Police principale pour noms de chaînes, EPG
    static let systemLarge = Font.system(size: 17, weight: .medium, design: .default)
    static let systemMedium = Font.system(size: 15, weight: .regular, design: .default)
    static let systemSmall = Font.system(size: 13, weight: .regular, design: .default)
}

// MARK: - Ombres et effets
struct StbEmuEffects {
    // Ombre subtile sur les cellules de grille
    static let gridCellShadow = Shadow(color: StbEmuColors.shadow, radius: 2, x: 0, y: 1)
    // Focus / sélection
    static let focusBackground = Color(red: 0/255, green: 0/255, blue: 128/255).opacity(0.15)
}

// MARK: - Barres de navigation
struct StbEmuNavigation {
    // Hauteur barre top (en-tête avec logo/title)
    static let topBarHeight: CGFloat = 50
    // Hauteur barre bottom (player / commandes)
    static let bottomBarHeight: CGFloat = 70
    // Couleur fonds barre top
    static let topBarBackground = Color.black
    // Couleur fonds barre bottom
    static let bottomBarBackground = Color.black.opacity(0.8)
}

// MARK: - Grille de cellules
struct StbEmuGrid {
    // Colonnes de grille (mesuré : 8 strips verticaux → configurables)
    // 1 colonne = largeur (1 - sidebarWidthFraction) / N
    static func columnCount(width: CGFloat) -> Int {
        // Sur Apple TV 1280 large : on vise ~6-8 colonnes selon la capture
        let available = width * (1 - StbEmuLayout.sidebarWidthFraction)
        // Heuristique : ~140px par colonne sur 1120 dispo ≈ 8 colonnes
        return max(2, Int(available / 140))
    }
    // Largeur colonne approx
    static func columnWidth(width: CGFloat, count: Int) -> CGFloat {
        let available = width * (1 - StbEmuLayout.sidebarWidthFraction)
        return available / CGFloat(count)
    }
    // Marge entre cellules
    static let cellSpacing: CGFloat = 8
}

// MARK: - Item de menu principal (LIVE, VOD, Séries)
struct StbEmuMainMenuItem {
    let title: String
    let icon: String // system name ou asset name
    let color: Color = StbEmuColors.primary
    let selectedColor: Color = StbEmuColors.accent
}

// MARK: - Exemple d'usage dans les vues
// Exemple : couleur de fond par section
// VStack {
//     Color(StbEmuColors.background)
//     // ... contenu avec StbEmuColors.primary pour texte sélectionné
// }
