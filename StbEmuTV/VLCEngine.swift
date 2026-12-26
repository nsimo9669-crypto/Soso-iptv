import AVFoundation
import Combine
import SwiftUI
import UIKit

/// Prépare la session audio pour tvOS : sans elle, aucun son ne sort.
enum AudioSessionSetup {
    static func configure() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .moviePlayback, options: [])
        try? session.setActive(true)
    }
}

#if canImport(TVVLCKit)
import TVVLCKit

/// Moteur de lecture libVLC (TVVLCKit) : lit tous les flux IPTV (MPEG-TS, HLS,
/// MKV, RTMP…) avec les en-têtes MAG du portail Stalker.
///
/// Deux lecteurs alternés (méthode Haizer) : pendant un changement de chaîne,
/// la nouvelle démarre sur le lecteur qui n'est PAS affiché. L'ancienne reste
/// à l'écran et au son jusqu'à ce que la nouvelle soit vraiment prête, puis on
/// bascule d'un seul coup : plus aucune coupure ni écran noir entre deux
/// chaînes.
final class VLCEngine: NSObject, ObservableObject, VLCMediaPlayerDelegate {

    /// Une seule publication quand la première image arrive ou en cas d'échec :
    /// les compteurs de position restent hors `@Published` pour ne pas
    /// reconstruire l'écran toutes les demi-secondes.
    @Published var started = false
    @Published var failure: String? = nil
    @Published var isBuffering = false
    @Published var audioTrackName: String = ""
    @Published var subtitleName: String = "AUCUN"
    @Published var subtitleCount: Int = 0
    /// Lecture arrivée au bout (VOD / épisode) : sert à l'enchaînement auto.
    @Published var fini = false
    /// Compteur de démarrages réels du flux (chaque fois qu'une image part).
    @Published var demarrage = 0
    /// Lecteur affiché : 0 ou 1.
    @Published private(set) var affiche: Int = 0

    var isPlaying = false
    var position: Double = 0
    /// Durée estimée du film en cours (pour la barre de progression VOD).
    var duration: Double = 0

    private let joueurs: [VLCMediaPlayer] = [VLCMediaPlayer(), VLCMediaPlayer()]
    /// Lecteur qui prépare la chaîne suivante pendant un changement.
    private var enAttente: Int? = nil
    /// Relance automatique : lien frais fourni par l'application.
    var resolveFresh: (() async -> ResolvedStream?)?
    private var relanceTask: Task<Void, Never>?
    private var enRelance = false
    private var secoursEpuise = false
    private var dernierMs: Double = -1
    private var dernierProgres = Date()
    private var dernierEssai = Date()
    private var ticker: Timer?
    private var watchdog: Timer?
    private var veilleToken = UUID()
    private var audioReady = false
    private var lastURL = ""
    private var lastHeaders: [String: String] = [:]
    private var lastLive = true
    private var lastSettings = AppSettings()
    private var tracksApplied = false
    private var preferredAudio = "original"
    private var preferredSubs = "off"
    private var interruptionObserver: NSObjectProtocol?

    private var joueurActif: VLCMediaPlayer { joueurs[affiche] }

    override init() {
        super.init()
        for j in joueurs { j.delegate = self }
        AudioSessionSetup.configure()
        interruptionObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
            guard let info = note.userInfo,
                  let raw = info[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
            if type == .ended { self?.activateAudioSession(force: true) }
        }
    }

    deinit {
        ticker?.invalidate()
        watchdog?.invalidate()
        if let o = interruptionObserver { NotificationCenter.default.removeObserver(o) }
    }

