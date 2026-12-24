# MySTB — Intégration XTREAM + M3U (fork de StbEmuTV Pro 4.4.2)

Projet d'extension **XTREAM Codes** + import de playlist **M3U** basé sur l'architecture
de StbEmuTV-Pro 4.4.2 (com.yashal.stalkertvapp).

> **Nouvelle identité : `MySTB` — Bundle ID `com.mystb.tv`**
> Distinct de StbEmuTV Pro (`com.yashal.stalkertvapp`). **Aucun écrasement** :
> les deux apps coexistent sur iPhone, iPad ET Apple TV, chacune avec ses
> conteneurs de données (UserDefaults / Keychain / Library) séparés.

---

## 1. Ce que contient ce dossier

```
StbEmuTV-XTREAM/
├── README.md                     ← ce fichier
├── Info.plist                    ← Info.plist de la cible : MySTB + com.mystb.tv + XTREAM
├── Sources/
│   ├── XTREAM/
│   │   ├── XTREAMModels.swift      Modèles (compte, canal live, VOD, série, EPG, M3U, profil)
│   │   ├── XTREAMClient.swift      Client API du portail XTREAM (get_user_info, live,
│   │   │                            vod, series, epg, get.php m3u_plus, URLs de stream)
│   │   ├── M3UParser.swift         Parseur playlist M3U / M3U+ / #EXTM3U
│   │   ├── ChannelBridge.swift     Mapping M3U/XTREAM -> URL décodeur + regroupement
│   │   ├── XTREAMProfile.swift     Profil embarqué (credentials du compte XTREAM HIT)
│   │   │                            + auto-login au lancement
│   │   └── ProfileManager.swift    Multi-profils, mot de passe en Keychain
│   │                                (espace com.mystb.tv, isolé de StbEmuTV Pro)
│   ├── UI/
│   │   ├── XTREAMLoginViewController.swift  Écran de connexion (portail/identifiants)
│   │   ├── ChannelListViewController.swift  Liste groupée de chaînes/VOD, tap -> lecture
│   │   └── M3UImportViewController.swift    Import M3U (URL collée ou fichier .m3u8)
│   ├── AppDelegate+XTREAM.swift    Bootstrap + deep-links (mystb://, xtream://, stbemu://)
│   └── Tests/XTREAMEndToEndTests.swift
└── BuildScripts/
    ├── inject_xtream.sh            Génère le plist de profil embarqué
    └── repackage_ipa.sh            Force bundle ID com.mystb.tv + re-sign + .ipa
```

## 2. Credentials XTREAM (embarqués)

```
PORTAL : http://dhplus21.vip:80
USER   : mo.emad777
PASS   : 487152444
EXP    : 08/06/2027  (TZ Africa/Cairo)
M3U    : http://dhplus21.vip:80/get.php?username=mo.emad777&password=487152444&type=m3u_plus
```

Valeurs codées dans `Sources/XTREAM/XTREAMProfile.swift` et `Info.plist`
(clé `XTREAMConfiguration`). L'app **auto-connecte** à chaque lancement si
`AutoLogin` = true (mode idéal Apple TV : aucun clavier requis).

## 3. Intégration dans le projet Xcode (chemin source)

Prérequis : **le projet source Xcode de StbEmuTV** (`.xcodeproj`). Un IPA ne
contient pas le code source Swift, seulement le binaire : cette extension se
compile dans le projet source.

1. Ouvrir le projet Xcode original de StbEmuTV.
2. **Créer une nouvelle cible ou changer l'identité de la cible existante** :
   - `PRODUCT_NAME` / `CFBundleName` : **MySTB**
   - `PRODUCT_BUNDLE_IDENTIFIER` : **com.mystb.tv**  ← la clé anti-écrasement
   - Un **nouveau provisioning profile** pour `com.mystb.tv` (même équipe).
3. Glisser le dossier `Sources/` dans la cible (cocher *Add to target*).
4. Remplacer l'`Info.plist` de la cible par celui fourni — il porte
   `CFBundleIdentifier = com.mystb.tv`, `CFBundleDisplayName = MySTB`,
   la configuration XTREAM, les deep-links `mystb://` + `xtream://` et
   l'import de fichiers `.m3u/.m3u8`. Le schéma `stbemu://` d'origine
   est conservé dans `LSApplicationQueriesSchemes` mais ne pointe plus
   cette app, pour ne pas interférer avec StbEmuTV Pro.
