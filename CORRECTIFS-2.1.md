# Correctifs et ajouts — StbEmuTV 2.1 (build 16)

## Nouveautés 2.1 — chaîne qui ne démarre pas : rond + relance chaque seconde
- Direct : plus de message « Impossible de lire ce flux » / « Chaîne indisponible ». Tant que l'image de
  la chaîne demandée n'est pas partie, le lecteur retente toutes les secondes (lien rafraîchi une fois sur
  deux) jusqu'à ce que ça marche ou que tu changes de chaîne.
- Un **rond lumineux qui tourne** (anneau dégradé bleu/cyan, ombre douce) s'affiche au centre, seulement
  après deux essais sans image ; il disparaît dès que l'image arrive et n'apparaît jamais quand la chaîne
  démarre normalement (zapping compris).
- Détection fiable du démarrage réel de la chaîne demandée (compteur de démarrages du moteur, AVPlayer et
  libVLC) : l'ancienne chaîne à l'écran pendant le zapping n'est plus prise pour un succès.
- VOD / épisodes : le message d'erreur reste affiché comme avant (inchangé).

## Correctifs 2.0 — séries (saisons/épisodes) et recherche
- Séries Stalker : le portail renvoie les saisons par `get_ordered_list` (chaque ligne = une saison, avec
  `season_id` = son numéro, `episode_id` = 0) puis les épisodes par `season_id`. L'ancien code envoyait
  l'`id` de la saison (« 113:1 ») au lieu du numéro → le portail renvoyait les saisons comme des épisodes
  (d'où 5 saisons × 5 « épisodes » nommés Season 1…5). Corrigé : numéro de saison = `season_id`, numéro
  d'épisode = `episode_id`, tri des saisons et des épisodes, identifiants uniques par épisode
  (série-saison-épisode-stream_id).
- Tous les épisodes : la pagination dédupliquait sur un `id` identique pour tous les épisodes d'une saison
  et s'arrêtait à 14 (S5 de Breaking Bad en a 16) ; la clé inclut maintenant `stream_id`/`episode_id`.
  Vérifié sur le portail : Breaking Bad = 5 saisons, 62 épisodes (7, 13, 13, 13, 16).
- Chargement : les épisodes des saisons sont demandés en parallèle (1 aller-retour par saison au lieu de
  6 en série), et les saisons/épisodes déjà chargés sont mis en cache (réouverture instantanée).
- Lecture des épisodes : les portails de type « PremiumProxy » refusent `create_link` en type `series`
  (réponse vide) mais acceptent la `cmd` de saison en type `vod`, en renvoyant le premier flux de la
  saison ; le lecteur remplace alors le numéro de flux par le `stream_id` de l'épisode dans l'URL
  (même dossier, même `play_token`). Repli conservé pour les portails classiques.
- Recherche : le curseur est maintenant visible sur les résultats de la recherche globale ET de la
  recherche par onglet : ligne blanche, liseré doré épais, texte bleu foncé, chevron ; le reste reste bleu.

## Nouveautés 1.9
- Séries : retour au système en deux étapes — d'abord la liste des **saisons** (SAISON 1, SAISON 2, …,
  avec le nombre d'épisodes et « ▶ en cours » si un épisode est commencé sur la saison), puis les
  **épisodes de la saison** choisie (ÉPISODE 1, ÉPISODE 2, … avec le nom, la durée et la reprise).
  Tous les épisodes de la saison sont listés (défilement sur toute la saison, compteur « 3 / 24 »).
  Échap revient aux saisons ; ◀ ▶ passent d'une saison à l'autre ; une série à saison unique ouvre
  directement ses épisodes.
- Accueil : anti-rebond sur les changements d'onglet en ←/→ (350 ms) : un balayage rapide du trackpad
  ne saute plus un onglet (même protection pour ◀ ▶ entre saisons des épisodes).

## Correctif 1.8
- Compilation : l'expression de l'écran « épisode suivant » (barre de décompte mélangeant Int, Double et
  CGFloat dans une vue) dépassait la limite du vérificateur de types Swift (« unable to type-check this
  expression in reasonable time »). Les calculs sont maintenant sortis de la vue, en constantes typées.

## Nouveautés 1.7

### Enchaînement automatique des épisodes
- À la fin d'un épisode, l'épisode suivant est proposé avec un décompte de 10 s
  (barre dorée, titre S2 E5). **OK** lance tout de suite, **Échap** annule et reste sur l'écran de fin.
- Le suivi de fin est fiable sur les deux moteurs : AVPlayer (notification de fin) et libVLC (état « ended »).
- La série continue dans le même lecteur (pas de retour à la liste), et la position de l'épisode terminé
  est effacée pour qu'il reparte du début la prochaine fois.

### « Continuer à regarder »
- Les films et épisodes commencés (jusqu'à 3) apparaissent **en tête de la liste VOD et SERIES** de l'accueil :
  « ▶ Stranger Things  S2 E4   reste 38:12 ».
- **OK** relance directement à la position enregistrée (sans redemander « reprendre ou début »).
- Appui long (MENU) sur la ligne : **Reprendre** ou **Retirer de la liste**.
- La liste garde jusqu'à 8 entrées (titre, affiche, saison/épisode, position, durée) et survit au redémarrage.

### Direct : chaîne précédente
- Le menu du lecteur (▲ puis OK) propose **CHAÎNE PRÉCÉDENTE** avec le nom de la chaîne regardée juste avant ;
  OK permet l'aller-retour rapide entre deux chaînes.
- Le bandeau EPG (programme en cours, progression, heure de fin, programme suivant) s'affiche toujours
  à l'ouverture du bandeau d'infos sur une chaîne.

### Recherche globale
- Nouvel écran **RECHERCHE GLOBALE** (accessible depuis le menu de gauche ET une ligne en tête de chaque onglet
  LIVE / VOD / SERIES) : un seul champ cherche à la fois les **chaînes TV, les films et les séries**.
- Résultats groupés par section avec compteur ; OK sur une chaîne lance la lecture, OK sur un film le lit,
  OK sur une série ouvre ses épisodes. Recherche portail côté Stalker (3 pages) et locale sinon.

### Affichage des épisodes comme les séries
- Les épisodes s'affichent maintenant par défaut en **grille de cartes** (4 colonnes, 3 rangées visibles,
  affiche de la série en fond, badge **S2 E4**, titre, durée, barre de reprise dorée) — comme la grille des séries.
- Bascule **grille / liste** par appui long (MENU) ; en liste on garde l'en-tête de saison et les lignes « S2 E4 ».
- En grille : ◀ ▶ déplacent d'un épisode, ▲ ▼ d'une rangée (accéléré si on maintient).
- Menu long : AFFICHER EN LISTE / EN GRILLE, SAISON PRÉCÉDENTE, SAISON SUIVANTE.
- Le pied de page indique la position (12 / 48), la saison et l'épisode courants.

## Déjà livré en 1.6 (rappel)
- Compilation : erreur `EpisodesView` (`$0.number` sur un tuple) corrigée.
- VOD reprise : curseur visible entre les deux boutons (blanc liseré doré, ◀ ▶ puis OK).
- Séries : fin de la « vadrouille » de la sélection.
- Veille Apple TV : bloquée par une boucle vidéo muette (`Veille.swift` + `veille.mp4`).
- Reprise visible : barres de progression sur les affiches, la fiche VOD et les épisodes ;
  effacement automatique à la fin d'un film.

## Fichiers modifiés en 2.1
- `StbEmuTV/PlayerView.swift` (boucle de relance 1 s, rond de chargement, pas de message d'erreur en direct)
- `StbEmuTV/VLCEngine.swift`, `StbEmuTV/Lecteur.swift` (compteur `demarrage`)
- `project.yml` (version 2.1, build 16)

## Fichiers modifiés en 2.0
- `StbEmuTV/Models.swift` (Episode.streamId/numero, CatalogItem.streamId)
- `StbEmuTV/StalkerClient.swift` (parsing saisons/épisodes, pagination, lien d'épisode, parallélisme)
- `StbEmuTV/AppModel.swift` (cache séries, streamId)
- `StbEmuTV/PlayerView.swift` (streamId à l'enchaînement)
- `StbEmuTV/GlobalSearchView.swift`, `StbEmuTV/SearchSheet.swift` (curseur visible)
- `project.yml` (version 2.0, build 15)

## Fichiers modifiés / ajoutés en 1.7
- `StbEmuTV/Models.swift` (EpisodeRef, Reprise, contexte série dans PlayItem)
- `StbEmuTV/AppModel.swift` (reprises, noteLecture, reprendre, recherche globale, rows accueil)
- `StbEmuTV/PlayerView.swift` (enchaînement auto, chaîne précédente, reprise directe, lecture suivie)
- `StbEmuTV/EpisodesView.swift` (liste des saisons puis des épisodes, appel avec saison/numéro)
- `StbEmuTV/GlobalSearchView.swift` (nouveau)
- `StbEmuTV/HomeView.swift` (lignes Continuer à regarder, Recherche globale, anti-rebond onglets)
- `StbEmuTV/Lecteur.swift`, `StbEmuTV/VLCEngine.swift` (état fin de lecture)
- `StbEmuTV/Veille.swift`, `StbEmuTV/Resources/veille.mp4` (1.6)
- `project.yml` (version 1.7, build 12)
