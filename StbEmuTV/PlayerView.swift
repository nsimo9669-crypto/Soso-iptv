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
    @State private var saveTask: Task<Void, Never>? = nil
    @State private var menuSel: Int = -1
    @State private var requestId = UUID()
    @State private var pendingResume: Double? = nil
    @FocusState private var focused: Bool

    private struct MenuOption {
        let id: String
        let title: String
        let value: String
    }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color.black
                VLCSurface(engine: engine)
                    .frame(width: geo.size.width, height: geo.size.height)

                // Bouton plein écran : reçoit OK et toutes les flèches
                Button {
                    activateSelected()
                } label: {
                    Color.clear
                        .contentShape(Rectangle())
                }
                .buttonStyle(BoutonSansEffet())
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
            startAutoSave()
        }
        .onDisappear {
            persistPosition()
            saveTask?.cancel()
            osdTask?.cancel()
            engine.stop()
            engine.detachDrawable()
        }
        .onReceive(engine.$started) { started in
            if started {
                loading = false
                errorMsg = ""
                if let r = pendingResume {
                    pendingResume = nil
                    engine.seek(to: r)
                }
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

    // MARK: Petit menu (s'affiche avec ▲, disparaît tout seul)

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
            return "▲ Menu · ▼ Options · OK Choisir · ◀ ▶ Chaîne · Échap Quitter"
        }
        if item.isLive {
            return "▲ Menu · ▼ Options · OK Choisir · Échap Quitter"
        }
        return "▲ Menu · ▼ Options · OK Choisir · ◀ ▶ Avance/Recul · Échap Quitter"
    }

    private var menuOptions: [MenuOption] {
        var out: [MenuOption] = []
        let key = item.resumeKey
        if !key.isEmpty {
            let r = app.resumePosition(for: key)
            if r > 10 {
                out.append(MenuOption(id: "resume", title: "REPRENDRE LA LECTURE", value: timeString(r)))
            }
        }
        out.append(MenuOption(id: "audio", title: "PISTE AUDIO",
                              value: engine.audioTrackName.isEmpty ? "AUTO" : engine.audioTrackName))
        if engine.subtitleCount > 0 {
            out.append(MenuOption(id: "subs", title: "SOUS-TITRES", value: engine.subtitleName))
        }
        out.append(MenuOption(id: "aspect", title: "FORMAT D'IMAGE", value: app.settings.aspectLabel))
        return out
    }

    private var menuOverlay: some View {
        let now = Date().timeIntervalSince1970
        let programs = menuPrograms
        let options = menuOptions
        let liveTitle = currentChannel?.name ?? osdTitle
        let currentProg = programs.first { $0.start <= now && now < $0.stop }
        let subLine: String = {
            if let c = currentProg { return "En cours : " + c.title }
            if let ch = currentChannel, let n = ch.epgNow { return epgClock(n.start) + " · " + n.title }
            return osdSub
        }()
        return VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                Text("🇫🇷").font(.system(size: 30))
                Text(liveTitle)
                    .font(.system(size: 40, weight: .semibold))
                    .foregroundColor(.white)
                    .lineLimit(1)
            }
            if !subLine.isEmpty {
                Text(subLine)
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
            VStack(alignment: .leading, spacing: 6) {
                ForEach(Array(options.enumerated()), id: \.offset) { i, opt in
                    let sel = i == menuSel
                    HStack(spacing: 12) {
                        Text(opt.title)
                            .font(.system(size: 21, weight: sel ? .bold : .semibold))
                            .foregroundColor(sel ? Color(hex: 0xFFFFFF) : Color(hex: 0xD7E5FF))
                        Spacer(minLength: 0)
                        Text(opt.value)
                            .font(.system(size: 21, weight: .semibold))
                            .foregroundColor(sel ? Color(hex: 0x7CE0FF) : Color(hex: 0xB9CDF5))
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(
                        RoundedRectangle(cornerRadius: 7)
                            .fill(sel ? Color.white.opacity(0.16) : Color.clear)
                            .overlay(RoundedRectangle(cornerRadius: 7)
                                .stroke(sel ? Color.white.opacity(0.7) : Color.clear, lineWidth: 2))
                    )
                }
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

    private func timeString(_ s: Double) -> String {
        let total = max(0, Int(s))
        let h = total / 3600
        let m = (total % 3600) / 60
        let sec = total % 60
        if h > 0 { return String(format: "%d:%02d:%02d", h, m, sec) }
        return String(format: "%02d:%02d", m, sec)
    }

    private func showOsdTemporarily(seconds: Double = 8) {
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
                    self.menuSel = -1
                }
            }
        }
    }

    @State private var osdTaskToken = UUID()

    private func hideOsd() {
        osdTask?.cancel()
        showOsd = false
        menuSel = -1
    }

    private func toggleMenu() {
        if showOsd {
            hideOsd()
        } else {
            if let ch = currentChannel { app.loadEpgIfNeeded(ch) }
            menuSel = -1
            showOsdTemporarily(seconds: 10)
        }
    }

    // MARK: Options du lecteur

    private func activateSelected() {
        let options = menuOptions
        if showOsd {
            if menuSel < 0 {
                // Premier OK : on entre dans les options pour pouvoir tout régler.
                if let ch = currentChannel { app.loadEpgIfNeeded(ch) }
                menuSel = 0
                showOsdTemporarily(seconds: 12)
            } else if menuSel < options.count {
                triggerOption(options[menuSel].id)
            }
        } else {
            engine.toggle()
        }
    }

    private func triggerOption(_ id: String) {
        switch id {
        case "resume":
            let r = app.resumePosition(for: item.resumeKey)
            if r > 0 { engine.seek(to: r) }
            hideOsd()
        case "audio":
            engine.cycleAudio()
            showOsdTemporarily(seconds: 10)
        case "subs":
            engine.cycleSubtitle()
            showOsdTemporarily(seconds: 10)
        case "aspect":
            app.cycleSetting("reg_aspect")
            loading = true
            engine.reopen(settings: app.settings)
            showOsdTemporarily(seconds: 10)
        default:
            break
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
                engine.open(url: direct.absoluteString, headers: [:], live: item.isLive, settings: app.settings)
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
                        self.engine.open(url: s.url, headers: s.headers, live: self.item.isLive, settings: self.app.settings)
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
        let requested = idx
        let req = UUID()
        requestId = req
        let payload = CatalogItem(id: ch.id, name: ch.title, cmd: ch.cmd)
        let section = ch.section
        // L'ancienne chaîne continue pendant la résolution du nouveau lien
        // (préchargé pour les voisines) : le passage est quasi immédiat.
        Task {
            let stream = await app.resolveStream(section: section, item: payload)
            DispatchQueue.main.async {
                guard requested == self.idx, self.requestId == req else { return }
                guard let s = stream else {
                    self.loading = false
                    self.engine.stop()
                    self.errorMsg = "Flux indisponible : " + ch.title
                    return
                }
                self.engine.open(url: s.url, headers: s.headers, live: true, settings: self.app.settings)
                self.armTimeout(req)
                self.prefetchNeighbours()
            }
        }
        if let tv = currentChannel { app.loadEpgIfNeeded(tv) }
    }

    private func prefetchNeighbours() {
        guard channels.count > 2 else { return }
        let items = [channels[(idx + 1) % channels.count], channels[(idx - 1 + channels.count) % channels.count]]
            .map { CatalogItem(id: $0.id, name: $0.title, cmd: $0.cmd) }
        app.prefetchItems(items, section: "tv")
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
        menuSel = -1
        loadCurrent()
        showOsdTemporarily(seconds: 4)
    }

    private func handle(_ dir: MoveCommandDirection) {
        let optionCount = menuOptions.count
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
            if !showOsd {
                toggleMenu()
            } else if menuSel > 0 {
                menuSel -= 1
                showOsdTemporarily(seconds: 10)
            } else if menuSel == 0 {
                menuSel = -1
                showOsdTemporarily(seconds: 10)
            } else {
                hideOsd()
            }
        case .down:
            if showOsd {
                menuSel = min(optionCount - 1, menuSel + 1)
                showOsdTemporarily(seconds: 10)
            }
        default:
            break
        }
    }

    private func quit() {
        persistPosition()
        saveTask?.cancel()
        osdTask?.cancel()
        engine.stop()
        engine.detachDrawable()
        app.player = nil
        dismiss()
    }

    // MARK: Reprise de lecture (VOD / séries)

    private func startAutoSave() {
        saveTask?.cancel()
        saveTask = Task {
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 5_000_000_000)
                if Task.isCancelled { break }
                await MainActor.run { self.persistPosition() }
            }
        }
    }

    private func persistPosition() {
        let key = item.resumeKey
        guard !key.isEmpty, engine.started, engine.isPlaying else { return }
        let p = engine.position
        if p > 15 {
            app.saveResume(for: key, seconds: p)
        }
    }
}
