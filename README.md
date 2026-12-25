# StbEmuTV (tvOS)

Projet tvOS autonome (SwiftUI) reproduisant l'interface de StbEmuTV Pro 4.4.2 :
accueil avec listes de catégories et tuiles INFO · TV · VOD · SERIES, grille VOD avec panneau détail,
écran TV (catégories, chaînes, EPG), épisodes de séries, lecteur AVPlayer, profils Stalker et réglages.

## Compilation

Le dépôt se compile via le workflow GitHub Actions `build-ipa.yml` (XcodeGen : `xcodegen generate`
puis `xcodebuild -sdk appletvos`).

- `project.yml` : cible `StbEmuTV` (tvOS 15.0), identifiant `com.scane.stbemutv`
- `StbEmuTV/` : sources SwiftUI + ressources (images, police, démo vidéo)
- Mode Démo intégré (catalogue local) ; un vrai portail Stalker peut être ajouté via `StalkerClient` (portal.php).
