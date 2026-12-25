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
    @State private var showOsd: Bool = true
    @State private var osdTask: Task<Void, Never>? = nil
    @State private var requestId = UUID()
    @FocusState private var focused: Bool

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color.black
                VLCSurface(engine: engine)
                    .frame(width: geo.size.width, height: geo.size.height)

                // Bouton plein écran : reçoit OK et toutes les flèches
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
                .frame(width: geo.size.width, height: geo.size.height)

                if loading && errorMsg.isEmpty {
                    VStack(spacing: 16) {
                        ProgressView()
                        Text(channels.isEmpty ? "Chargement…" : "Chargement de la chaîne…")
                            .font(.system(size: 28, weight: .semibold))
                            .foregroundColor(.white)
                    }
                    .padding(34)
                    .background(RoundedRectangle(cornerRadius: 14).fill(Color.black.opacity(0.62)))
                }

                if !errorMsg.isEmpty {
                    VStack(spacing: 10) {
                        Text(errorMsg)
                            .font(.system(size: 32, weight: .semibold))
                            .foregroundColor(.white)
                            .multilineTextAlignment(.center)
                        Text("Échap pour quitter")
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundColor(Color(hex: 0xB9CDF5))
                    }
                    .padding(34)
                    .background(RoundedRectangle(cornerRadius: 14).fill(Color.black.opacity(0.72)))
                    .padding(.horizontal, 140)
                }

                if showOsd && errorMsg.isEmpty {
                    menuOverlay
                }
            }
        }
        .ignoresSafeArea()
        .onExitCommand { quit() }
        .onAppear {
            DispatchQueue.main.async { focused = true }
            start()
        }
        .onDisappear {
            osdTask?.cancel()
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

    // MARK: Petit menu (s'affiche avec OK, disparaît tout seul)

    private var currentChannel: TVChannel? {
        guard !channels.isEmpty, idx >= 0, idx < channels.count else { return nil }
        let id = channels[idx].id
        return app.channels.first { $0.id == id }
    }

    private var menuPrograms: [EPGProgram] {
        guard let ch = currentChannel else { return [] }
        let now = Date().timeIntervalSince1970
        return Array(app.epgFor(ch).filter { $0.stop > now }.prefix(4))
    }

    private var menuHint: String {
        if channels.count > 1 {
            return "◀ ▶ Changer de chaîne · ▲ Fermer le menu · OK Pause · Échap Quitter"
        }
        if item.isLive {
            return "▲ Fermer le menu · OK Pause · Échap Quitter"
        }
        return "◀ ▶ Avance / Recul 10 s · ▲ Fermer le menu · OK Pause · Échap Quitter"
    }

    private var menuOverlay: some View {
        let now = Date().timeIntervalSince1970
        let programs = menuPrograms
        return VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                Text("🇫🇷").font(.system(size: 30))
                Text(osdTitle)
                    .font(.system(size: 40, weight: .semibold))
                    .foregroundColor(.white)
                    .lineLimit(1)
            }
            if !osdSub.isEmpty {
                Text(osdSub)
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundColor(Color(hex: 0xD7E5FF))
                    .lineLimit(2)
            }
            if !programs.isEmpty {
                Divider().overlay(Color.white.opacity(0.25))
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(Array(programs.enumerated()), id: \.offset) { _, p in
                        let live = p.start <= now && now < p.stop
                        HStack(spacing: 12) {
                            Text(epgClock(p.start))
                                .font(.system(size: 21, weight: .semibold))
                                .foregroundColor(live ? Color(hex: 0x7CE0FF) : Color(hex: 0xB9CDF5))
                                .frame(width: 78, alignment: .leading)
                            Text(p.title)
                                .font(.system(size: 23, weight: live ? .bold : .semibold))
                                .foregroundColor(.white)
                                .lineLimit(1)
                        }
                    }
                }
            } else if item.isLive {
                Text("Programme en cours…")
                    .font(.system(size: 21, weight: .semibold))
                    .foregroundColor(Color(hex: 0xB9CDF5))
            }
            Divider().overlay(Color.white.opacity(0.25))
            Text(menuHint)
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(Color(hex: 0xB9CDF5))
        }
        .padding(28)
        .frame(width: 860, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14).fill(Color.black.opacity(0.72)))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
        .padding(46)
        .allowsHitTesting(false)
    }

    private func showOsdTemporarily(seconds: Double = 5) {
        osdTask?.cancel()
        showOsd = true
        let token = UUID()
        osdTaskToken = token
        osdTask = Task {
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            if Task.isCancelled { return }
            await MainActor.run {
                if self.osdTaskToken == token {
                    self.showOsd = false
                }
            }
        }
    }

    @State private var osdTaskToken = UUID()

    private func toggleMenu() {
        if showOsd {
            osdTask?.cancel()
            showOsd = false
        } else {
            if let ch = currentChannel { app.loadEpgIfNeeded(ch) }
            showOsdTemporarily(seconds: 8)
        }
    }

    // MARK: Démarrage et zapping

    private func start() {
        channels = item.channels
        idx = item.startIndex
        osdTitle = item.title
        osdSub = item.subtitle
        if channels.isEmpty {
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
            loadCurrent()
        }
        showOsdTemporarily(seconds: 5)
    }

    private func loadCurrent() {
        guard idx >= 0, idx < channels.count else { return }
        let ch = channels[idx]
        osdTitle = ch.title
        osdSub = ch.subtitle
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
        if let tv = currentChannel { app.loadEpgIfNeeded(tv) }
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
        showOsdTemporarily(seconds: 4)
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
            toggleMenu()
        case .down:
            if showOsd {
                osdTask?.cancel()
                showOsd = false
            }
        default:
            break
        }
    }

    private func quit() {
        osdTask?.cancel()
        engine.stop()
        engine.detachDrawable()
        app.player = nil
        dismiss()
    }
}
