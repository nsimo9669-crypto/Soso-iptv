import SwiftUI
import AVKit
import AVFoundation

struct PlayerView: View {
    @EnvironmentObject var app: AppModel
    let item: PlayItem
    @Environment(\.dismiss) private var dismiss
    @State private var player: AVPlayer?
    @State private var failed = false

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.black.ignoresSafeArea()

            if let p = player {
                VideoPlayer(player: p)
                    .ignoresSafeArea()
            } else {
                VStack(spacing: 14) {
                    Text(failed ? "Lecture impossible pour cette source." : "Chargement…")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundColor(.white)
                    Text("Échap pour revenir")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(Color(hex: 0xB9CDF5))
                }
                .frame(width: 1280, height: 720)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text(item.title)
                    .font(.system(size: 28, weight: .semibold))
                    .foregroundColor(.white)
                if !item.subtitle.isEmpty {
                    Text(item.subtitle)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(Color(hex: 0xD7E5FF))
                }
                Text(item.isLive ? "Échap Quitter" : "Échap Quitter")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(Color(hex: 0xB9CDF5))
            }
            .padding(16)
            .background(RoundedRectangle(cornerRadius: 8).fill(Color.black.opacity(0.55)))
            .padding(30)
        }
        .onAppear {
            guard let url = item.url else {
                failed = true
                return
            }
            let p = AVPlayer(url: url)
            player = p
            p.play()
        }
        .onDisappear {
            player?.pause()
        }
        .onExitCommand {
            player?.pause()
            app.player = nil
            dismiss()
        }
    }
}
