import Foundation
import AVFoundation
import MobileVLCKit

final class PlayerService: NSObject {

    enum State { case idle, loading, playing, paused, error(String) }

    private var mediaPlayer: VLCMediaPlayer?
    private var playerLayer: VLCMediaPlayerLayer?

    var state: State = .idle { didSet { stateDidChange?(state) } }
    var currentTime: TimeInterval = 0
    var duration: TimeInterval = 0
    var volume: Float = 1.0

    var stateDidChange: ((State) -> Void)?
    var timeDidChange: ((TimeInterval, TimeInterval) -> Void)?

    override init() {
        super.init()
        let config = VLCConfiguration()
        config.addArgument("--network-caching=3000")
        config.addArgument("--cache=5000")
        config.addArgument("--no-video-title-show")
        mediaPlayer = VLCMediaPlayer(configuration: config)
        mediaPlayer?.delegate = self
        mediaPlayer?.addObserver(self, forKeyPath: "time", options: [.new, .old], context: nil)
        mediaPlayer?.addObserver(self, forKeyPath: "duration", options: [.new, .old], context: nil)
    }

    deinit {
        mediaPlayer?.removeObserver(self, forKeyPath: "time")
        mediaPlayer?.removeObserver(self, forKeyPath: "duration")
    }

    func play(url: String) {
        guard let m = mediaPlayer else { return }
        state = .loading
        let media = VLCMedia(url: URL(string: url)!)
        media.preload()
        m.stop()
        m.setMedia(media)
        m.play()
    }

    func pause() {
        mediaPlayer?.pause()
        state = .paused
    }

    func resume() {
        mediaPlayer?.play()
        state = .playing
    }

    func stop() {
        mediaPlayer?.stop()
        state = .idle
    }

    func seek(to time: TimeInterval) {
        mediaPlayer?.setTime(Int64(time * 1000))
    }

    func setVolume(_ v: Float) {
        volume = v
        mediaPlayer?.setVolume(Int(v * 100))
    }

    func attachPlayerLayer(to view: UIView) {
        guard let layer = playerLayer else { return }
        layer.frame = view.bounds
        view.layer.addSublayer(layer)
    }

    override func observeValue(forKeyPath keyPath: String?, of object: Any?,
                               change: [NSKeyValueChangeKey : Any]?, context: UnsafeMutableRawPointer?) {
        if keyPath == "time", let m = mediaPlayer {
            currentTime = Double(m.time) / 1000.0
            timeDidChange?(currentTime, duration)
        }
        if keyPath == "duration", let m = mediaPlayer {
            duration = Double(m.duration) / 1000.0
        }
    }
}

extension PlayerService: VLCMediaPlayerDelegate {
    func mediaPlayer(_ player: VLCMediaPlayer, didChange state: VLCMediaPlayerState) {
        switch state {
        case .playing:  self.state = .playing
        case .paused:   self.state = .paused
        case .ended:    self.state = .idle
        case .error:    self.state = .error("Lecture échouée")
        default:        break
        }
    }
}
