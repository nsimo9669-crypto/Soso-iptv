import SwiftUI

/// Variantes d'une même chaîne (même nom dans le bouquet) : le secours
/// automatique les essaie l'une après l'autre quand le flux échoue ou gèle.
private final class VariantesChaine {
    private var items: [PlayerChannel] = []
    private var index = 0

    func definir(courante: PlayerChannel, autres: [PlayerChannel]) {
        items = [courante] + autres
        index = 0
    }

    func suivante() -> PlayerChannel? {
        guard !items.isEmpty else { return nil }
        let c = items[index % items.count]
        index += 1
        return c
    }
}

struct PlayerView: View {
    @EnvironmentObject var app: AppModel
    @State private var item: PlayItem

    init(item: PlayItem) {
        _item = State(initialValue: item)
    }

    @StateObject private var engine = Lecteur()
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
    @State private var variantes = VariantesChaine()
    @State private var essaisResolution: Int = 0
    @State private var pendingResume: Double? = nil
    @State private var son: Bool = false
    /// Choix de reprise pour un film / un épisode : rien ne démarre avant.
    @State private var repriseDialog: Bool = false
    @State private var repriseCible: Double = 0
    /// Bouton choisi dans le dialogue de reprise (0 = reprendre, 1 = début).
    @State private var repriseSel: Int = 0
    @State private var osdTaskToken = UUID()
    /// Enchaînement automatique de l'épisode suivant.
    @State private var nextEnAttente: EpisodeRef? = nil
    @State private var nextCountdown: Int = 0
    @State private var nextTask: Task<Void, Never>? = nil
    @State private var endTask: Task<Void, Never>? = nil
    /// Dernière chaîne regardée (touche « chaîne précédente » du menu).
    @State private var chainePrecedente: Int? = nil
    private let compterAvantSuite = 10
    // Chaîne qui ne démarre pas : rond de chargement et nouvel essai chaque seconde.
    @State private var montreRond = false
    @State private var essaisSansSucces = 0
    @State private var demarrageVu = 0
    /// 2.57 : dernier compteur de blocages vu (gel d'une chaîne déjà démarrée).
    @State private var stallsVu = 0
    /// 2.56 : anti-rebond du zap — les flèches qui se répètent à moins de
    /// 0,25 s ne sautent qu'une fois : la zapette ne défile plus plusieurs
    /// chaînes d'un coup quand on appuie un peu fort.
    @State private var dernierZap = Date.distantPast
    @State private var dernierOuverture = Date.distantPast
    @State private var relanceBoucle: Task<Void, Never>? = nil

    private struct MenuOption {
        let id: String
        let title: String
        let value: String
    }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color.black
                SurfaceLecteur(engine: engine)
                    .frame(width: geo.size.width, height: geo.size.height)

                // 2.58 : plus de rond de chargement. Pendant un changement de
                // chaîne, l'image de la précédente reste affichée jusqu'à ce
                // que la nouvelle soit prête (permutation dans Lecteur.tic).

                if !errorMsg.isEmpty {
                    VStack(spacing: 10) {
                        Text(errorMsg)
                            .font(.system(size: 32, weight: .semibold))
                            .foregroundColor(.white)
                            .multilineTextAlignment(.center)
                        Text("Échap pour quitter")
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundColor(Color(hex: 0xB6C1D2))
                    }
                    .padding(34)
                    .background(RoundedRectangle(cornerRadius: 14).fill(Color.black.opacity(0.72)))
                    .padding(.horizontal, 140)
                }

                if showOsd && errorMsg.isEmpty {
                    bannerOverlay
                }

                if repriseDialog {
                    reprisePrompt
                }

                if let suite = nextEnAttente {
                    nextEpisodePrompt(suite)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .ignoresSafeArea()
        .navigationSonore(alternance: son,
                          onSelect: {
                              if repriseDialog {
                                  validerChoixReprise()
                              } else if nextEnAttente != nil {
                                  demarrerEpisodeEnAttente()
                              } else {
                                  activateSelected()
                              }
                          },
                          onMove: { dir in
                              if repriseDialog {
                                  moveReprise(dir)
                              } else if nextEnAttente == nil {
                                  handle(dir)
                              }
                          })
        .onPlayPauseCommand { if !repriseDialog && nextEnAttente == nil { engine.toggle() } }
        .onExitCommand {
            if nextEnAttente != nil {
                annulerEpisodeSuivant()
            } else {
                quit()
            }
        }
        .onAppear {
            start()
            startAutoSave()
            startEndWatcher()
            demarrerBoucleRelance()
            // Relance automatique du moteur : il redemande un lien frais à
            // chaque tentative tant que la chaîne ne joue pas.
            engine.resolveFresh = { await resoudreFrais() }
        }
        .onDisappear {
            persistPosition()
            saveTask?.cancel()
            osdTask?.cancel()
            nextTask?.cancel()
            endTask?.cancel()
            relanceBoucle?.cancel()
            engine.stop()
            engine.detachDrawable()
        }
        .onReceive(engine.$started) { started in
            if started {
                loading = false
                errorMsg = ""
                if montreRond { withAnimation(.easeOut(duration: 0.2)) { montreRond = false } }
                if let r = pendingResume {
                    pendingResume = nil
                    engine.seek(to: r)
                }
            }
        }
        .onReceive(engine.$demarrage) { _ in
            if engine.demarrage != demarrageVu {
                essaisSansSucces = 0
                if montreRond { withAnimation(.easeOut(duration: 0.2)) { montreRond = false } }
            }
        }
        .onReceive(engine.$failure) { f in
            // Direct : jamais de message d'erreur, la boucle de relance réessaie
            // chaque seconde. VOD / épisode : message conservé.
            if let f = f, !engine.started, channels.isEmpty {
                loading = false
                errorMsg = f
            }
        }
    }

