import UIKit
import AVFoundation

class TVPlayerViewController: UIViewController {
    var player: AVPlayer?
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        let url = URL(string: "https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/BigBuckBunny.mp4")!
        player = AVPlayer(url: url)
        let playerLayer = AVPlayerLayer(player: player)
        playerLayer.frame = view.bounds
        view.layer.addSublayer(playerLayer)
        player?.play()
        let label = UILabel(frame: CGRect(x: 50, y: 50, width: 800, height: 100))
        label.text = "LECTURE EN COURS..."
        label.textColor = .green
        label.font = .systemFont(ofSize: 60)
        view.addSubview(label)
    }
    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        player?.pause()
        player = nil
    }
}
