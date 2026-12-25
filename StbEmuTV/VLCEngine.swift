import AVFoundation
import Combine
import SwiftUI
import UIKit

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

    var isPlaying = false
    var position: Double = 0

    let player = VLCMediaPlayer()
    private var ticker: Timer?
    private var watchdog: Timer?
    private var audioReady = false

    override init() {
        super.init()
        player.delegate = self
    }

    /// Active la session une fois : tvOS coupe le son sans elle, mais rappeler
    /// setActive(true) à chaque chaîne provoquait des coupures de son.
    private func activateAudioSession() {
        guard !audioReady else { return }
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

    func open(url: String, headers: [String: String], live: Bool) {
        let propre = StreamAddress.normalize(url) ?? url
        guard let address = URL(string: propre) else {
            failure = "Adresse de flux invalide."
            return
        }
        activateAudioSession()

        started = false
        isPlaying = false
        isBuffering = true
        failure = nil
        position = 0
        player.delegate = self

        let media = VLCMedia(url: address)
        let agent = headers["User-Agent"] ?? "VLC/3.0.20 LibVLC/3.0.20"
        media.addOption(":http-user-agent=\(agent)")
        if let referer = headers["Referer"] {
            media.addOption(":http-referrer=\(referer)")
        }
        // Direct : tampon court (300 ms) pour un zapping quasi immédiat.
        media.addOption(":network-caching=\(live ? 300 : 1500)")
        media.addOption(":file-caching=1500")
        media.addOption(":http-reconnect")
        media.addOption(":no-sub-autodetect-file")

        player.stop()
        player.media = media
        player.play()
        startTicker()
        startWatchdog()
    }

    func stop() {
        watchdog?.invalidate(); watchdog = nil
        // Comme Haizer : on arrête sans vider media (le remettre à nil coupait
        // le son de la chaîne suivante et pouvait laisser la surface noire).
        player.stop()
        started = false
        isPlaying = false
        isBuffering = false
        failure = nil
        position = 0
    }

    func toggle() {
        if player.isPlaying {
            player.pause()
        } else {
            player.play()
        }
    }

    func seek(by seconds: Double) {
        let current = Double(player.time.intValue) / 1000
        let target = max(0, current + seconds)
        player.time = VLCTime(int: Int32(min(target, 86_400) * 1000))
    }

    func detachDrawable() {
        player.drawable = nil
    }

    /// Lit l'état réel du lecteur (appelé par la boucle de contrôle).
    private func refreshFromPlayer() {
        let playing = player.isPlaying
        let ms = Double(player.time.intValue)
        if ms.isFinite, ms >= 0 { position = ms / 1000 }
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
    var isPlaying = false
    var position: Double = 0

    func attach(_ view: UIView) {}
    func open(url: String, headers: [String: String], live: Bool) {
        failure = "Lecteur libVLC indisponible dans cette compilation."
    }
    func stop() {}
    func toggle() {}
    func seek(by seconds: Double) {}
    func detachDrawable() {}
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
