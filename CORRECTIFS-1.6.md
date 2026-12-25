# Correctifs — StbEmuTV 1.6 (build 11)

## 1. Compilation (erreur du run 51829232332)
`EpisodesView.swift` utilisait `$0.number` sur un tuple `(season, episode)` qui n'a pas de champ
`number` — d'où l'erreur `type '(_, _) -> Bool' cannot conform to 'SortComparator'`.
L'écran des épisodes a été réécrit proprement (aucun tri sur un champ inexistant).

## 2. VOD — curseur du dialogue de reprise
Le dialogue « Reprendre la lecture ? » n'affichait aucun curseur entre **REPRENDRE À …** et
**DEPUIS LE DÉBUT** (boutons sans effet de focus).
- Le choix est maintenant piloté par la navigation de l'app (◀ ▶ puis OK) : il ne peut plus rester bloqué.
- Le bouton choisi est **blanc, liseré doré épais, légèrement agrandi** ; l'autre reste bleu foncé.
- Une ligne d'aide s'affiche sous les boutons : « ◀ ▶ pour choisir · OK pour valider ».

## 3. Séries — fin de la « vadrouille » de la sélection
L'ancien écran découpait les saisons par blocs de 4 et calculait un indice faux
(`saison × 4 + épisode`), d'où un curseur qui sautait n'importe où.
- Liste unique et stable : saisons dans l'ordre, puis épisodes dans l'ordre.
- ▲ ▼ déplacent d'un épisode (accélération en maintenant), ◀ ▶ passent à la saison
  précédente / suivante (saut direct en tête de saison).
- Fenêtre glissante de 5 lignes centrée sur la sélection : le curseur reste toujours visible.
- En-tête de saison « SAISON N — X épisodes », badge « S1 E3 » par épisode.
- Chaque épisode entamé affiche **« ▶ Repris à 12:34 »** et une barre de progression dorée.
- Pied de page : « 12 / 48 ÉPISODES S2 E4 · ▲▼ Choisir ◀ ▶ Saison OK Lire ».

## 4. Veille / économiseur d'écran de l'Apple TV
`UIApplication.isIdleTimerDisabled` est ignoré par tvOS : la veille reprenait toujours le dessus.
- Nouveau module `Veille.swift` : lecture en boucle d'une vidéo minuscule, noire et muette
  (`veille.mp4`, 5 Ko) dans un lecteur invisible, ce qui bloque réellement l'économiseur.
- Activé à l'ouverture de l'app et au retour au premier plan, arrêté en arrière-plan.
- Filet de sécurité : la boucle est relancée toutes les 10 s si elle s'est mise en pause.
- L'ancien `isIdleTimerDisabled` (inopérant sur tvOS) a été retiré.

## 5. Reprise de lecture rendue visible
- La position est enregistrée en continu (et quand on met en pause), plus seulement en lecture.
- Un film / épisode terminé (≥ 97 % de la durée) efface sa position de reprise.
- La carte des reprises est publiée : les écrans se mettent à jour immédiatement.
- VOD : barre dorée sur l'affiche d'un film commencé + ligne « ▶ Reprendre à … » dans la fiche.
- Séries : reprise et barre de progression sur chaque épisode (voir §3).
- Le menu du lecteur garde l'option « REPRENDRE » pour sauter à la position enregistrée.

## Fichiers modifiés
- `StbEmuTV/EpisodesView.swift` (réécrit)
- `StbEmuTV/PlayerView.swift`
- `StbEmuTV/Veille.swift` (nouveau)
- `StbEmuTV/Resources/veille.mp4` (nouveau)
- `StbEmuTV/Lecteur.swift`
- `StbEmuTV/StbEmuTVApp.swift`
- `StbEmuTV/AppModel.swift`
- `StbEmuTV/Components.swift`
- `StbEmuTV/GridView.swift`
- `project.yml` (version 1.6, build 11)