    // MARK: Reprise de lecture (VOD / épisodes)

    private var reprisePrompt: some View {
        VStack(spacing: 26) {
            Text(item.resumeKey.isEmpty ? "Lecture ?" : "Reprendre la lecture ?")
                .font(.system(size: 40, weight: .bold))
                .foregroundColor(.white)
            Text(item.title)
                .font(.system(size: 26, weight: .semibold))
                .foregroundColor(.white.opacity(0.82))
                .lineLimit(2)
                .multilineTextAlignment(.center)
            if !item.resumeKey.isEmpty, repriseCible > 10 {
                Text("Position détectée : \(timeString(repriseCible))")
                    .font(.system(size: 22, weight: .medium))
                    .foregroundColor(Color(hex: 0xC9D2DF))
            } else {
                Text("Lecture depuis le début.")
                    .font(.system(size: 22, weight: .medium))
                    .foregroundColor(.white.opacity(0.6))
            }
            HStack(spacing: 30) {
                boutonReprise("REPRENDRE À \(timeString(repriseCible))",
                              symbole: "play.fill", choisi: repriseSel == 0)
                boutonReprise("DEPUIS LE DÉBUT", symbole: "backward.end.fill",
                              choisi: repriseSel == 1)
            }
            Text("◀ ▶ pour choisir  ·  OK pour valider")
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(.white.opacity(0.55))
        }
        .padding(52)
        .background(RoundedRectangle(cornerRadius: 24).fill(Color.black.opacity(0.86)))
        .overlay(RoundedRectangle(cornerRadius: 24).stroke(Color.white.opacity(0.18), lineWidth: 1))
    }

