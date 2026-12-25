import SwiftUI

struct PlayerView: View {
    @EnvironmentObject var app: AppModel
    let item: PlayItem
    @Environment(\.dismiss) private var dismiss

    @StateObject private var engine = VLCEngine()
    @State private var channels: [PlayerChannel] = []
    @State private var idx: Int = 0
    @State private var loading: Bool = true
    @State private var errorMsg: String = ""
    @State private var osdTitle: String = ""
    @State private var osdSub: String = ""
    @State private var osdHint: String = ""
    @State private var showOsd: Bool = true
    @State private var requestId = UUID()
    @FocusState private var focused: Bool

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            VLCSurface(engine: engine)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .ignoresSafeArea()

            // Bouton plein écran : reçoit OK et toutes les flèches de la télécommande
            Button {
                engine.toggle()
            } label: {
                Color.clear
                    .contentShape(Rectangle())
            }
            .buttonStyle(PlainButtonStyle())
            .focused($focused)
            .focusEffectDisabled()
            .onMoveCommand { dir in handle(dir) }
            .onPlayPauseCommand { engine.toggle() }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            if loading && errorMsg.isEmpty {
                VStack(spacing: 14) {
                    ProgressView()
                    Text(channels.isEmpty ? "Chargement…" : "Chargement de la chaîne…")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundColor(.white)
                }
                .padding(26)
                .background(RoundedRectangle(cornerRadius: 10).fill(Color.black.opacity(0.6)))
            }

            if !errorMsg.isEmpty {
                VStack(spacing: 8) {
                    Text(errorMsg)
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundColor(.white)
                        .multilineTextAlignment(.center)
                    Text("Échap pour quitter")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(Color(hex: 0xB9CDF5))
                }
                .padding(26)
                .background(RoundedRectangle(cornerRadius: 10).fill(Color.black.opacity(0.7)))
                .padding(.horizontal, 120)
            }

            if showOsd && errorMsg.isEmpty {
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
                .allowsHitTesting(false)
            }
        }
        .ignoresSafeArea()
        .onExitCommand { quit() }
        .onAppear {
            DispatchQueue.main.async { focused = true }
            start()
        }
        .onDisappear {
            engine.stop()
            engine.detachDrawable()
        }
        .onReceive(engine.$started) { started in
            if started {
                loading = false
                errorMsg = ""
                DispatchQueue.main.async { focused = true }
            }
        }
        .onReceive(engine.$failure) { f in
            if let f = f, !engine.started {
                loading = false
                errorMsg = f
            }
        }
    }

    private func start() {
        channels = item.channels
        idx = item.startIndex
        osdTitle = item.title
        osdSub = item.subtitle
        if channels.isEmpty {
            osdHint = item.isLive ? "Échap Quitter" : "◀ ▶ Avance / Recul · OK Pause · Échap Quitter"
            loading = true
            errorMsg = ""
            if let direct = item.directURL {
                let req = UUID()
                requestId = req
                engine.open(url: direct.absoluteString, headers: [:], live: item.isLive)
                armTimeout(req)
            } else if let payload = item.item {
                let req = UUID()
                requestId = req
                Task {
                    let stream = await app.resolveStream(section: item.section, item: payload)
                    DispatchQueue.main.async {
                        guard self.requestId == req else { return }
                        guard let s = stream else {
                            self.loading = false
                            self.errorMsg = "Flux indisponible pour cette vidéo."
                            return
                        }
                        self.engine.open(url: s.url, headers: s.headers, live: self.item.isLive)
                        self.armTimeout(req)
                    }
                }
            } else {
                loading = false
                errorMsg = "Lecture impossible pour cette source."
            }
        } else {
            osdHint = "◀ ▶ Changer de chaîne · OK Pause · Échap Quitter"
            loadCurrent()
        }
    }

    private func loadCurrent() {
        guard idx >= 0, idx < channels.count else { return }
        let ch = channels[idx]
        osdTitle = ch.title
        osdSub = ch.subtitle
        osdHint = "◀ ▶ Changer de chaîne · OK Pause · Échap Quitter"
        loading = true
        errorMsg = ""
        engine.stop()
        let requested = idx
        let req = UUID()
        requestId = req
        let payload = CatalogItem(id: ch.id, name: ch.title, cmd: ch.cmd)
        let section = ch.section
        Task {
            let stream = await app.resolveStream(section: section, item: payload)
            DispatchQueue.main.async {
                guard requested == self.idx, self.requestId == req else { return }
                guard let s = stream else {
                    self.loading = false
                    self.errorMsg = "Flux indisponible : " + ch.title
                    return
                }
                self.engine.open(url: s.url, headers: s.headers, live: true)
                self.armTimeout(req)
            }
        }
    }

    private func armTimeout(_ req: UUID) {
        Task {
            try? await Task.sleep(nanoseconds: 14_000_000_000)
            await MainActor.run {
                guard self.requestId == req, self.loading, !self.engine.started else { return }
                self.loading = false
                self.errorMsg = self.engine.failure ?? "Impossible de lire ce flux."
            }
        }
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
            } else if !item.isLive {
                engine.seek(by: -10)
            }
        case .right:
            if channels.count > 1 {
                zap(1)
            } else if !item.isLive {
                engine.seek(by: 10)
            }
        case .up:
            if channels.count > 1 { zap(-1) }
        case .down:
            if channels.count > 1 { zap(1) }
        default:
            break
        }
    }

    private func quit() {
        engine.stop()
        engine.detachDrawable()
        app.player = nil
        dismiss()
    }
}