    /// Active la session une fois : tvOS coupe le son sans elle, mais rappeler
    /// setActive(true) à chaque chaîne provoquait des coupures de son.
    private func activateAudioSession(force: Bool = false) {
        if audioReady && !force { return }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .moviePlayback, options: [])
            try session.setActive(true)
            audioReady = true
        } catch {}
    }

    /// Branche les deux surfaces vidéo (une par lecteur) : celle du lecteur
    /// affiché est visible, l'autre sert à préparer la chaîne suivante.
    func attacher(_ vues: [UIView]) {
        guard vues.count >= 2 else { return }
        for i in 0..<2 {
            if (joueurs[i].drawable as? UIView) !== vues[i] {
                joueurs[i].drawable = vues[i]
            }
        }
    }

    /// Réactive la session audio (retour du plein écran) pour que l'aperçu
    /// retrouve son son immédiatement.
    func reactivateAudio() {
        audioReady = false
        activateAudioSession()
    }

    /// Ouvre un flux demandé par l'application (zapping, lecture, réglage).
    func open(url: String, headers: [String: String], live: Bool, settings: AppSettings = AppSettings()) {
        annulerRelance()
        secoursEpuise = false
        preparer(url: url, headers: headers, live: live, settings: settings)
    }

    private func preparer(url: String, headers: [String: String], live: Bool, settings: AppSettings = AppSettings()) {
        let propre = StreamAddress.normalize(url) ?? url
        guard let address = URL(string: propre) else {
            failure = "Adresse de flux invalide."
            return
        }
        activateAudioSession()
        fini = false
        dernierMs = -1
        dernierProgres = Date()
        dernierEssai = Date()

        lastURL = propre
        lastHeaders = headers
        lastLive = live
        lastSettings = settings
        preferredAudio = settings.audioLanguage
        preferredSubs = settings.subtitles

        // Rien à l'écran : le flux part sur le lecteur affiché. Une chaîne est
        // déjà en cours : la nouvelle se prépare sur l'autre lecteur, caché.
        let dejaEnCours = started || joueurActif.isPlaying
        let cible = dejaEnCours ? (1 - affiche) : affiche
        if let att = enAttente, att != cible { joueurs[att].stop() }
        if !dejaEnCours {
            tracksApplied = false
            started = false
            isPlaying = false
            isBuffering = true
            failure = nil
            position = 0
            duration = 0
            audioTrackName = ""
            subtitleName = "AUCUN"
            subtitleCount = 0
        }
        enAttente = dejaEnCours ? cible : nil

        let media = VLCMedia(url: address)
        let agent = headers["User-Agent"] ?? "VLC/3.0.20 LibVLC/3.0.20"
        media.addOption(":http-user-agent=\(agent)")
        if let referer = headers["Referer"] {
            media.addOption(":http-referrer=\(referer)")
        }
        // Tampon réglable (réglages → TAMPON / ANTI-FREEZE).
        // 2.56 : le palier « fast » passait de 300 à 500 ms — à 300 ms, les
        // flux un peu instables recomposent l'image en petits carreaux
        // (macro-blocs visibles dans les zones qui bougent).
        let cache: Int
        if live {
            switch settings.buffer {
            case "fast": cache = 500
            case "antifreeze": cache = 1800
            default: cache = 800
            }
        } else {
            switch settings.buffer {
            case "fast": cache = 800
            case "antifreeze": cache = 3000
            default: cache = 1500
            }
        }
        media.addOption(":network-caching=\(cache)")
        media.addOption(":file-caching=1500")
        // 2.56 : décodage intégral — aucune image sautée, aucun filtrage de
        // boucle retiré. Un décodage dégradé rend l'image mosaïque.
        media.addOption(":avcodec-skip-frames=0")
        media.addOption(":avcodec-skip-loopfilter=0")
        media.addOption(":http-reconnect")
        media.addOption(":no-sub-autodetect-file")
        // Mode image (réglages → MODE IMAGE).
        switch settings.picture {
        case "vivid":
            media.addOption(":brightness=0.05")
            media.addOption(":contrast=1.12")
            media.addOption(":saturation=1.25")
        case "cinema":
            media.addOption(":brightness=-0.03")
            media.addOption(":contrast=1.05")
            media.addOption(":saturation=0.95")
        default:
            break
        }
        // Format d'image (réglages → FORMAT D'IMAGE).
        switch settings.aspect {
        case "16:9": media.addOption(":aspect-ratio=16:9")
        case "4:3": media.addOption(":aspect-ratio=4:3")
        case "fill": media.addOption(":aspect-ratio=16:9")
        default: break
        }
        media.addOption(settings.hardwareDecode ? ":avcodec-hw=any" : ":avcodec-hw=none")
        // Langue audio préférée (ORIGINALE = piste d'origine du flux).
        if settings.audioLanguage != "original" {
            let code = AppSettings.langCode(settings.audioLanguage)
            if !code.isEmpty { media.addOption(":audio-language=\(code)") }
        }
        if settings.subtitles != "off" {
            let code = AppSettings.langCode(settings.subtitles)
            if !code.isEmpty { media.addOption(":sub-language=\(code)") }
        }

        let joueur = joueurs[cible]
        joueur.stop()
        joueur.media = media
        joueur.play()
        startTicker()
        armerChienDeGarde(cible)
    }

    /// Bascule instantanée vers le lecteur dont le flux vient de démarrer :
    /// la nouvelle chaîne s'affiche, l'ancienne est arrêtée aussitôt.
    private func basculer(sur idx: Int) {
        guard enAttente == idx else { return }
        let ancien = affiche
        enAttente = nil
        if idx != affiche { affiche = idx }
        started = true
        demarrage += 1
        isPlaying = true
        isBuffering = false
        failure = nil
        tracksApplied = false
        dernierMs = -1
        dernierProgres = Date()
        if ancien != idx { joueurs[ancien].stop() }
        activateAudioSession()
        applyTracksOnce()
    }

    private func annulerRelance() {
        relanceTask?.cancel()
        relanceTask = nil
        enRelance = false
    }

    /// Relance sans fin : tant que la chaîne ne joue pas, on redemande un lien
    /// frais et on rouvre le flux. La nouvelle chaîne démarre sur le lecteur
    /// caché : l'image en place ne bouge pas pendant les essais.
    private func declencherRelance() {
        guard relanceTask == nil, !secoursEpuise else { return }
        enRelance = true
        let chercher = resolveFresh
        let urlBase = lastURL
        let headersBase = lastHeaders
        relanceTask = Task { [weak self] in
            var reprise = false
            // Secours automatique borné : 4 essais (lien frais puis versions
            // suivantes de la même chaîne), jamais de boucle infinie.
            for _ in 0..<4 {
                if Task.isCancelled { break }
                var url = urlBase
                var headers = headersBase
                if let chercher, let s = await chercher() {
                    url = s.url
                    headers = s.headers
                }
                if Task.isCancelled { break }
                await MainActor.run {
                    guard let self else { return }
                    self.preparer(url: url, headers: headers, live: self.lastLive, settings: self.lastSettings)
                }
                // Attente de l'image : 8 s par tentative.
                for _ in 0..<16 {
                    try? await Task.sleep(nanoseconds: 500_000_000)
                    if Task.isCancelled { break }
                    let ok = await MainActor.run { () -> Bool in
                        guard let self else { return true }
                        return self.started && self.enAttente == nil
                            && Date().timeIntervalSince(self.dernierProgres) < 2.5
                    }
                    if ok { reprise = true; break }
                }
                if reprise { break }
            }
            await MainActor.run {
                guard let self else { return }
                self.enRelance = false
                self.relanceTask = nil
                if !reprise && !Task.isCancelled {
                    self.secoursEpuise = true
                    self.enAttente = nil
                    self.started = false
                    self.isPlaying = false
                    self.isBuffering = false
                    self.failure = "Chaîne indisponible pour le moment."
                }
            }
        }
    }

    /// La chaîne demandée n'a pas pu démarrer : on la montre avec son message
    /// d'erreur (comportement d'avant : impossible de lire ce flux).
    private func echecBascule(_ idx: Int) {
        guard enAttente == idx else { return }
        enAttente = nil
        if enRelance {
            // Essai de relance raté : on garde l'image en place, aucun message,
            // la boucle de relance enchaîne les tentatives.
            if idx != affiche { joueurs[idx].stop() }
            if !started { isBuffering = true }
            return
        }
        let ancien = affiche
        if idx != affiche { affiche = idx }
        if ancien != idx { joueurs[ancien].stop() }
        started = false
        isPlaying = false
        isBuffering = false
        failure = "libVLC n'a pas pu ouvrir ce flux."
        position = 0
        duration = 0
        audioTrackName = ""
        subtitleName = "AUCUN"
        subtitleCount = 0
    }

    /// Relance le même flux avec d'autres réglages (changement de format
    /// d'image depuis le menu du lecteur).
    func reopen(settings: AppSettings) {
        guard !lastURL.isEmpty else { return }
        open(url: lastURL, headers: lastHeaders, live: lastLive, settings: settings)
    }

    func stop() {
        watchdog?.invalidate(); watchdog = nil
        // Le minuteur de contrôle doit s'arrêter aussi : sinon il continuait à
        // interroger libVLC toutes les 0,5 s après la fermeture (source de
        // plantages aléatoires quand la vue du lecteur n'existe plus).
        ticker?.invalidate(); ticker = nil
        annulerRelance()
        enAttente = nil
        veilleToken = UUID()
        // Comme Haizer : on arrête sans vider media (le remettre à nil coupait
        // le son de la chaîne suivante et pouvait laisser la surface noire).
        joueurs[0].stop()
        joueurs[1].stop()
        started = false
        isPlaying = false
        isBuffering = false
        failure = nil
        position = 0
        duration = 0
        fini = false
    }

    func toggle() {
        let p = joueurActif
        if p.isPlaying {
            p.pause()
        } else {
            p.play()
        }
    }

    func seek(to seconds: Double) {
        let target = max(0, seconds)
        joueurActif.time = VLCTime(int: Int32(min(target, 86_400) * 1000))
        position = target
    }

    func seek(by seconds: Double) {
        let current = Double(joueurActif.time.intValue) / 1000
        seek(to: current + seconds)
    }

    func detachDrawable() {
        joueurs[0].drawable = nil
        joueurs[1].drawable = nil
    }

    // MARK: - Pistes audio / sous-titres

    /// Pistes audio réelles uniquement : l'index -1 (« Disable ») de libVLC
    /// ne doit jamais être proposé ni sélectionné, sinon plus aucun son.
    private func audioTracks() -> [(id: Int32, name: String)] {
        let p = joueurActif
        let rawIdx = ((p.audioTrackIndexes as? [Any])?.compactMap { ($0 as? NSNumber)?.int32Value }) ?? []
        let rawNames = ((p.audioTrackNames as? [Any])?.compactMap { $0 as? String }) ?? []
        var out: [(id: Int32, name: String)] = []
        for (i, idx) in rawIdx.enumerated() where idx >= 0 {
            let name = i < rawNames.count ? rawNames[i] : "PISTE \(idx)"
            let low = name.lowercased()
            if low.contains("disable") || low.contains("d\u{00E9}sactiv") { continue }
            out.append((idx, name))
        }
        return out
    }

    private func subTracks() -> [(id: Int32, name: String)] {
        let p = joueurActif
        let rawIdx = ((p.videoSubTitlesIndexes as? [Any])?.compactMap { ($0 as? NSNumber)?.int32Value }) ?? []
        let rawNames = ((p.videoSubTitlesNames as? [Any])?.compactMap { $0 as? String }) ?? []
        var out: [(id: Int32, name: String)] = []
        for (i, idx) in rawIdx.enumerated() where idx >= 0 {
            let name = i < rawNames.count ? rawNames[i] : "S\u{00C9}RIE \(idx)"
            let low = name.lowercased()
            if low.contains("disable") || low.contains("d\u{00E9}sactiv") { continue }
            out.append((idx, name))
        }
        return out
    }

    private func audioIndexes() -> [Int32] { audioTracks().map { $0.id } }

    private func refreshTrackLabels() {
        let p = joueurActif
        let tracks = audioTracks()
        let cur = p.currentAudioTrackIndex
        if let t = tracks.first(where: { $0.id == cur }) {
            audioTrackName = t.name
        } else if let t = tracks.first {
            audioTrackName = t.name
        } else {
            audioTrackName = ""
        }
        let subs = subTracks()
        subtitleCount = subs.count
        let curS = p.currentVideoSubTitleIndex
        if let t = subs.first(where: { $0.id == curS }) {
            subtitleName = t.name
        } else {
            subtitleName = "AUCUN"
        }
    }

    /// Choisit une seule fois par flux la piste audio / sous-titres : par
    /// défaut la piste d'origine du flux (VO) et aucun sous-titre.
    private func applyTracksOnce() {
        guard !tracksApplied else { return }
        let p = joueurActif
        let tracks = audioTracks()
        guard !tracks.isEmpty else { return }
        tracksApplied = true
        var target: Int32? = nil
        if preferredAudio != "original" {
            let keys: [String]
            switch preferredAudio {
            case "fr": keys = ["fran", "fre", "fra", "fr"]
            case "en": keys = ["engl", "eng", "en"]
            case "ar": keys = ["arab", "ara", "ar"]
            case "es": keys = ["espa", "spa", "es"]
            default: keys = []
            }
            for t in tracks {
                let l = t.name.lowercased()
                if keys.contains(where: { l.contains($0) }) { target = t.id; break }
            }
        }
        // Par défaut on garde la piste déjà active si elle est valide, sinon
        // la première piste réelle (jamais l'index -1 qui coupe le son).
        if target == nil {
            let cur = p.currentAudioTrackIndex
            target = tracks.first(where: { $0.id == cur })?.id ?? tracks.first?.id
        }
        if let t = target, t >= 0, t != p.currentAudioTrackIndex {
            p.currentAudioTrackIndex = t
        }
        let subs = subTracks()
        if preferredSubs == "off" {
            if p.currentVideoSubTitleIndex >= 0 { p.currentVideoSubTitleIndex = -1 }
        } else {
            let keys: [String] = preferredSubs == "fr" ? ["fran", "fre", "fra", "fr"] : ["engl", "eng", "en"]
            for t in subs {
                if keys.contains(where: { t.name.lowercased().contains($0) }) {
                    p.currentVideoSubTitleIndex = t.id
                    break
                }
            }
        }
        refreshTrackLabels()
    }

    func cycleAudio() {
        let p = joueurActif
        let tracks = audioTracks()
        guard !tracks.isEmpty else { return }
        let cur = p.currentAudioTrackIndex
        let i = tracks.firstIndex(where: { $0.id == cur }) ?? 0
        let next = tracks[(i + 1) % tracks.count].id
        if next >= 0 {
            p.currentAudioTrackIndex = next
            if next == -1 { p.currentAudioTrackIndex = cur }
        }
        refreshTrackLabels()
    }

    func cycleSubtitle() {
        let p = joueurActif
        let subs = subTracks()
        let cur = p.currentVideoSubTitleIndex
        if subs.isEmpty { p.currentVideoSubTitleIndex = -1; refreshTrackLabels(); return }
        if cur < 0 {
            p.currentVideoSubTitleIndex = subs[0].id
        } else if let i = subs.firstIndex(where: { $0.id == cur }), i + 1 < subs.count {
            p.currentVideoSubTitleIndex = subs[i + 1].id
        } else {
            p.currentVideoSubTitleIndex = -1
        }
        refreshTrackLabels()
    }

    /// Lit l'état réel du lecteur (appelé par la boucle de contrôle).
    private func refreshFromPlayer() {
        // Filet de sécurité : la chaîne en attente a démarré (notification
        // libVLC manquée) → on bascule.
        if let att = enAttente, joueurs[att].isPlaying { basculer(sur: att) }
        let p = joueurActif
        let playing = p.isPlaying
        let ms = Double(p.time.intValue)
        if ms.isFinite, ms >= 0 { position = ms / 1000 }
        // Avancement réel de l'image : c'est le témoin de vie du flux.
        if playing, ms > dernierMs + 0.5 {
            dernierMs = ms
            dernierProgres = Date()
        }
        // Durée estimée : temps écoulé / fraction lue par libVLC.
        if !lastLive, duration <= 0, ms > 5_000 {
            let fraction = Double(p.position)
            if fraction.isFinite, fraction > 0.02 {
                let total = ms / fraction / 1000
                if total.isFinite, total > 5, total < 86_400 { duration = total }
            }
        }
        isPlaying = playing
        if playing {
            if !started {
                started = true
                demarrage += 1
                isBuffering = false
                failure = nil
                dernierMs = -1
                dernierProgres = Date()
                watchdog?.invalidate(); watchdog = nil
            } else if failure != nil {
                failure = nil
            }
            applyTracksOnce()
        } else if p.state == .error, !started {
            failure = "libVLC n'a pas pu ouvrir ce flux."
            isBuffering = false
        }
        verifierGel()
    }

    /// Chaîne figée (image fixe, plus de son) ou flux qui n'a jamais démarré :
    /// on relance sans fin jusqu'à ce que ça reparte.
    private func verifierGel() {
        guard enAttente == nil, !enRelance, !secoursEpuise else { return }
        if lastLive, started {
            if p_estEnPause() {
                dernierProgres = Date()
            } else if Date().timeIntervalSince(dernierProgres) >= 8 {
                dernierProgres = Date()
                dernierMs = -1
                declencherRelance()
            }
            return
        }
        if !started {
            if failure != nil || Date().timeIntervalSince(dernierEssai) >= 12 {
                declencherRelance()
            }
        }
    }

    private func p_estEnPause() -> Bool {
        joueurActif.state == .paused
    }

    private func startTicker() {
        ticker?.invalidate()
        ticker = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            self?.refreshFromPlayer()
        }
        if let t = ticker { RunLoop.main.add(t, forMode: .common) }
    }

    /// Si la chaîne demandée n'a toujours pas d'image au bout de 12 s, message
    /// clair (sur la chaîne affichée, ou sur la nouvelle en attente).
    private func armerChienDeGarde(_ cible: Int) {
        watchdog?.invalidate()
        let token = UUID()
        veilleToken = token
        watchdog = Timer.scheduledTimer(withTimeInterval: 12, repeats: false) { [weak self] _ in
            guard let self, self.veilleToken == token else { return }
            let p = self.joueurs[cible]
            if self.enAttente == cible {
                if p.isPlaying {
                    self.basculer(sur: cible)
                } else {
                    self.echecBascule(cible)
                }
                return
            }
            self.refreshFromPlayer()
            if !self.started, !p.isPlaying, self.failure == nil {
                self.isBuffering = false
                self.failure = "Impossible de lire ce flux."
            }
            if !self.started, p.isPlaying {
                self.started = true
                self.demarrage += 1
                self.isBuffering = false
                self.failure = nil
                self.dernierMs = -1
                self.dernierProgres = Date()
                self.applyTracksOnce()
            }
        }
        if let w = watchdog { RunLoop.main.add(w, forMode: .common) }
    }

    // MARK: VLCMediaPlayerDelegate

    func mediaPlayerStateChanged(_ aNotification: Notification) {
        let objet = aNotification.object as? VLCMediaPlayer
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            let idx = self.joueurs.firstIndex { $0 === objet } ?? self.affiche
            let p = self.joueurs[idx]
            let estAffiche = idx == self.affiche
            let estAttente = self.enAttente == idx
            switch p.state {
            case .playing:
                if estAttente { self.basculer(sur: idx); return }
                guard estAffiche else { return }
                if !self.isPlaying { self.demarrage += 1 }
                self.isPlaying = true
                self.isBuffering = false
                if !self.started {
                    self.started = true
                    self.failure = nil
                    self.dernierMs = -1
                    self.dernierProgres = Date()
                    self.watchdog?.invalidate(); self.watchdog = nil
                }
                self.activateAudioSession()
                self.applyTracksOnce()
            case .paused:
                if estAffiche { self.isPlaying = false }
            case .opening, .buffering:
                if estAffiche, !self.started { self.isBuffering = true }
            case .ended:
                if estAffiche {
                    self.isPlaying = false
                    self.isBuffering = false
                    self.fini = true
                }
            case .error:
                if estAttente { self.echecBascule(idx); return }
                guard estAffiche else { return }
                self.isPlaying = false
                self.isBuffering = false
                if !self.started {
                    self.failure = "libVLC n'a pas pu ouvrir ce flux."
                }
            case .stopped:
                if estAffiche {
                    self.isPlaying = false
                    self.isBuffering = false
                }
            default:
                break
            }
        }
    }
}

