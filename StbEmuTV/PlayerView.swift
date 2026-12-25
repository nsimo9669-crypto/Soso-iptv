import SwiftUI
import AVKit
import AVFoundation

final class PlayerContainerView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }
    var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
    var player: AVPlayer? {
        get { playerLayer.player }
        set {
            playerLayer.player = newValue
            playerLayer.videoGravity = .resizeAspect
            backgroundColor = .black
        }
    }
}

struct PlayerLayerView: UIViewRepresentable {
    let player: AVPlayer

    func makeUIView(context: Context) -> PlayerContainerView {
        let v = PlayerContainerView()
        v.player = player
        return v
    }

    func updateUIView(_ uiView: PlayerContainerView, context: Context) {
        if uiView.player !== player { uiView.player = player }
    }
}

struct PlayerView: View {
    @EnvironmentObject var app: AppModel
    let item: PlayItem
    @Environment(\.dismiss) private var dismiss

    @State private var player: AVPlayer?
    @State private var channels: [PlayerChannel] = []
    @State private var idx: Int = 0
    @State private var loading: Bool = false
    @State private var errorMsg: String = ""
    @State private var osdTitle: String = ""
    @State private var osdSub: String = ""
    @State private var osdHint: String = ""
    @State private var showOsd: Bool = true
    @FocusState private var focused: Bool

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if let p = player {
                PlayerLayerView(player: p)
                    .ignoresSafeArea()
            }

            // View invisible qui garde le focus pour recevoir les touches de la télécommande
            Color.clear
                .frame(width: 1, height: 1)
                .focusable()
                .focused($focused)

            if loading {
                VStack(spacing: 14) {
                    ProgressView()
                    Text("Chargement de la chaîne…")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundColor(.white)
                }
                .padding(26)
                .background(RoundedRectangle(cornerRadius: 10).fill(Color.black.opacity(0.6)))
            }

            if !errorMsg.isEmpty && !loading {
                Text(errorMsg)
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundColor(.white)
                    .multilineTextAlignment(.center)
                    .padding(26)
                    .background(RoundedRectangle(cornerRadius: 10).fill(Color.black.opacity(0.7)))
                    .padding(.horizontal, 120)
            }

            if showOsd {
                VStack(alignment: .leading, spacing: 6) {
                    Text(osdTitle)
                        .font(.system(size: 28, weight: .semibold))
                        .foregroundColor(.white)
                    if !osdSub.isEmpty {
                        Text(osdSub)
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(Color(hex: 0xD7E5FF))
                    }
                    Text(osdHint)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(Color(hex: 0xB9CDF5))
                }
                .padding(16)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color.black.opacity(0.55)))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(30)
            }
        }
        .onAppear { start() }
        .onDisappear { player?.pause() }
        .onMoveCommand { dir in handle(dir) }
        .onPlayPauseCommand { togglePause() }
        .onExitCommand { quit() }
    }

    private func start() {
        channels = item.channels
        idx = item.startIndex
        focused = true
        if channels.isEmpty {
            osdTitle = item.title
            osdSub = item.subtitle
            osdHint = item.isLive ? "Échap Quitter" : "◀ ▶ Avance / Recul · Pause · Échap Quitter"
            if let url = item.url {
                playURL(url)
            } else {
                errorMsg = "Lecture impossible pour cette source."
            }
        } else {
            loadCurrent()
        }
    }

    private func loadCurrent() {
        guard idx >= 0, idx < channels.count else { return }
        let ch = channels[idx]
        osdTitle = ch.title
        osdSub = ch.subtitle
        osdHint = "◀ ▶ Changer de chaîne · Échap Quitter"
        loading = true
        errorMsg = ""
        player?.pause()
        let requested = idx
        let payload = CatalogItem(id: ch.id, name: ch.title, cmd: ch.cmd)
        let section = ch.section
        Task {
            let url = await app.resolveLink(section: section, item: payload)
            DispatchQueue.main.async {
                guard requested == self.idx else { return }
                if let u = url {
                    self.playURL(u)
                } else {
                    self.loading = false
                    self.errorMsg = "Flux indisponible : " + ch.title
                }
            }
        }
    }

    private func playURL(_ url: URL) {
        let p = AVPlayer(url: url)
        p.automaticallyWaitsToMinimizeStalling = true
        player = p
        loading = false
        errorMsg = ""
        p.play()
        focused = true
    }

    private func zap(_ dir: Int) {
        guard channels.count > 1 else { return }
        idx = (idx + dir + channels.count) % channels.count
        loadCurrent()
    }

    private func handle(_ dir: MoveCommandDirection) {
        switch dir {
        case .left:
            if channels.count > 1 {
                zap(-1)
            } else if !item.isLive, let p = player {
                let t = max(0, p.currentTime().seconds - 10)
                p.seek(to: CMTime(seconds: t, preferredTimescale: 600))
            }
        case .right:
            if channels.count > 1 {
                zap(1)
            } else if !item.isLive, let p = player {
                let t = p.currentTime().seconds + 10
                p.seek(to: CMTime(seconds: t, preferredTimescale: 600))
            }
        case .up:
            if channels.count > 1 { zap(-1) }
        case .down:
            if channels.count > 1 { zap(1) }
        default:
            break
        }
    }

    private func togglePause() {
        guard let p = player else { return }
        if p.rate == 0 {
            p.play()
        } else {
            p.pause()
        }
    }

    private func quit() {
        player?.pause()
        app.player = nil
        dismiss()
    }
}