5. Dans `AppDelegate.swift` :
   ```swift
   // application(_:didFinishLaunchingWithOptions:)
   XTREAMProfileStore.shared.bootstrapIfNeeded()
   ```
   Et pour les deep-links (iOS 14+) :
   ```swift
   func application(_ app: UIApplication, open url: URL) -> Bool {
       return XTREAMBootstrap.handleOpen(url) != nil
   }
   ```
6. L'interface **reprend exactement l'UI de StbEmuTV Pro** (storyboard Main,
   liste de chaînes groupée, player FFmpeg/MobileVLCKit existant) : la couche
   fournie ici ne remplace rien — elle alimente le même player avec des
   URLs XTREAM/M3U via `ChannelBridge.playableStreamURL(for:)`.

## 4. La voir sur Apple TV — point critique

Une app **iOS/iPadOS ne s'affiche jamais dans l'app store de tvOS** :
les deux plateformes ont des magasins distincts. Pour voir MySTB sur la
télé, il faut :

- **Compiler aussi un target tvOS** dans Xcode (même code : la couche XTREAM
  est 100% portable iOS/tvOS, `UIKit` → `tvOS UIKit` identique) :
  - Product → Destination → *Apple TV*
  - `PRODUCT_BUNDLE_IDENTIFIER` = **com.mystb.tv** (idem, tvOS a son propre
    espace, donc toujours aucun conflit avec StbEmuTV Pro).
  - Signer avec **"Apple Distribution"** + profil tvOS.
- Installer le **build Apple TV** sur la TV via Finder (onglet Apple TV) ou
  Xcode (device = ta TV en mode développeur).
- L'app apparaîtra alors **à côté de** StbEmuTV Pro sur la télé, sous le
  nom **MySTB**, avec son propre icône/space de données.
- Le mode **auto-login embarqué** est crucial ici : pas de clavier sur la
  télécommande → la connexion s'opère seule, `ChannelListViewController`
  s'affiche directement sur la grille de chaînes.

> Le script `repackage_ipa.sh` gère les deux cas : iOS (`iPhone
> Distribution`) et tvOS (`Apple Distribution`), via la variable `CERT_NAME`.

## 5. Surface API XTREAM utilisée (implémentée dans XTREAMClient)

| Ressource        | Endpoint                                                        |
|------------------|-----------------------------------------------------------------|
| Compte           | `player_api.php?username=U&password=P&action=get_user_info`     |
| Chaînes live     | `player_api.php?...&action=get_live_channels`                   |
| Catégories live  | `player_api.php?...&action=get_live_categories`                 |
| Catalog VOD      | `player_api.php?...&action=get_vod_catalog`                     |
| Séries           | `player_api.php?...&action=get_series` / `get_series_info`      |
| EPG court        | `player_api.php?...&action=get_short_epg`                       |
| M3U+             | `get.php?username=U&password=P&type=m3u_plus`                   |
| Stream live      | `live/U/P/<id>.ts`  (ou `.m3u8` / `.mp4`)                      |
| Stream VOD       | `vod/U/P/<id>/<id>.<ext>`                                      |
| Stream série     | `series/U/P/<id>/<ep>.<ext>`                                   |

## 6. Anti-écrasement — résumé

| Élément            | StbEmuTV Pro (original) | MySTB (ce build)        |
|--------------------|-------------------------|-------------------------|
| Nom affiché        | StbEmuTV                | **MySTB**               |
| Bundle ID          | com.yashal.stalkertvapp | **com.mystb.tv**        |
| Scheme principal   | stbemu://               | **mystb://** (+ xtream://) |
| Keychain/Defaults  | com.yashal.stalkertvapp | **com.mystb.tv**        |
| Conteneur données  | séparé                  | **séparé**              |

→ Les deux apps sont installées côte à côte, sur iPhone, iPad **et** Apple TV.

## 7. Notes

- `NSAllowsArbitraryLoads` = true actif (le portal parle en HTTP non-chiffré).
- Les credentials sont embarqués pour usage immédiat ; `ProfileManager`
  (espacé `com.mystb.tv`) permet d'ajouter des profils multiples depuis l'UI.
- Respecte les licences de l'app d'origine (FFmpeg LGPL, Firebase, Apache 2.0 — cf. ack.txt).
- **Légalité** : c'est un outil de lecture de ton propre compte ; le contenu
  diffusé reste soumis au contrat de ton fournisseur de portail.

_Généré par Abyss — 2026-12-24._