    /// Un bouton du dialogue de reprise : celui qui est choisi est blanc avec
    /// un liseré doré épais et légèrement agrandi, l'autre reste bleu foncé.
    /// Le curseur est ainsi visible en permanence sur l'un des deux boutons.
    private func boutonReprise(_ titre: String, symbole: String, choisi: Bool) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbole)
                .font(.system(size: 24, weight: .heavy))
            Text(titre)
                .font(.system(size: 24, weight: .bold))
                .lineLimit(1)
        }
        .foregroundColor(choisi ? Color(hex: 0x14171C) : .white.opacity(0.85))
        .padding(.horizontal, 30)
        .padding(.vertical, 18)
        .background(
            RoundedRectangle(cornerRadius: 12).fill(choisi ? Color.white : Color(hex: 0x3A6EA5))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(choisi ? Color(hex: 0xE0A94A) : Color.white.opacity(0.25),
                        lineWidth: choisi ? 5 : 1.5)
        )
        .scaleEffect(choisi ? 1.06 : 1.0)
        .shadow(color: Color(hex: 0xE0A94A).opacity(choisi ? 0.45 : 0), radius: 14)
        .animation(.easeOut(duration: 0.12), value: choisi)
    }

    private func moveReprise(_ dir: MoveCommandDirection) {
        switch dir {
        case .left, .up:
            repriseSel = max(0, repriseSel - 1)
        case .right, .down:
            repriseSel = min(1, repriseSel + 1)
        default:
            break
        }
    }

    private func validerChoixReprise() {
        validerReprise(repriseSel == 0)
    }

    private func validerReprise(_ reprendre: Bool) {
        if !reprendre {
            app.clearResume(for: item.resumeKey)
            repriseCible = 0
        }
        repriseDialog = false
        lancerFlux()
        showOsdTemporarily(seconds: dureeOsd())
    }

    private func dureeOsd() -> Double {
        Double(max(3, min(7, app.settings.osdHide)))
    }

    // MARK: Bandeau moderne (calqué sur la maquette, sans message de chargement)

    private var currentChannel: TVChannel? {
        guard !channels.isEmpty, idx >= 0, idx < channels.count else { return nil }
        let id = channels[idx].id
        return app.channels.first { $0.id == id }
    }

    private var menuPrograms: [EPGProgram] {
        guard let ch = currentChannel else { return [] }
        let now = Date().timeIntervalSince1970
        return Array(app.epgFor(ch).filter { $0.stop > now }.prefix(3))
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
        if item.isLive, let prev = chainePrecedente, channels.indices.contains(prev), prev != idx {
            out.append(MenuOption(id: "prec", title: "CHAÎNE PRÉCÉDENTE", value: channels[prev].title))
        }
        let key = item.resumeKey
        if !key.isEmpty {
            let r = app.resumePosition(for: key)
            if r > 10 {
                out.append(MenuOption(id: "resume", title: "REPRENDRE", value: timeString(r)))
            }
        }
        out.append(MenuOption(id: "audio", title: "PISTE AUDIO",
                              value: engine.audioTrackName.isEmpty ? "AUTO" : engine.audioTrackName))
        if engine.subtitleCount > 0 {
            out.append(MenuOption(id: "subs", title: "SOUS-TITRES", value: engine.subtitleName))
        }
        out.append(MenuOption(id: "aspect", title: "FORMAT", value: app.settings.aspectLabel))
        return out
    }

    private var bannerOverlay: some View {
        TimelineView(.periodic(from: Date(), by: 1)) { context in
            banniere(now: context.date.timeIntervalSince1970, date: context.date)
        }
    }

    @ViewBuilder
    private func banniere(now: TimeInterval, date: Date) -> some View {
        let options = menuOptions
        let programs = menuPrograms
        let prog = programs.first { $0.start <= now && now < $0.stop } ?? programs.first
        let suivant: EPGProgram? = {
            guard let p = prog else { return nil }
            return programs.first { $0.start >= p.stop }
        }()
        let liveTitle = currentChannel?.name ?? osdTitle
        let numero = String(format: "%03d", idx + 1)

        VStack(spacing: 0) {
            HStack {
                Spacer()
                if item.isLive {
                    liveBadge
                }
            }
            .padding(.horizontal, 40)
            .padding(.top, 34)

            Spacer(minLength: 0)

            VStack(spacing: 18) {
                // Pastilles d'actions (les options réelles du lecteur)
                HStack(spacing: 14) {
                    ForEach(Array(options.enumerated()), id: \.offset) { i, opt in
                        pastille(titre: opt.title, valeur: opt.value, actif: i == menuSel)
                    }
                    Spacer(minLength: 0)
                    Text(menuHint)
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(.white.opacity(0.55))
                        .lineLimit(1)
                }

                // Carte principale
                HStack(alignment: .center, spacing: 24) {
                    logoTile(liveTitle)

                    VStack(alignment: .leading, spacing: 9) {
                        HStack(spacing: 12) {
                            if item.isLive {
                                Text(numero)
                                    .font(.system(size: 32, weight: .heavy))
                                    .foregroundColor(Color(hex: 0x74AFC9))
                                    .monospacedDigit()
                            }
                            Text(liveTitle)
                                .font(.system(size: 40, weight: .bold))
                                .foregroundColor(.white)
                                .lineLimit(1)
                            badgeHD(liveTitle)
                            if !item.isLive, !osdSub.isEmpty {
                                Text(osdSub)
                                    .font(.system(size: 20, weight: .semibold))
                                    .foregroundColor(.white.opacity(0.65))
                                    .lineLimit(1)
                            }
                        }

                        if item.isLive {
                            if let p = prog {
                                HStack(spacing: 10) {
                                    Image(systemName: "play.fill")
                                        .font(.system(size: 19))
                                        .foregroundColor(Color(hex: 0x93C0D2))
                                    Text(p.title)
                                        .font(.system(size: 27, weight: .semibold))
                                        .foregroundColor(.white)
                                        .lineLimit(1)
                                }
                                barreProgression(ratio: p.stop > p.start ?
                                    min(1, max(0, (now - p.start) / (p.stop - p.start))) : 0)
                                HStack(spacing: 12) {
                                    Text("\(epgClock(p.start)) – \(epgClock(p.stop))")
                                        .font(.system(size: 18, weight: .semibold))
                                        .foregroundColor(.white.opacity(0.78))
                                        .monospacedDigit()
                                    Spacer(minLength: 0)
                                    if p.stop > now {
                                        Image(systemName: "clock")
                                            .font(.system(size: 16, weight: .semibold))
                                            .foregroundColor(.white.opacity(0.75))
                                        Text("\(max(1, Int(ceil((p.stop - now) / 60)))) min restantes")
                                            .font(.system(size: 18, weight: .semibold))
                                            .foregroundColor(.white.opacity(0.8))
                                            .monospacedDigit()
                                    }
                                }
                                HStack(spacing: 10) {
                                    Image(systemName: "forward.end.fill")
                                        .font(.system(size: 15))
                                        .foregroundColor(.white.opacity(0.65))
                                    Text(suivant.map { "Suivant : \(epgClock($0.start))  \($0.title)" } ?? "Suivant : —")
                                        .font(.system(size: 20, weight: .medium))
                                        .foregroundColor(.white.opacity(0.78))
                                        .lineLimit(1)
                                }
                            } else {
                                Text(osdSub.isEmpty ? "Programme en cours…" : osdSub)
                                    .font(.system(size: 24, weight: .semibold))
                                    .foregroundColor(.white.opacity(0.82))
                                    .lineLimit(1)
                            }
                        } else {
                            // Film / épisode : position et durée.
                            barreProgression(ratio: engine.duration > 0 ?
                                min(1, max(0, engine.position / engine.duration)) : 0)
                            HStack(spacing: 12) {
                                Text(timeString(engine.position))
                                    .font(.system(size: 18, weight: .semibold))
                                    .foregroundColor(.white.opacity(0.8))
                                    .monospacedDigit()
                                Spacer(minLength: 0)
                                if engine.duration > 0 {
                                    Text("-" + timeString(max(0, engine.duration - engine.position)))
                                        .font(.system(size: 18, weight: .semibold))
                                        .foregroundColor(.white.opacity(0.8))
                                        .monospacedDigit()
                                }
                            }
                        }
                    }

                    Spacer(minLength: 12)

                    VStack(alignment: .trailing, spacing: 7) {
                        Text(hourText(date))
                            .font(.system(size: 52, weight: .light))
                            .foregroundColor(.white)
                            .monospacedDigit()
                        Text(dateText(date))
                            .font(.system(size: 19, weight: .medium))
                            .foregroundColor(.white.opacity(0.7))
                        HStack(spacing: 8) {
                            miniBadge("FHD")
                            if item.isLive { miniBadge("Dolby Digital+") }
                        }
                        HStack(spacing: 8) {
                            barresSignal(engine.started ? 4 : (engine.isBuffering ? 2 : 1))
                            Text("Qualité : \(qualiteLabel)")
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundColor(Color(hex: 0x9CC4D8))
                        }
                    }
                    .frame(width: 210, alignment: .trailing)
                }
                .padding(.horizontal, 26)
                .padding(.vertical, 22)
                .background(
                    RoundedRectangle(cornerRadius: 24)
                        .fill(LinearGradient(colors: [Color.black.opacity(0.78), Color(hex: 0x161A20).opacity(0.72)],
                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 24)
                        .stroke(Color.white.opacity(0.16), lineWidth: 1)
                )
            }
            .padding(.horizontal, 40)
            .padding(.bottom, 34)
        }
        .allowsHitTesting(false)
    }

    private var liveBadge: some View {
        HStack(spacing: 10) {
            Image(systemName: "tv")
                .font(.system(size: 20, weight: .semibold))
            Text("LIVE TV")
                .font(.system(size: 21, weight: .heavy))
                .kerning(0.5)
            Circle()
                .fill(Color(hex: 0x5F9E78))
                .frame(width: 11, height: 11)
        }
        .foregroundColor(.white)
        .padding(.horizontal, 20).padding(.vertical, 12)
        .background(Color.black.opacity(0.62), in: Capsule())
        .overlay(Capsule().stroke(Color.white.opacity(0.18), lineWidth: 1))
    }

    private func pastille(titre: String, valeur: String, actif: Bool) -> some View {
        HStack(spacing: 10) {
            Text(titre)
                .font(.system(size: 17, weight: actif ? .bold : .semibold))
            Text(valeur)
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(actif ? Color(hex: 0x161A21).opacity(0.85) : Color(hex: 0x9FBEDA))
        }
        .foregroundColor(actif ? Color(hex: 0x161A21) : .white.opacity(0.9))
        .padding(.horizontal, 18).padding(.vertical, 11)
        .background(
            Capsule().fill(actif ? Color(hex: 0x74AFC9) : Color.black.opacity(0.62))
        )
        .overlay(
            Capsule().stroke(actif ? Color.white : Color(hex: 0x74AFC9).opacity(0.5), lineWidth: actif ? 2 : 1)
        )
    }

    private func logoTile(_ titre: String) -> some View {
        let logo = currentChannel?.logo
        return ZStack {
            RoundedRectangle(cornerRadius: 16).fill(Color.white.opacity(0.08))
            if let logo, !logo.isEmpty {
                CachedImage(url: logo)
                    .frame(width: 150, height: 122)
                    .clipped()
            } else {
                ZStack {
                    LinearGradient(colors: paletteColors(titre), startPoint: .topLeading, endPoint: .bottomTrailing)
                    Text(initiales(titre))
                        .font(.system(size: 40, weight: .heavy))
                        .foregroundColor(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .padding(8)
                }
                .frame(width: 150, height: 122)
            }
        }
        .frame(width: 156, height: 130)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.white.opacity(0.22), lineWidth: 1.5))
    }

    private func initiales(_ texte: String) -> String {
        let mots = texte.split(separator: " ").prefix(3)
        let lettres = mots.compactMap { $0.first }.map(String.init).joined()
        return lettres.isEmpty ? "TV" : lettres.uppercased()
    }

    @ViewBuilder
    private func badgeHD(_ titre: String) -> some View {
        let upper = titre.uppercased()
        let label: String? = upper.contains("4K") || upper.contains("UHD") ? "4K"
            : (upper.contains("FHD") ? "FHD" : (upper.contains("HD") ? "HD" : nil))
        if let label {
            Text(label)
                .font(.system(size: 15, weight: .heavy))
                .foregroundColor(Color(hex: 0x74AFC9))
                .padding(.horizontal, 9).padding(.vertical, 4)
                .overlay(RoundedRectangle(cornerRadius: 5).stroke(Color(hex: 0x74AFC9), lineWidth: 1.5))
        }
    }

    private func barreProgression(ratio: Double) -> some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.18))
                LinearGradient(colors: [Color(hex: 0x6FAEC4), Color(hex: 0x74AFC9)],
                               startPoint: .leading, endPoint: .trailing)
                    .frame(width: max(8, geo.size.width * min(max(ratio, 0), 1)))
                    .clipShape(Capsule())
            }
        }
        .frame(height: 8)
    }

    private func miniBadge(_ texte: String) -> some View {
        Text(texte)
            .font(.system(size: 14, weight: .heavy))
            .foregroundColor(.white.opacity(0.9))
            .padding(.horizontal, 9).padding(.vertical, 4)
            .overlay(RoundedRectangle(cornerRadius: 5).stroke(Color.white.opacity(0.35), lineWidth: 1))
    }

    private func barresSignal(_ n: Int) -> some View {
        HStack(alignment: .bottom, spacing: 3) {
            ForEach(0..<4, id: \.self) { i in
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(i < n ? Color(hex: 0x5F9E78) : Color.white.opacity(0.25))
                    .frame(width: 5, height: CGFloat(6 + i * 4))
            }
        }
    }

    private var qualiteLabel: String {
        let n = engine.started ? 4 : (engine.isBuffering ? 2 : 1)
        switch n {
        case 4: return "Excellente"
        case 3: return "Bonne"
        case 2: return "Moyenne"
        default: return "Faible"
        }
    }

    private var dateFormatterJour: DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: "fr_FR")
        f.dateFormat = "EEE d MMM"
        return f
    }

    private func hourText(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "fr_FR")
        f.dateFormat = "HH:mm"
        return f.string(from: d)
    }

    private func dateText(_ d: Date) -> String {
        dateFormatterJour.string(from: d)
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
            showOsdTemporarily(seconds: max(10, dureeOsd()))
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
        case "prec":
            reviensChainePrecedente()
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
        // Film / épisode avec un point de reprise : on demande à l'utilisateur
        // s'il reprend là où il en était ou s'il repart du début.
        if channels.isEmpty, !item.isLive {
            let key = item.resumeKey
            let r = key.isEmpty ? 0 : app.resumePosition(for: key)
            if r > 10 {
                repriseCible = r
                if item.reprendreDirect {
                    lancerFlux()
                    showOsdTemporarily(seconds: 5)
                    return
                }
                repriseSel = 0
                repriseDialog = true
                showOsdTemporarily(seconds: 5)
                return
            }
        }
        lancerFlux()
        showOsdTemporarily(seconds: 5)
    }

    private func lancerFlux() {
        if channels.isEmpty {
            loading = true
            errorMsg = ""
            if let direct = item.directURL {
                let req = UUID()
                requestId = req
                engine.open(url: direct.absoluteString, headers: [:], live: item.isLive, settings: app.settings)
                if repriseCible > 5, !item.isLive { pendingResume = repriseCible }
                armTimeout(req)
            } else if let payload = item.item {
                let req = UUID()
                requestId = req
                let cible = repriseCible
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
                        if cible > 5, !self.item.isLive { self.pendingResume = cible }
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
    }

    private func loadCurrent() {
        guard idx >= 0, idx < channels.count else { return }
        let ch = channels[idx]
        osdTitle = ch.title
        osdSub = ch.subtitle
        loading = true
        errorMsg = ""
        demarrageVu = engine.demarrage
        stallsVu = engine.stalls
        essaisSansSucces = 0
        dernierOuverture = Date()
        if montreRond { withAnimation(.easeOut(duration: 0.2)) { montreRond = false } }
        let requested = idx
        let req = UUID()
        requestId = req
        let payload = CatalogItem(id: ch.id, name: ch.title, cmd: ch.cmd)
        let section = ch.section
        let titreNorm = AppModel.normaliserTitre(ch.title)
        let autres = channels.filter { $0.id != ch.id && AppModel.normaliserTitre($0.title) == titreNorm }
        variantes.definir(courante: ch, autres: Array(autres.prefix(3)))
        // L'ancienne chaîne continue jusqu'à ce que le nouveau flux soit prêt :
        // aucun message de chargement ne s'affiche pendant le passage.
        Task {
            let stream = await app.resolveStream(section: section, item: payload)
            DispatchQueue.main.async {
                guard requested == self.idx, self.requestId == req else { return }
                guard let s = stream else {
                    // Pas de lien pour l'instant : la boucle de relance réessaie
                    // chaque seconde (aucun message d'erreur à l'écran).
                    self.loading = false
                    return
                }
                self.essaisResolution = 0
                self.engine.open(url: s.url, headers: s.headers, live: true, settings: self.app.settings)
                self.dernierOuverture = Date()
                self.armTimeout(req)
                self.prefetchNeighbours()
            }
        }
        if let tv = currentChannel { app.loadEpgIfNeeded(tv) }
    }

    private func prefetchNeighbours() {
        guard channels.count > 1 else { return }
        // Zero-Wait Zapping : Pré-résolution immédiate des chaînes adjacentes
        let nextCh = channels[(idx + 1) % channels.count]
        let prevCh = channels[(idx - 1 + channels.count) % channels.count]
        let items = [nextCh, prevCh].map { CatalogItem(id: $0.id, name: $0.title, cmd: $0.cmd) }
        app.prefetchItems(items, section: "tv")
    }

    private func armTimeout(_ req: UUID) {
        Task {
            try? await Task.sleep(nanoseconds: 14_000_000_000)
            await MainActor.run {
                guard self.requestId == req, self.loading, !self.engine.started else { return }
                self.loading = false
                if self.channels.isEmpty {
                    self.errorMsg = self.engine.failure ?? "Impossible de lire ce flux."
                }
            }
        }
    }

    /// Relance la résolution du flux courant après un échec passager.
    private func relancerPlusTard(_ delai: Double, _ req: UUID) {
        Task {
            try? await Task.sleep(nanoseconds: UInt64(delai * 1_000_000_000))
            await MainActor.run {
                guard self.requestId == req, self.app.player != nil else { return }
                self.loadCurrent()
            }
        }
    }

    /// Lien frais pour le secours automatique (jamais le cache) : d'abord la
    /// chaîne demandée, puis la version suivante de la même chaîne.
    private func resoudreFrais() async -> ResolvedStream? {
        if channels.isEmpty {
            if let direct = item.directURL {
                return ResolvedStream(url: direct.absoluteString, headers: [:])
            }
            if let payload = item.item {
                return await app.resolveStream(section: item.section, item: payload, force: true)
            }
            return nil
        }
        guard let ch = variantes.suivante() else { return nil }
        let payload = CatalogItem(id: ch.id, name: ch.title, cmd: ch.cmd)
        return await app.resolveStream(section: ch.section, item: payload, force: true)
    }

    private func zap(_ dir: Int) {
        guard channels.count > 1 else { return }
        guard Date().timeIntervalSince(dernierZap) >= 0.25 else { return }
        dernierZap = Date()
        chainePrecedente = idx
        idx = (idx + dir + channels.count) % channels.count
        menuSel = -1
        loadCurrent()
        showOsdTemporarily(seconds: 4)
    }

    /// Retour sur la chaîne regardée juste avant (aller-retour rapide).
    private func reviensChainePrecedente() {
        guard let prev = chainePrecedente, channels.indices.contains(prev), prev != idx else { return }
        let actuel = idx
        idx = prev
        chainePrecedente = actuel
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
                // Premier HAUT : Affiche le bandeau
                toggleMenu()
            } else if menuSel == -1 {
                // Deuxième HAUT : Entre dans le menu d'options
                menuSel = 0
                showOsdTemporarily(seconds: 15)
            } else if menuSel > 0 {
                menuSel -= 1
                showOsdTemporarily(seconds: 15)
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
        nextTask?.cancel()
        endTask?.cancel()
        relanceBoucle?.cancel()
        engine.stop()
        engine.detachDrawable()
        // Fermer par l'état (la feuille plein écran est pilotée par app.player) :
        // un dismiss() en plus pouvait laisser la navigation sans focus.
        app.player = nil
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

    // MARK: - Chaîne qui ne démarre pas (nouvel essai chaque seconde + rond)

    private func demarrerBoucleRelance() {
        relanceBoucle?.cancel()
        relanceBoucle = Task {
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                if Task.isCancelled { return }
                await MainActor.run { self.tenterRelance() }
            }
        }
    }

    /// Direct uniquement : tant que l'image de la chaîne demandée n'est pas
    /// partie, on retente toutes les secondes. Le rond n'apparaît qu'après
    /// deux échecs et disparaît dès que ça marche.
    private func tenterRelance() {
        guard app.player != nil, !repriseDialog, !channels.isEmpty else { return }
        guard idx >= 0, idx < channels.count else { return }
        if engine.demarrage != demarrageVu {
            essaisSansSucces = 0
            if montreRond { withAnimation(.easeOut(duration: 0.2)) { montreRond = false } }
            return
        }
        // 2.57 : chaîne déjà démarrée puis gelée (position figée plus de 6 s
        // alors que VLC se croit en lecture) : on relance sans attendre.
        // Le garde-fou « position > 1 » évite de relancer un flux dont VLC
        // n'expose pas de position (temps resté à 0).
        if engine.stalls != stallsVu {
            stallsVu = engine.stalls
            if engine.position > 1 {
                essaisSansSucces = 0
                dernierOuverture = .distantPast
            }
        }
        // 2.57 : laisser à la chaîne le temps de s'ouvrir (connexion au
        // portail + première image) avant de relancer. Avant, 0,9 s : le flux
        // était coupé puis rouvert chaque seconde, et une chaîne qui met 2 s à
        // afficher sa première image ne démarrait jamais — c'était la cause
        // principale des coupures au changement de chaîne.
        let ecoule = Date().timeIntervalSince(dernierOuverture)
        let delai = essaisSansSucces == 0 ? 3.5 : 3.0
        // 2.58 : zapping instantané — pendant qu'une nouvelle chaîne se charge
        // en arrière-plan (l'ancienne reste à l'écran), on ne relance rien.
        // 2.58 : plus de rond de chargement du tout : l'image de la chaîne
        // précédente reste affichée jusqu'à la permutation.
        if engine.enPrechargement || ecoule < delai { return }
        essaisSansSucces += 1
        let ch = channels[idx]
        let payload = CatalogItem(id: ch.id, name: ch.title, cmd: ch.cmd)
        // 2.57b : lien frais (force) dès la PREMIÈRE relance. Le lien joué
        // vient souvent de la liste de chaînes gardée sur disque, dont le
        // play_token a expiré : sans forcer tout de suite, la relance rejouait
        // le même lien mort et le rond tournait plusieurs secondes de plus.
        let forcer = essaisSansSucces <= 2 || essaisSansSucces % 2 == 0
        let req = UUID()
        requestId = req
        dernierOuverture = Date()
        Task {
            let stream = await app.resolveStream(section: ch.section, item: payload, force: forcer)
            DispatchQueue.main.async {
                guard self.requestId == req, self.app.player != nil else { return }
                guard self.idx >= 0, self.idx < self.channels.count,
                      self.channels[self.idx].id == ch.id else { return }
                guard self.engine.demarrage == self.demarrageVu else { return }
                if let s = stream {
                    self.engine.open(url: s.url, headers: s.headers, live: true, settings: self.app.settings)
                    self.dernierOuverture = Date()
                }
            }
        }
    }

    private func persistPosition() {
        let key = item.resumeKey
        guard !key.isEmpty, engine.started else { return }
        let p = engine.position
        let d = engine.duration
        // Film ou épisode terminé : la reprise est effacée (il sera relu
        // depuis le début la prochaine fois).
        if d > 60, p >= d * 0.97 {
            app.clearResume(for: key)
            return
        }
        if p > 15 {
            app.noteLecture(item, position: p, duree: d)
        }
    }

    // MARK: - Enchaînement automatique des épisodes

    private func startEndWatcher() {
        endTask?.cancel()
        endTask = Task {
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                if Task.isCancelled { return }
                await MainActor.run { self.verifierFinEpisode() }
            }
        }
    }

    /// Dernières secondes de l'épisode : propose et lance le suivant.
    private func verifierFinEpisode() {
        guard !item.isLive, item.episodeSuivant != nil, nextEnAttente == nil, !repriseDialog else { return }
        guard engine.started else { return }
        if engine.ended {
            programmerEpisodeSuivant()
            return
        }
        guard !engine.isPlaying else { return }
        let d = engine.duration
        guard d > 60 else { return }
        guard engine.position >= d - 2.5 else { return }
        programmerEpisodeSuivant()
    }

    private func programmerEpisodeSuivant() {
        guard let suivant = item.episodeSuivant else { return }
        nextEnAttente = suivant.ref
        nextCountdown = compterAvantSuite
        nextTask?.cancel()
        nextTask = Task {
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                if Task.isCancelled { return }
                await MainActor.run {
                    guard self.nextEnAttente != nil else { return }
                    if self.nextCountdown > 1 {
                        self.nextCountdown -= 1
                    } else {
                        self.demarrerEpisodeEnAttente()
                    }
                }
            }
        }
    }

    private func annulerEpisodeSuivant() {
        nextTask?.cancel()
        nextTask = nil
        nextEnAttente = nil
        nextCountdown = 0
    }

    private func demarrerEpisodeEnAttente() {
        nextTask?.cancel()
        nextTask = nil
        guard let suivant = item.episodeSuivant else {
            nextEnAttente = nil
            nextCountdown = 0
            return
        }
        nextEnAttente = nil
        nextCountdown = 0
        let ancienneCle = item.resumeKey
        if !ancienneCle.isEmpty { app.clearResume(for: ancienneCle) }
        let ep = suivant.ref.episode
        var p = PlayItem(title: ep.title, subtitle: item.seriesName, isLive: false,
                         section: "series",
                         item: CatalogItem(id: ep.id, name: ep.title, cmd: ep.cmd, streamId: ep.streamId))
        p.seriesName = item.seriesName
        p.episodes = item.episodes
        p.episodeIndex = suivant.index
        engine.stop()
        item = p
        repriseCible = 0
        pendingResume = nil
        repriseDialog = false
        errorMsg = ""
        loading = true
        let r = app.resumePosition(for: p.resumeKey)
        if r > 10 { repriseCible = r }
        lancerFlux()
        showOsdTemporarily(seconds: 5)
    }

    private func nextEpisodePrompt(_ suite: EpisodeRef) -> some View {
        // Calculs sortis de la vue : le vérificateur de types SwiftUI ne sait
        // pas inférer un mélange Int/Double/CGFloat à l'intérieur d'une vue.
        let total: Double = Double(max(1, compterAvantSuite))
        let restant: Double = Double(max(0, nextCountdown))
        let part: Double = 1.0 - (restant / total)
        let largeurBarre: CGFloat = max(8, 520 * CGFloat(part))
        let titreSuite: String = "S\(suite.season) E\(suite.number)  ·  \(suite.episode.title)"
        let texteDelai: String = "Lecture dans \(nextCountdown) s"

        return VStack(spacing: 16) {
            Text("ÉPISODE SUIVANT")
                .font(.system(size: 20, weight: .heavy))
                .foregroundColor(Color(hex: 0x9CC4D8))
            Text(titreSuite)
                .font(.system(size: 30, weight: .bold))
                .foregroundColor(.white)
                .lineLimit(2)
                .multilineTextAlignment(.center)
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.22)).frame(width: 520, height: 10)
                Capsule().fill(Color(hex: 0xE0A94A)).frame(width: largeurBarre, height: 10)
            }
            Text(texteDelai)
                .font(.system(size: 22, weight: .semibold))
                .foregroundColor(.white.opacity(0.85))
                .monospacedDigit()
            Text("OK : lire maintenant   ·   Échap : rester ici")
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(.white.opacity(0.55))
        }
        .padding(40)
        .background(RoundedRectangle(cornerRadius: 22).fill(Color.black.opacity(0.86)))
        .overlay(RoundedRectangle(cornerRadius: 22).stroke(Color.white.opacity(0.18), lineWidth: 1))
    }
}

