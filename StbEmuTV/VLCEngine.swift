import AVFoundation
import Combine
import SwiftUI
import UIKit

#if canImport(TVVLCKit)
import TVVLCKit
#endif

/// Moteur de lecture libVLC (framework TVVLCKit).
///
/// AVPlayer (Apple) ne lit ni le MPEG-TS brut, ni les MKV/AVI, et n'envoie pas
/// les en-têtes MAG (User-Agent / Referer) exigés par les portails Stalker.
/// libVLC embarque ses propres décodeurs et lit tous les flux IPTV.
final class VLCEngine: NSObject, ObservableObject {

    @Published var isPlaying = false
    @Published var isBuffering = false
    @Published var started = false
    @Published var failure: String? = nil
    @Published var position: Double = 0

    private var audioReady = false
    private var currentURL = ""
    private var currentHeaders: [String: String] = [:]
    private var timer: Timer?
    private var ticker: Timer?

    #if canImport(TVVLCKit)
    let player = VLCMediaPlayer()
    #endif

    override init() {
        super.init()
        #if canImport(TVVLCKit)
        player.delegate = self
        #endif
    }

    private func activateAudioSession() {
        guard !audioReady else { return }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .moviePlayback, options: [])
            try session.setActive(true)
            audioReady = true
        } catch {
            // Non bloquant.
        }
    }

    func attach(_ view: UIView) {
        #if canImport(TVVLCKit)
        if (player.drawable as? UIView) !== view {
            player.drawable = view
        }
        #endif
    }

    func open(url: String, headers: [String: String], live: Bool) {
        let propre = StreamAddress.normalize(url) ?? url
        guard let address = URL(string: propre) else {
            failure = "Adresse de flux invalide."
            return
        }
        currentURL = propre
        currentHeaders = headers
        activateAudioSession()

        #if canImport(TVVLCKit)
        started = false
        isPlaying = false
        isBuffering = true
        failure = nil
        position = 0

        let media = VLCMedia(url: address)
        let agent = headers["User-Agent"] ?? "VLC/3.0.20 LibVLC/3.0.20"
        media.addOption(":http-user-agent=\(agent)")
        if let referer = headers["Referer"] {
            media.addOption(":http-referrer=\(referer)")
        }
        media.addOption(":network-caching=\(live ? 700 : 1500)")
        media.addOption(":file-caching=1500")
        media.addOption(":http-reconnect")
        media.addOption(":no-sub-autodetect-file")

        player.stop()
        player.media = media
        player.play()
        startTicker()
        startWatchdog()
        #else
        failure = "Lecteur libVLC indisponible dans cette compilation."
        #endif
    }

    func stop() {
        #if canImport(TVVLCKit)
        player.stop()
        player.media = nil
        #endif
        timer?.invalidate(); timer = nil
        ticker?.invalidate(); ticker = nil
        isPlaying = false
        isBuffering = false
        started = false
        position = 0
    }

    func toggle() {
        #if canImport(TVVLCKit)
        if player.isPlaying {
            player.pause()
        } else {
            player.play()
        }
        #endif
    }

    func seek(by seconds: Double) {
        #if canImport(TVVLCKit)
        let current = Double(player.time.intValue) / 1000
        let target = max(0, current + seconds)
        player.time = VLCTime(int: Int32(min(target, 86_400) * 1000))
        #endif
    }

    func detachDrawable() {
        #if canImport(TVVLCKit)
        player.drawable = nil
        #endif
    }

    private func startTicker() {
        ticker?.invalidate()
        ticker = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            guard let self else { return }
            #if canImport(TVVLCKit)
            let ms = Double(self.player.time.intValue)
            if ms.isFinite, ms >= 0 { self.position = ms / 1000 }
            self.isPlaying = self.player.isPlaying
            #endif
        }
    }

    /// Si aucune image n'arrive dans les 14 s, on affiche une erreur claire.
    private func startWatchdog() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 14, repeats: false) { [weak self] _ in
            guard let self else { return }
            if !self.started, self.failure == nil {
                self.isBuffering = false
                self.failure = "Impossible de lire ce flux."
            }
        }
    }
}

#if canImport(TVVLCKit)
extension VLCEngine: VLCMediaPlayerDelegate {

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
                    self.timer?.invalidate(); self.timer = nil
                }
            case .paused:
                self.isPlaying = false
            case .opening, .buffering:
                self.isBuffering = true
            case .ended:
                self.isPlaying = false
                self.isBuffering = false
            case .error:
                self.isPlaying = false
                self.isBuffering = false
                self.failure = "libVLC n'a pas pu ouvrir ce flux."
            case .stopped:
                self.isPlaying = false
                self.isBuffering = false
            default:
                break
            }
        }
    }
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
