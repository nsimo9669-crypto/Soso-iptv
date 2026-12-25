# StbEmuTV (tvOS)

Projet tvOS autonome (SwiftUI + XcodeGen) reproduisant l'interface de StbEmuTV Pro 4.4.2.

## Ce que contient l'application

- **Onglets** (carrousel en bas, navigation gauche/droite entre tous les onglets) :
  `LIVE` · `VOD` · `SERIE` · `SOURCES` · `RÉGLAGES`
- **LIVE** : catégories puis chaînes avec EPG (programme en cours + grille).
- **VOD** : catégories, grille d'affiches, panneau détail, vue liste, tri, favoris, recherche.
- **SERIE** : catégories, séries, saisons et épisodes.
- **SOURCES** : liste des sources + « Ajouter une source » :
  - **Stalker** (URL du portail `portal.php`, adresse MAC)
  - **Xtream Codes** (`player_api.php`, hôte + utilisateur + mot de passe)
  - **Lien M3U / playlist** (URL de la playlist)
  La source ajoutée est activée tout de suite et ses chaînes/catégories se chargent.
- **RÉGLAGES** : à propos, support, vider les favoris.
- **Icône tvOS** (BrandAssets + AppIcon) dans `StbEmuTV/Assets.xcassets`.
- Mode Démo intégré (catalogue local) par défaut.

## Compilation

Workflow GitHub Actions `build-ipa.yml` : `xcodegen generate`, `pod install` (TVVLCKit / libVLC) puis `xcodebuild -sdk appletvos`.

- `project.yml` : cible `StbEmuTV` (tvOS 17.0), identifiant `com.scane.stbemutv`, icône `BrandAssets`
- `Podfile` : TVVLCKit (libVLC) pour lire tous les flux IPTV (MPEG-TS, MKV, RTMP, en-têtes MAG)
- `StbEmuTV/` : sources SwiftUI, ressources (images, démo vidéo) et catalogue d'assets


## Nouveautés v1.3

- Lecture libVLC (TVVLCKit) pour le direct, l'aperçu et le plein écran (tous formats, en-têtes MAG).
- Navigation télécommande : flèches gauche/droite changent d'onglet directement depuis la liste ; listes fenêtrées, fluides.
- Catalogue complet en cache disque, chargé instantanément, puis actualisé en parallèle (LIVE/VOD/SERIE).