#else

/// Repli quand libVLC n'est pas disponible : l'application reste compilable.
final class VLCEngine: NSObject, ObservableObject {
    @Published var started = false
    @Published var failure: String? = nil
    @Published var isBuffering = false
    @Published var audioTrackName: String = ""
    @Published var subtitleName: String = "AUCUN"
    @Published var subtitleCount: Int = 0
    @Published var fini = false
    @Published var demarrage = 0
    var affiche: Int = 0
    var isPlaying = false
    var position: Double = 0
    var duration: Double = 0

    func attacher(_ vues: [UIView]) {}
    func reactivateAudio() {}
    func open(url: String, headers: [String: String], live: Bool, settings: AppSettings = AppSettings()) {
        failure = "Lecteur libVLC indisponible dans cette compilation."
    }
    func reopen(settings: AppSettings) {}
    func stop() {}
    func toggle() {}
    func seek(to seconds: Double) {}
    func seek(by seconds: Double) {}
    func detachDrawable() {}
    func cycleAudio() {}
    func cycleSubtitle() {}
}

#endif

/// Surface vidéo à deux couches : libVLC dessine la chaîne en cours sur le
/// lecteur affiché, l'autre lecteur prépare la suivante dans la couche cachée.
final class SurfaceVLC: UIView {
    private let couches: [UIView] = [UIView(), UIView()]
    var indexAffiche: Int = 0 { didSet { maj() } }

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .black
        for c in couches {
            c.backgroundColor = .black
            addSubview(c)
        }
        maj()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) non supporte") }

    override func layoutSubviews() {
        super.layoutSubviews()
        for c in couches { c.frame = bounds }
    }

    func vue(_ i: Int) -> UIView { couches[i] }

    private func maj() {
        for (i, c) in couches.enumerated() { c.isHidden = (i != indexAffiche) }
    }
}

/// Surface vidéo dessinée par libVLC.
struct VLCSurface: UIViewRepresentable {
    @ObservedObject var engine: VLCEngine

    func makeUIView(context: Context) -> SurfaceVLC {
        let surface = SurfaceVLC()
        engine.attacher([surface.vue(0), surface.vue(1)])
        surface.indexAffiche = engine.affiche
        return surface
    }

    func updateUIView(_ surface: SurfaceVLC, context: Context) {
        engine.attacher([surface.vue(0), surface.vue(1)])
        surface.indexAffiche = engine.affiche
    }
}
