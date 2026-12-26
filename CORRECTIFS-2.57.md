# 2.57 — COUPURES AU CHANGEMENT DE CHAÎNE + CARREAUX SUR L'IMAGE

Deux symptômes signalés sur StbEmuTV en direct :
1. beaucoup de coupures, surtout au changement de chaîne ;
2. image qui se casse en carreaux (macro-blocs) en direct.

## 1. Coupures au changement de chaîne

### 1.1 La boucle de relance coupait le flux en train de s'ouvrir
`PlayerView.swift`, `tenterRelance()` : le flux était relancé dès que
`dernierOuverture` avait plus de **0,9 s**. Or une chaîne en direct met
1,5 à 3 s à afficher sa première image (résolution du lien, connexion,
tampon). Résultat : `engine.open()` était rappelé toutes les secondes,
`player.stop()` tuait l'ouverture en cours, et une chaîne lente ne
démarrait **jamais** — elle redémarrait en boucle (coupures à répétition,
rond de chargement permanent).

- Délai avant la première relance : **4 s** (3 s pour les suivantes).
- Le rond de chargement n'apparaît toujours qu'après 2 s sans image.
- Une relance n'est plus déclenchée pendant que la chaîne s'ouvre.

### 1.2 Le cache réseau montait à 1 200 ms à cause du zap lui-même
`Lecteur.swift` + `HaizerVLC.noteBuffering()` : chaque `open()` met
`isBuffering = true`, et l'écran comptait ça comme une « mise en tampon »
(incident). Trois zaps en 30 s faisaient donc passer le cache de 500 à
**1 200 ms** (et l'écrivait dans UserDefaults) : +0,7 s d'attente à chaque
chaîne suivante, ce qui aggravait 1.1.

- Seules les vraies remises en tampon comptent, **après la première
  image** (`vlc.started == true`).
- Montée par paliers de 150 ms, **plafond 800 ms** (au lieu de 1 200).
- Plus d'écriture dans `UserDefaults` (la clé n'était lue nulle part).

### 1.3 Une chaîne gelée en cours de lecture n'était jamais relancée
`HaizerVLC.stalls` (position figée > 6 s alors que VLC se croit en lecture)
était calculé mais **personne ne l'écoutait** dans StbEmuTV.

- `Lecteur` relaie `stalls` (`@Published var stalls`).
- `tenterRelance()` relance immédiatement la chaîne quand `stalls`
  augmente (garde-fou : `position > 1`, pour ne pas relancer un flux dont
  VLC n'expose pas de position).

## 2. Carreaux sur l'image (macro-blocs)

Le moteur transplanté dans StbEmuTV était la copie de `HAIZERIPTV2`, qui
n'a **pas** les correctifs « carreaux » ajoutés au moteur de MySTB en 2.56.
`HaizerVLC.open()` :

```swift
media.addOption(":avcodec-hw=any")
media.addOption(":avcodec-skip-frames=0")
media.addOption(":avcodec-skip-loopfilter=0")
media.addOption(":no-video-title-show")
```

- décodage matériel explicite, aucune image sautée, filtre de boucle
  toujours appliqué : un décodage dégradé rend l'image mosaïque dans les
  zones qui bougent ;
- pas de titre de flux affiché par-dessus l'image au démarrage.

## 3. Nettoyage

`StbEmuTV/VLCEngine.swift` (ancien moteur à deux lecteurs, avec ses filtres
`brightness` / `contrast` / `saturation` et son tampon de 800 ms) était
**encore compilé** alors que plus rien ne l'utilisait (le 2.56 le disait
supprimé). Déplacé hors des sources : `_archive/VLCEngine.ancien.swift.txt`.
Ses filtres d'image ne s'appliquaient donc plus depuis longtemps, mais le
fichier pouvait laisser croire le contraire.

## Réglages sans effet sur le direct (normal)

`MODE IMAGE`, `TAMPON ANTI-FREEZE` et `DÉCODAGE MATÉRIEL` ne pilotent pas
libVLC : le moteur n'applique aucun traitement d'image (c'est ce qui donne
l'image la plus propre). `FORMAT D'IMAGE` reste actif sur les flux AVPlayer
(HLS / MP4).

## À vérifier sur l'Apple TV

- Zapping : première image en 1–3 s, plus de relances en boucle.
- Chaîne qui gèle : reprise automatique au bout de ~7 s.
- Direct : plus de carreaux dans les scènes rapides.
