# 2.56 — MOTEUR DE HAIZER TRANSPLANTÉ DE A À Z DANS STBEMU TV

À la demande de l'utilisateur : **tout le moteur de lecture de HAIZERIPTV est
copié tel quel dans StbEmuTV**. L'interface StbEmuTV (écrans, zapette, menus,
couleurs corrigées) est conservée à l'identique.

## Ce qui a été fait

- `StbEmuTV/HaizerVLC.swift` — **nouveau fichier** : le moteur `VLCEngine` de
  `HAIZERIPTV2/Player/VLCEngine.swift` copié de A à Z (renommé `HaizerVLC`).
  Exactement la configuration de la version installée qui donnait une bonne
  image : un seul lecteur VLCMediaPlayer, tampon direct 500 ms avec montée
  automatique jusqu'à 1 200 ms, aucun filtre d'image, aucun format forcé,
  décodage matériel automatique. Seules les 2 lignes `Diagnostics` (absentes
  de StbEmuTV) ont été retirées.
- `StbEmuTV/Lecteur.swift` — réécrit : l'interface publique (celle utilisée
  par `PlayerView`, `TvView`, l'aperçu) est **inchangée**, mais la partie
  libVLC appelle désormais le moteur de Haizer. Le chemin AVPlayer (HLS/MP4 :
  4K, HDR10, Dolby Vision, Atmos) reste l'AVPlayer d'Apple, inchangé.
- `StbEmuTV/VLCEngine.swift` — **supprimé** (l'ancien moteur à deux lecteurs
  de StbEmuTV, avec ses 800 ms de tampon et ses filtres d'image, est parti).

## Correctifs conservés (tours précédents)

- Petits carreaux : réglages du moteur = ceux de Haizer (aucun traitement
  d'image ajouté).
- Zapette : anti-rebond 0,25 s (`PlayerView.swift`).
- Plein écran : session de l'aperçu libérée + pause 0,4 s (`TvView.swift`).
- Couleurs : fond non éclairci, menus en bleus profonds
  (`Components.swift`, `HomeView.swift`, `TvView.swift`).

## Réglages sans effet (normaux)

TAMPON / ANTI-FREEZE et MODE IMAGE n'agissent plus sur libVLC : Haizer
n'appliquait aucun de ces traitements — c'est exactement pour ça que son
image était meilleure sur le même serveur. Le FORMAT D'IMAGE continue de
marcher sur les flux AVPlayer.
