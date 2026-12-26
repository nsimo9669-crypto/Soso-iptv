# Correctifs 2.56 — image, zapette, plein écran, couleurs

App concernée : **StbEmuTV** (le seul dossier compilé par `project.yml` et le
workflow GitHub). Fichiers modifiés :

| Fichier | Correctif |
|---|---|
| `StbEmuTV/VLCEngine.swift` | Image en petits carreaux |
| `StbEmuTV/PlayerView.swift` | Zapette qui saute plusieurs chaînes |
| `StbEmuTV/TvView.swift` | Plein écran impossible + couleurs liste TV |
| `StbEmuTV/Components.swift` | Couleurs trop lumineuses |
| `StbEmuTV/HomeView.swift` | Couleurs menu / onglets trop lumineuses |

## 1. Image qui se casse en petits carreaux (macro-blocs)

`VLCEngine.swift` :
- Le tampon « ULTRA RAPIDE » du direct passait de 300 à **500 ms** : à 300 ms,
  les flux un peu instables recomposent l'image en mosaïque (les petits
  carreaux visibles dans les zones qui bougent). Les paliers ÉQUILIBRÉ (800)
  et ANTI-FREEZE (1800) ne changent pas.
- Décodage intégral forcé (`avcodec-skip-frames=0`, `avcodec-skip-loopfilter=0`)
  : aucune image sautée, aucun filtrage retiré — un décodage dégradé rend
  l'image granuleuse.
- Le réglage TAMPON reste disponible dans Réglages si tu veux ajuster.

## 2. Zapette instable (ça saute plusieurs chaînes d'un coup)

`PlayerView.swift` :
- Anti-rebond du zap : des flèches qui se répètent à moins de 0,25 s (appui
  qui reste enfoncé, télécommande qui répète) ne comptent plus que pour un
  zap. Avant, chaque répétition sautait une chaîne : d'où les « gros sauts »
  dans la liste en changeant de chaîne ou d'onglet.

## 3. Petit écran OK mais plein écran impossible sur certaines chaînes

`TvView.swift` :
- Cause : le portail n'accepte qu'**une seule session de lecture par compte**.
  L'aperçu du petit écran gardait sa session ouverte ; le plein écran
  demandait la sienne trop tôt, le portail refusait, et rien ne se passait.
- Correctif : quand on lance le plein écran (OK sur une chaîne ou menu
  « Regarder en plein écran »), l'aperçu est coupé puis on attend 0,4 s que
  le portail libère la session avant d'ouvrir le flux plein écran.

## 4. Couleurs du menu qui font mal aux yeux

Le fond d'écran était artificiellement éclairci, et les listes étaient en
bleu vif saturé. Tout a été assombri :
- `Components.swift` : le fond ne subit plus `saturation 1.25 / brightness
  +0.06` (c'était lui qui « éclairait » tout l'écran) ; lignes de menu bleu
  vif `2477F5/1B5FE3/1548BD` → bleu profond `143F86/0F3172/0B2554` ; tuiles
  d'outils et bordures abaissées.
- `HomeView.swift` : panneau du menu, barre latérale, lignes et onglets
  passés en bleus profonds, bordures moins lumineuses.
- `TvView.swift` : lignes de chaînes et en-tête de catégorie assombris.
- La ligne **sélectionnée reste blanche** : le curseur reste bien visible.
