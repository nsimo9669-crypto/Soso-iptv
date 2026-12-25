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

    var isPlaying = false
    var position: Double = 0
    /// Durée estimée du film en cours (pour la barre de progression VOD).
    var duration: Double = 0

    let player = VLCMediaPlayer()
    private var ticker: Timer?
    private var watchdog: Timer?
    private var audioReady = false
    private var lastURL = ""
    private var lastHeaders: [String: String] = [:]
    private var lastLive = true
    private var lastSettings = AppSettings()
    private var tracksApplied = false
    private var preferredAudio = "original"
    private var preferredSubs = "off"
    private var interruptionObserver: NSObjectProtocol?

    override init() {
        super.init()
        player.delegate = self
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

    func attach(_ view: UIView) {
        if (player.drawable as? UIView) !== view {
            player.drawable = view
        }
    }

    /// Réactive la session audio (retour du plein écran) pour que l'aperçu
    /// retrouve son son immédiatement.
    func reactivateAudio() {
        audioReady = false
        activateAudioSession()
    }

    func open(url: String, headers: [String: String], live: Bool, settings: AppSettings = AppSettings()) {
        let propre = StreamAddress.normalize(url) ?? url
        guard let address = URL(string: propre) else {
            failure = "Adresse de flux invalide."
            return
        }
        activateAudioSession()

        lastURL = propre
        lastHeaders = headers
        lastLive = live
        lastSettings = settings
        tracksApplied = false
        preferredAudio = settings.audioLanguage
        preferredSubs = settings.subtitles

        started = false
        isPlaying = false
        isBuffering = true
        failure = nil
        position = 0
        duration = 0
        audioTrackName = ""
        subtitleName = "AUCUN"
        subtitleCount = 0
        player.delegate = self

        let media = VLCMedia(url: address)
        let agent = headers["User-Agent"] ?? "VLC/3.0.20 LibVLC/3.0.20"
        media.addOption(":http-user-agent=\(agent)")
        if let referer = headers["Referer"] {
            media.addOption(":http-referrer=\(referer)")
        }
        // Tampon réglable (réglages → TAMPON / ANTI-FREEZE).
        let cache: Int
        if live {
            switch settings.buffer {
            case "fast": cache = 300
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

        player.stop()
        player.media = media
        player.play()
        startTicker()
        startWatchdog()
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
        // Comme Haizer : on arrête sans vider media (le remettre à nil coupait
        // le son de la chaîne suivante et pouvait laisser la surface noire).
        player.stop()
        started = false
        isPlaying = false
        isBuffering = false
        failure = nil
        position = 0
        duration = 0
    }

    func toggle() {
        if player.isPlaying {
            player.pause()
        } else {
            player.play()
        }
    }

    func seek(to seconds: Double) {
        let target = max(0, seconds)
        player.time = VLCTime(int: Int32(min(target, 86_400) * 1000))
        position = target
    }

    func seek(by seconds: Double) {
        let current = Double(player.time.intValue) / 1000
        seek(to: current + seconds)
    }

    func detachDrawable() {
        player.drawable = nil
    }

    // MARK: - Pistes audio / sous-titres

    /// Pistes audio réelles uniquement : l'index -1 (« Disable ») de libVLC
    /// ne doit jamais être proposé ni sélectionné, sinon plus aucun son.
    private func audioTracks() -> [(id: Int32, name: String)] {
        let rawIdx = ((player.audioTrackIndexes as? [Any])?.compactMap { ($0 as? NSNumber)?.int32Value }) ?? []
        let rawNames = ((player.audioTrackNames as? [Any])?.compactMap { $0 as? String }) ?? []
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
        let rawIdx = ((player.videoSubTitlesIndexes as? [Any])?.compactMap { ($0 as? NSNumber)?.int32Value }) ?? []
        let rawNames = ((player.videoSubTitlesNames as? [Any])?.compactMap { $0 as? String }) ?? []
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
        let tracks = audioTracks()
        let cur = player.currentAudioTrackIndex
        if let t = tracks.first(where: { $0.id == cur }) {
            audioTrackName = t.name
        } else if let t = tracks.first {
            audioTrackName = t.name
        } else {
            audioTrackName = ""
        }
        let subs = subTracks()
        subtitleCount = subs.count
        let curS = player.currentVideoSubTitleIndex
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
            let cur = player.currentAudioTrackIndex
            target = tracks.first(where: { $0.id == cur })?.id ?? tracks.first?.id
        }
        if let t = target, t >= 0, t != player.currentAudioTrackIndex {
            player.currentAudioTrackIndex = t
        }
        let subs = subTracks()
        if preferredSubs == "off" {
            if player.currentVideoSubTitleIndex >= 0 { player.currentVideoSubTitleIndex = -1 }
        } else {
            let keys: [String] = preferredSubs == "fr" ? ["fran", "fre", "fra", "fr"] : ["engl", "eng", "en"]
            for t in subs {
                if keys.contains(where: { t.name.lowercased().contains($0) }) {
                    player.currentVideoSubTitleIndex = t.id
                    break
                }
            }
        }
        refreshTrackLabels()
    }

    func cycleAudio() {
        let tracks = audioTracks()
        guard !tracks.isEmpty else { return }
        let cur = player.currentAudioTrackIndex
        let i = tracks.firstIndex(where: { $0.id == cur }) ?? 0
        let next = tracks[(i + 1) % tracks.count].id
        if next >= 0 {
            player.currentAudioTrackIndex = next
            if next == -1 { player.currentAudioTrackIndex = cur }
        }
        refreshTrackLabels()
    }

    func cycleSubtitle() {
        let subs = subTracks()
        let cur = player.currentVideoSubTitleIndex
        if subs.isEmpty { player.currentVideoSubTitleIndex = -1; refreshTrackLabels(); return }
        if cur < 0 {
            player.currentVideoSubTitleIndex = subs[0].id
        } else if let i = subs.firstIndex(where: { $0.id == cur }), i + 1 < subs.count {
            player.currentVideoSubTitleIndex = subs[i + 1].id
        } else {
            player.currentVideoSubTitleIndex = -1
        }
        refreshTrackLabels()
    }

    /// Lit l'état réel du lecteur (appelé par la boucle de contrôle).
    private func refreshFromPlayer() {
        let playing = player.isPlaying
        let ms = Double(player.time.intValue)
        if ms.isFinite, ms >= 0 { position = ms / 1000 }
        // Durée estimée : temps écoulé / fraction lue par libVLC.
        if !lastLive, duration <= 0, ms > 5_000 {
            let fraction = Double(player.position)
            if fraction.isFinite, fraction > 0.02 {
                let total = ms / fraction / 1000
                if total.isFinite, total > 5, total < 86_400 { duration = total }
            }
        }
        isPlaying = playing
        if playing {
            if !started {
                started = true
                isBuffering = false
                failure = nil
                watchdog?.invalidate(); watchdog = nil
            } else if failure != nil {
                failure = nil
            }
            applyTracksOnce()
        } else if player.state == .error, !started {
            failure = "libVLC n'a pas pu ouvrir ce flux."
            isBuffering = false
        }
    }

    private func startTicker() {
        ticker?.invalidate()
        ticker = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            self?.refreshFromPlayer()
        }
        if let t = ticker { RunLoop.main.add(t, forMode: .common) }
    }

    /// Si aucune image n'arrive dans les 12 s, message clair.
    private func startWatchdog() {
        watchdog?.invalidate()
        watchdog = Timer.scheduledTimer(withTimeInterval: 12, repeats: false) { [weak self] _ in
            guard let self else { return }
            self.refreshFromPlayer()
            if !self.started, !self.player.isPlaying, self.failure == nil {
                self.isBuffering = false
                self.failure = "Impossible de lire ce flux."
            }
            if !self.started, self.player.isPlaying {
                self.started = true
                self.isBuffering = false
                self.failure = nil
                self.applyTracksOnce()
            }
        }
        if let w = watchdog { RunLoop.main.add(w, forMode: .common) }
    }

    // MARK: VLCMediaPlayerDelegate

    func mediaPlayerStateChanged(_ aNotification: Notification) {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            switch self.player.state {
            case .playing:
                self.isPlaying = true
                self.isBuffering = false
                if !self.started {
                    self.started = true
                    self.failure = nil
                    self.watchdog?.invalidate(); self.watchdog = nil
                }
                self.activateAudioSession()
                self.applyTracksOnce()
            case .paused:
                self.isPlaying = false
            case .opening, .buffering:
                if !self.started { self.isBuffering = true }
            case .ended:
                self.isPlaying = false
                self.isBuffering = false
            case .error:
                self.isPlaying = false
                self.isBuffering = false
                if !self.started {
                    self.failure = "libVLC n'a pas pu ouvrir ce flux."
                }
            case .stopped:
                self.isPlaying = false
                self.isBuffering = false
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
    var isPlaying = false
    var position: Double = 0
    var duration: Double = 0

    func attach(_ view: UIView) {}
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

/// Surface vidéo dessinée par libVLC.
struct VLCSurface: UIViewRepresentable {
    let engine: VLCEngine

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.backgroundColor = .black
        engine.attach(view)
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        engine.attach(uiView)
    }
}
