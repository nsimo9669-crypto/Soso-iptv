# StbEmuTV — Intégration XTREAM + M3U

Projet complet d'extension **XTREAM** et import de playlist **M3U** pour StbEmuTV-Pro 4.4.2.
Généré pour intégration dans le projet Xcode source de StbEmuTV.

---

## 1. Ce que contient ce dossier

```
StbEmuTV-XTREAM/
├── README.md                 ← ce fichier
├── Info.plist                ← Info.plist augmenté (clés XTREAM + scheme m3u)
├── Sources/
│   ├── XTREAM/
│   │   ├── XTREAMModels.swift      Modèles (compte, canal, VOD, série, EPG)
│   │   ├── XTREAMClient.swift      Client API portal (get_user_info, live, vod, series, epg, m3u)
│   │   ├── M3UParser.swift         Parseur playlist M3U / M3U+ / #EXTM3U
│   │   ├── ChannelBridge.swift     Mapping M3U/XTREAM -> modèle interne
│   │   ├── XTREAMProfile.swift     Gestion du profil + credentials embarqués
│   │   └── ProfileManager.swift    Persistance sécurisée (Keychain + UserDefaults)
│   ├── UI/
│   │   ├── XTREAMLoginViewController.swift  Écran de connexion (portal/identifiants)
│   │   ├── ChannelListViewController.swift  Grille/liste de chaînes, VOD, séries
│   │   └── M3UImportViewController.swift    Import d'une playlist M3U (URL ou fichier)
│   └── AppDelegate+XTREAM.swift    Deep-link stbemu:// + xtream:// + m3u, auto-chargement
└── BuildScripts/
    ├── inject_xtream.sh            Génère le plist de profil embarqué
    └── repackage_ipa.sh            Re-sign et re-emballe en .ipa (sideloading)
```

## 2. Credentials XTREAM (embarqués)

```
PORTAL : http://dhplus21.vip:80
USER   : mo.emad777
PASS   : 487152444
EXP    : 08/06/2027  (TZ Africa/Cairo)
M3U    : http://dhplus21.vip:80/get.php?username=mo.emad777&password=487152444&type=m3u_plus
```

Ces valeurs sont dans `Sources/XTREAM/XTREAMProfile.swift`. L'app tente un
auto-connect à chaque lancement si un profil est marqué *auto-login*.

## 3. Intégration dans le projet Xcode (chemin source)

Prérequis : **le projet source Xcode original de StbEmuTV** (`.xcodeproj`).
Un IPA ne contient pas le code source Swift, seulement le binaire compilé :
c'est la raison pour laquelle cette extension se compile dans le projet source,
et non à partir de l'IPA seul.

1. Ouvrir le projet Xcode original de StbEmuTV.
2. **Glisser** le dossier `Sources/` (XTREAM + UI + AppDelegate+XTREAM) dans la cible, cocher *Copy items if needed* et *Add to target : StbEmuTV*.
3. **Remplacer** l'`Info.plist` de la cible par celui fourni (`Info.plist`) — il reprend le contenu d'origine et y ajoute :
   - le dictionnaire `XTREAMConfiguration`,
   - le URL scheme `xtream` (deep-link),
   - l'handler `m3u` / `m3u_plus`.
4. Dans `AppDelegate.swift`, ajouter (le fichier `AppDelegate+XTREAM.swift` le fait via une extension + une ligne à appeler) :
   ```swift
   // dans application(_:didFinishLaunchingWithOptions:)
   XTREAMProfile.shared.bootstrapIfNeeded()
   ```
5. Brancher l'UI : instancier `XTREAMLoginViewController` depuis l'écran de réglages,
   ou laisser l'auto-login remplir `ChannelListViewController`.
6. Le flux de lecture utilise **le player existant de l'app** (FFmpeg / MobileVLCKit) :
   `ChannelBridge.playableStreamURL(for:)` retourne l'URL TS/HLS à passer au décodeur.

## 4. Chemin sideloading (sans le projet source)

Si tu n'as que l'IPA et pas le projet source : tu **ne peux pas** recompiler le binaire
principal depuis l'IPA (Mach-O compilé, pas de Swift source). Ce qui est faisable sans
le source c'est de :
- prendre l'app extraite `Payload/StalkerTV.app`,
- remplacer son `Info.plist` par celui fourni,
- re-signer avec ta chaîne de certification,
- re-emballer en `.ipa`.

Mais la *fonctionnalité* XTREAM (fetch M3U, rendu des chaînes) exige que le code Swift
soit compilé DANS le binaire principal → donc **le projet source est requis** pour la
partie logicielle. Le re-signing (BuildScripts) sert seulement à distribuer une fois le
binaire recompilé prêt.

```
./BuildScripts/repackage_ipa.sh /chemin/StbEmuTV.app
# -> StbEmuTV-XTREAM.ipa
```

## 5. Surface API XTREAM utilisée (implémentée dans XTREAMClient)

| Ressource        | Endpoint                                                        |
|------------------|-----------------------------------------------------------------|
| Compte           | `portal_api.php?username=U&password=P&action=get_user_info`     |
| Chaînes live     | `player_api.php?username=U&password=P&action=get_live_channels` |
| Catalog VOD      | `player_api.php?username=U&password=P&action=get_vod_catalog`   |
| Séries           | `player_api.php?username=U&password=P&action=get_series`        |
| EPG              | `portal_api.php?username=U&password=P&action=get_short_epg`     |
| M3U+             | `get.php?username=U&password=P&type=m3u_plus`                   |
| Stream live      | `live/U/P/<id>.ts`  (ou `.m3u8` / `.mp4`)                       |
| Stream VOD       | `vod/U/P/<id>/<id2>.<ext>`                                     |

## 6. Notes

- `NSAllowsArbitraryLoads` = true est déjà actif (chargement HTTP non-https du portal).
- `stbemu://` scheme d'origine conservé. Nouveau scheme `xtream://` + import `m3u`.
- Les credentials sont embarqués pour un usage immédiat ; `ProfileManager` permet
  l'ajout de profils multiples depuis l'UI (clé Keychain pour le mot de passe).
- Respecte les licences de l'app d'origine (FFmpeg LGPL, Firebase, Apache 2.0 — cf. ack.txt).

_Généré par Abyss — 2026-12-24._