/// Rond de chargement : anneau lumineux qui tourne doucement, affiché
/// uniquement quand la chaîne ne démarre pas.
struct RondChargement: View {
    var taille: CGFloat = 86

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { context in
            let secondes: Double = context.date.timeIntervalSinceReferenceDate
            let cycle: Double = 1.15
            let fraction: Double = (secondes.truncatingRemainder(dividingBy: cycle)) / cycle
            let angle: Double = fraction * 360.0
            ZStack {
                Circle()
                    .stroke(Color.white.opacity(0.14), lineWidth: 7)
                Circle()
                    .trim(from: 0.0, to: 0.32)
                    .stroke(
                        AngularGradient(colors: [Color(hex: 0x74AFC9), Color(hex: 0x9CC4D8), Color(hex: 0x74AFC9).opacity(0.05)],
                                        center: .center,
                                        startAngle: .degrees(0),
                                        endAngle: .degrees(200)),
                        style: StrokeStyle(lineWidth: 7, lineCap: .round)
                    )
                    .rotationEffect(.degrees(angle))
            }
            .frame(width: taille, height: taille)
            .padding(24)
            .background(Circle().fill(Color.black.opacity(0.42)))
            .overlay(Circle().stroke(Color.white.opacity(0.10), lineWidth: 1))
            .shadow(color: Color.black.opacity(0.55), radius: 18, x: 0, y: 6)
        }
    }
}
