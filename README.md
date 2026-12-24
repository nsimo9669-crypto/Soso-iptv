# StbEmuTV Pro - Application iOS de lecture TV

## Description

Application iOS complète de lecture TV, Radio et VOD avec support pour :
- **Stalker MAG** (portail STB-EMU)
- **Xtream Codes** (API player_api.php)
- **Playlists M3U** (URL distante ou fichier uploadé)
- **Google Cast** et **AirPlay**
- **Télécommande Apple TV** avec boutons colorés (rouge, vert, jaune, bleu)

## Fonctionnalités

### Sources de contenu
- ✅ Stalker MAG (portal.php)
- ✅ Xtream Codes (player_api.php)
- ✅ M3U URL (lecture depuis une URL distante)
- ✅ M3U Upload (lecture depuis un fichier local)
- ✅ Catch-up TV
- ✅ Guide EPG (Electronic Program Guide)

### Lecteurs
- 📺 TV en direct (Live TV)
- 🎬 VOD (Films et séries)
- 📻 Radio
- 📡 Cast / AirPlay

### Télécommande Apple TV
- 🔴 Rouge : Favoris / Actions rapides
- 🟢 Vert : Connexion / Lecture
- 🟡 Jaune : Guide EPG / Info
- 🔵 Bleu : Paramètres / Navigation

## Installation

### Prérequis
- Xcode 15.0 ou supérieur
- iOS 15.0 ou supérieur
- Framework MobileVLCKit (à ajouter manuellement)

### Étapes d'installation

1. **Ouvrir le projet**
   ```bash
   open StbEmuTV/StbEmuTV.xcodeproj
   ```

2. **Ajouter MobileVLCKit**
   - Télécharger MobileVLCKit depuis : https://github.com/videolan/MobileVLCKit
   - Drag & drop dans le projet Xcode
   - Cocher "Copy items if needed"

3. **Configurer les frameworks**
   - Ajouter dans "General" > "Frameworks, Libraries, and Embedded Content" :
     - AVFoundation.framework
     - MediaPlayer.framework
     - MobileVLCKit.framework
     - CoreBluetooth.framework
     - CoreData.framework

4. **Configurer les permissions**
   - Dans "Info.plist" :
     - NSBluetoothAlwaysUsageDescription
     - NSLocalNetworkUsageDescription
     - NSMicrophoneUsageDescription

5. **Build et Run**
   - Sélectionner un target (iPhone ou iPad)
   - Build (⌘B)
   - Run (⌘R)

## Configuration des sources

### Stalker MAG
1. Ouvrir l'application
2. Appuyer sur "Connecter" (bouton vert)
3. Entrer l'URL du portail (ex: http://192.168.1.100:8080)
4. Entrer le nom d'utilisateur et le mot de passe
5. Appuyer sur "Tester" (bouton jaune) pour vérifier la connexion

### Xtream Codes
1. Appuyer sur "Connecter" (bouton vert)
2. Entrer l'URL de l'API (ex: http://server.com:8080)
3. Entrer le nom d'utilisateur et le mot de passe
4. Appuyer sur "Tester" pour vérifier

### Playlist M3U
1. Aller dans "Paramètres" > "Playlist M3U"
2. Option 1 : Entrer l'URL d'une playlist M3U distante
3. Option 2 : Appuyer sur "📁 Upload fichier M3U" pour sélectionner un fichier local
4. Appuyer sur "Charger" (bouton vert)

## Utilisation

### Navigation
- **Menu latéral** : Glisser depuis la gauche
- **Boutons colorés** : Utiliser la télécommande Apple TV
  - 🔴 Rouge : Actions rapides (favoris, etc.)
  - 🟢 Vert : Connexion / Lecture
  - 🟡 Jaune : Guide EPG / Info
  - 🔵 Bleu : Paramètres / Navigation

### Lecteur TV
- **Play/Pause** : Bouton sélection (centre)
- **Volume** : Boutons volume de la télécommande
- **Chaînes** : Navigation avec flèches
- **EPG** : Bouton jaune

### Cast / AirPlay
- Aller dans "Paramètres" > "Cast / AirPlay"
- Sélectionner l'appareil cible
- Appuyer sur l'icône Cast dans le lecteur

## Structure du projet

```
StbEmuTV/
├── StbEmuTV.xcodeproj/
│   └── project.pbxproj
└── StbEmuTV/
    ├── AppDelegate.swift              # Point d'entrée de l'app
    ├── Info.plist                     # Configuration de l'app
    ├── LaunchScreen.storyboard        # Écran de lancement
    ├── Models/
    │   ├── MediaProfile.swift        # Modèle de profil de source
    │   ├── Channel.swift             # Modèle de chaîne
    │   └── EPGProgram.swift          # Modèle de programme EPG
    ├── Services/
    │   ├── XtreamService.swift       # Client Xtream Codes
    │   ├── StalkerService.swift      # Client Stalker MAG
    │   ├── M3UService.swift          # Service M3U (URL + upload)
    │   └── RemoteControlHandler.swift# Gestion télécommande Apple TV
    ├── Player/
    │   └── PlayerService.swift       # Service de lecture vidéo
    ├── Extensions/
    │   └── Extensions.swift          # Extensions utilitaires
    └── Controllers/
        ├── MainMenuViewController.swift    # Écran principal
        ├── LoginViewController.swift       # Connexion aux sources
        ├── TVPlayerViewController.swift    # Lecteur TV
        ├── VideoPlayerViewController.swift # Lecteur VOD
        ├── RadioPlayerViewController.swift # Lecteur radio
        ├── EPGViewController.swift         # Guide des programmes
        ├── SideMenuViewController.swift    # Menu latéral
        ├── SettingsViewController.swift    # Paramètres
        ├── AboutViewController.swift       # À propos
        └── M3USettingsViewController.swift # Paramètres M3U (URL + upload)
```

## Dépendances

- **MobileVLCKit** : Lecteur vidéo (https://github.com/videolan/MobileVLCKit)
- **AVFoundation** : Lecture audio/vidéo native
- **MediaPlayer** : Contrôles media
- **CoreBluetooth** : Support Bluetooth (Apple TV Remote)
- **Combine** : Programmation réactive (iOS 13+)

## Licences

- Code source : MIT License
- MobileVLCKit : LGPL-2.1 (https://github.com/videolan/MobileVLCKit)

## Changelog

### v4.4.2
- Ajout support Xtream Codes
- Ajout support M3U (URL + upload fichier)
- Support télécommande Apple TV avec boutons colorés
- Catch-up TV
- Guide EPG
- Cast / AirPlay

### v4.4.0
- Support Stalker MAG
- Lecteur TV en direct
- Lecteur VOD
- Lecteur radio

## Credits

- MobileVLCKit : VideoLAN (https://www.videolan.org/)
- Apple Inc. : iOS SDK, UIKit, AVFoundation
