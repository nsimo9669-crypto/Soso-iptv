import SwiftUI
import UIKit
import AVFoundation
import AVKit
import Combine
import VideoToolbox

// ============================================================================
// Lecteur de StbEmuTV — INTERFACE CONSERVÉE, MOTEUR DE HAIZER À L'INTÉRIEUR
// ============================================================================
// L'écran de lecture, la zapette et l'aperçu de StbEmuTV parlent à cette
// classe exactement comme avant (mêmes propriétés, mêmes méthodes). La seule
// différence : la partie libVLC n'est plus l'ancien moteur de StbEmuTV, c'est
// le moteur de HAIZERIPTV (HaizerVLC) copié de A à Z — celui qui donnait une
// bonne image sur le même serveur. Le chemin AVPlayer (HLS / MP4) reste
// l'AVPlayer d'Apple, inchangé.
// ============================================================================

/// Prépare la session audio pour tvOS : sans elle, aucun son ne sort.
/// (nom unique : l'ancien StbEmuTV/VLCEngine.swift, s'il est encore présent
/// dans le dépôt, déclarait aussi AudioSessionSetup — plus de conflit)
enum AudioSessionTV {
    static func configure() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .moviePlayback, options: [])
        try? session.setActive(true)
    }
}

/// Ce que l'Apple TV sait décoder (pour choisir la meilleure qualité possible
/// et prévoir le repli automatique).
struct CapacitesLecture {
    let hevc: Bool
    let av1: Bool
    let hdr: Bool
    let resolution: String

    static func detecter() -> CapacitesLecture {
        let av1 = VTIsHardwareDecodeSupported(CMVideoCodecType(0x61763031))
        let hdr = AVPlayer.eligibleForHDRPlayback
        return CapacitesLecture(hevc: true, av1: av1, hdr: hdr, resolution: "Jusqu'à 4K 60 i/s")
    }
}

/// Vue hôte pour AVPlayerLayer (image AVFoundation).
final class AVHostView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }
    var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
}

final class Lecteur: NSObject, ObservableObject {

    // Même surface publique qu'avant (l'interface StbEmuTV ne change pas)
    @Published var started = false
    @Published var failure: String? = nil
    @Published var isBuffering = false
    @Published var audioTrackName: String = ""
    @Published var subtitleName: String = "AUCUN"
    @Published var subtitleCount: Int = 0
    /// Lecture arrivée au bout (film / épisode) — base de l'enchaînement auto.
    @Published var ended = false
    /// Compteur de démarrages réels du flux (AVPlayer ou libVLC).
    @Published var demarrage = 0

    /// Liens frais pour la relance automatique (fournis par l'application).
    var resolveFresh: (() async -> ResolvedStream?)?

    /// MOTEUR DE HAIZER (copie de A à Z) : formats exotiques + repli auto.
    let vlc = HaizerVLC()

    private let avPlayer = AVPlayer()
    private var avLien = ""
    private var avEnTetes: [String: String] = [:]
    private var avLive = true
    private var avSettings = AppSettings()
    private var utiliseAV = false
    private var avPosition: Double = 0
    private var avDuration: Double = 0
    private var avDebut = Date()
    private var avGroupeAudio: AVMediaSelectionGroup?
    private var avGroupeSousTitres: AVMediaSelectionGroup?
    private var avOptionsAudio: [AVMediaSelectionOption] = []
    private var avOptionsSousTitres: [AVMediaSelectionOption] = []
    private var avSousIdx = -1
    private var avPistesChargees = false
    private var avVue: AVHostView?
    private var bassinsVLC: [UIView] = []
    private var minuteur: Timer?
    private var dernierTemps: Double = -1
    private var dernierProgres = Date()
    private var relanceTask: Task<Void, Never>?
    private var enRelance = false
    private var secoursEpuise = false
    private var pont: Set<AnyCancellable> = []
    private var finObserver: NSObjectProtocol? = nil
    private var pontTimer: Timer? = nil
    /// Dernier état « started » vu sur le moteur (détection des démarrages).
    private var dernierStartedVLC = false

    override init() {
        super.init()
        avPlayer.automaticallyWaitsToMinimizeStalling = true
        avPlayer.preventsDisplaySleepDuringVideoPlayback = true
        avPlayer.actionAtItemEnd = .pause
        // Fin de lecture AVPlayer : l'élément courant est arrivé au bout.
        finObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime, object: nil, queue: .main) { [weak self] note in
            guard let self, self.utiliseAV,
                  let objet = note.object as? AVPlayerItem,
                  objet === self.avPlayer.currentItem else { return }
            self.ended = true
        }
        // NOTE : le moteur de Haizer n'a pas de membre resolveFresh (sa
        // relance était pilotée par son propre PlayerModel via le compteur
        // stalls). Ici, la relance est déjà assurée par la boucle de
        // PlayerView (tenterRelance, chaque seconde) et par le repli
        // automatique AVPlayer → VLC ci-dessous : rien à brancher.

        // PONT D'ÉTAT FIABLE : toutes les 0,5 s, l'état réel du moteur de
        // Haizer est recopié dans les propriétés que regardent les écrans.
        // (Le pont Combine seul a montré ses limites : l'écran restait sur
        // « ça charge » alors que le flux jouait — rond en boucle.)
        pontTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            self?.synchroniserPont()
        }
        if let t = pontTimer { RunLoop.main.add(t, forMode: .common) }
        vlc.$started.receive(on: RunLoop.main).sink { [weak self] v in
            guard let self, !self.utiliseAV else { return }
            self.started = v
            if v { self.demarrage += 1 }
            self.majVisibilite()
        }.store(in: &pont)
        vlc.$failure.receive(on: RunLoop.main).sink { [weak self] v in
            guard let self, !self.utiliseAV else { return }
            self.failure = v
        }.store(in: &pont)
        vlc.$isBuffering.receive(on: RunLoop.main).sink { [weak self] v in
            guard let self, !self.utiliseAV else { return }
            self.isBuffering = v
        }.store(in: &pont)
        vlc.$pistesAudio.receive(on: RunLoop.main).sink { [weak self] _ in
            guard let self, !self.utiliseAV else { return }
            self.rafraichirNomsVLC()
        }.store(in: &pont)
        vlc.$pistesSousTitres.receive(on: RunLoop.main).sink { [weak self] _ in
            guard let self, !self.utiliseAV else { return }
            self.rafraichirNomsVLC()
        }.store(in: &pont)
        vlc.$audioActif.receive(on: RunLoop.main).sink { [weak self] _ in
            guard let self, !self.utiliseAV else { return }
            self.rafraichirNomsVLC()
        }.store(in: &pont)
        vlc.$sousTitreActif.receive(on: RunLoop.main).sink { [weak self] _ in
            guard let self, !self.utiliseAV else { return }
            self.rafraichirNomsVLC()
        }.store(in: &pont)
    }

    /// Recopie l'état réel du moteur de Haizer vers l'interface. Appelée
    /// toutes les 0,5 s : c'est le seul chemin garanti, quel que soit le
    /// moteur branché derrière.
    private func synchroniserPont() {
        guard !utiliseAV else { return }
        if started != vlc.started {
            started = vlc.started
            if vlc.started {
                demarrage += 1
                isBuffering = false
                failure = nil
            }
        }
        if isBuffering != vlc.isBuffering { isBuffering = vlc.isBuffering }
        if failure != vlc.failure { failure = vlc.failure }
        rafraichirNomsVLC()
    }

    // MARK: - Valeurs lues par les écrans

    var position: Double {
        get { utiliseAV ? avPosition : vlc.position }
        set { if utiliseAV { avPosition = newValue } else { vlc.position = newValue } }
    }

    var duration: Double {
        utiliseAV ? avDuration : vlc.duration
    }

    var isPlaying: Bool {
        utiliseAV ? (avPlayer.timeControlStatus == .playing) : vlc.isPlaying
    }

    /// Noms des pistes lues depuis le moteur de Haizer (mêmes libellés que
    /// l'interface StbEmuTV affichait avant).
    private func rafraichirNomsVLC() {
        if let t = vlc.pistesAudio.first(where: { $0.id == vlc.audioActif }), vlc.audioActif >= 0 {
            audioTrackName = t.nom
        } else if let t = vlc.pistesAudio.first {
            audioTrackName = t.nom
        } else {
            audioTrackName = ""
        }
        subtitleCount = vlc.pistesSousTitres.count
        if let t = vlc.pistesSousTitres.first(where: { $0.id == vlc.sousTitreActif }), vlc.sousTitreActif >= 0 {
            subtitleName = t.nom
        } else {
            subtitleName = "AUCUN"
        }
    }

    // MARK: - Surfaces

    /// Branche les vues d'affichage. Le moteur de Haizer dessine dans UNE
    /// seule vue (première couche) ; la seconde reste noire, inutilisée.
    func brancher(avHost: AVHostView, vlcViews: [UIView]) {
        avVue = avHost
        avHost.playerLayer.player = avPlayer
        avHost.playerLayer.videoGravity = avSettings.aspect == "fill" ? .resizeAspectFill : .resizeAspect
        avHost.backgroundColor = .black
        bassinsVLC = vlcViews
        // CRUCIAL : sans cette ligne le moteur de Haizer joue le son mais ne
        // dessine jamais — l'écran reste noir. On lui donne la couche visible.
        if let premiere = vlcViews.first { vlc.attacher(premiere) }
        majVisibilite()
    }

    func majVisibilite() {
        for (i, v) in bassinsVLC.enumerated() {
            v.isHidden = utiliseAV || i != 0
        }
        avVue?.isHidden = !utiliseAV
        // Sécurité : la couche visible porte toujours le dessin du moteur
        // (utile après un retour depuis AVPlayer, la surface peut avoir été
        // recréée par SwiftUI).
        if !utiliseAV, let v = bassinsVLC.first { vlc.attacher(v) }
    }

    // MARK: - Ouverture

    /// AVPlayer est choisi pour ce qu'Apple sait lire en haute qualité : HLS
    /// adaptatif (.m3u8 : 4K, HDR10/HLG/Dolby Vision, Atmos) et fichiers
    /// MP4/MOV/M4V. Tout le reste (MPEG-TS brut des portails, MKV, AVI…)
    /// part sur le moteur de Haizer.
    private func doitUtiliserAV(_ url: String) -> Bool {
        let bas = url.lowercased()
        let chemin = bas.split(separator: "?").first.map(String.init) ?? bas
        let ext = (chemin as NSString).pathExtension
        return ext == "m3u8" || ext == "mp4" || ext == "mov" || ext == "m4v"
    }

    func open(url: String, headers: [String: String], live: Bool, settings: AppSettings = AppSettings()) {
        annulerRelance()
        secoursEpuise = false
        let propre = StreamAddress.normalize(url) ?? url
        avLien = propre
        avEnTetes = headers
        avLive = live
        avSettings = settings
        ended = false
        dernierTemps = -1
        dernierProgres = Date()
        if doitUtiliserAV(propre) {
            demarrerAV(url: propre, headers: headers, live: live, settings: settings)
        } else {
            basculerSurVLC(url: propre, headers: headers, live: live, settings: settings)
        }
    }

    private func demarrerAV(url: String, headers: [String: String], live: Bool, settings: AppSettings) {
        guard let address = URL(string: url) else {
            failure = "Adresse de flux invalide."
            return
        }
        if !utiliseAV { vlc.stop() }
        utiliseAV = true
        avSettings = settings
        ended = false
        demoAV()
        majVisibilite()
        AudioSessionTV.configure()
        avPlayer.pause()
        let asset = AVURLAsset(url: address, options: ["AVURLAssetHTTPHeaderFieldsKey": headers])
        let item = AVPlayerItem(asset: asset)
        // Tampon selon le réglage (ULTRA RAPIDE / ÉQUILIBRÉ / ANTI-FREEZE) :
        // petit tampon = démarrage immédiat, grand tampon = moins de coupures.
        if live {
            switch settings.buffer {
            case "fast": item.preferredForwardBufferDuration = 1.5
            case "antifreeze": item.preferredForwardBufferDuration = 6
            default: item.preferredForwardBufferDuration = 3
            }
        } else {
            switch settings.buffer {
            case "fast": item.preferredForwardBufferDuration = 3
            case "antifreeze": item.preferredForwardBufferDuration = 8
            default: item.preferredForwardBufferDuration = 5
            }
        }
        avPlayer.automaticallyWaitsToMinimizeStalling = settings.buffer != "fast"
        avPlayer.allowsExternalPlayback = true
        avPlayer.audiovisualBackgroundPlaybackPolicy = .continuesIfPossible

        avPlayer.replaceCurrentItem(with: item)
        avDebut = Date()
        avPistesChargees = false
        avGroupeAudio = nil
        avGroupeSousTitres = nil
        avOptionsAudio = []
        avOptionsSousTitres = []
        avSousIdx = -1
        avPlayer.play()
        demarrerMinuteur()
    }

    private func demoAV() {
        started = false
        isBuffering = true
        failure = nil
        avPosition = 0
        avDuration = 0
        audioTrackName = ""
        subtitleName = "AUCUN"
        subtitleCount = 0
    }

    private func basculerSurVLC(url: String, headers: [String: String], live: Bool, settings: AppSettings) {
        let venaitDeAV = utiliseAV
        arreterMinuteur()
        utiliseAV = false
        ended = false
        if venaitDeAV {
            avPlayer.pause()
            vlc.stop()
        }
        majVisibilite()
        // Moteur de Haizer : ouverture identique à la sienne (startAt 0,
        // la reprise est gérée par l'écran après la première image).
        vlc.open(url: url, headers: headers, startAt: 0, live: live)
        // On recopie de suite l'état courant du moteur.
        DispatchQueue.main.async { [weak self] in
            guard let self, !self.utiliseAV else { return }
            self.started = self.vlc.started
            self.failure = self.vlc.failure
            self.isBuffering = self.vlc.isBuffering
            self.rafraichirNomsVLC()
        }
    }

    // MARK: - Minuteur AVPlayer (progression, démarrage, gel, repli)

    private func demarrerMinuteur() {
        arreterMinuteur()
        let t = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            self?.tic()
        }
        RunLoop.main.add(t, forMode: .common)
        minuteur = t
    }

    private func arreterMinuteur() {
        minuteur?.invalidate()
        minuteur = nil
    }

    private func tic() {
        guard utiliseAV else { return }
        let temps = avPlayer.currentTime().seconds
        if temps.isFinite, temps >= 0 {
            avPosition = temps
            if temps > dernierTemps + 0.05 {
                dernierTemps = temps
                dernierProgres = Date()
            }
        }
        if let d = avPlayer.currentItem?.duration.seconds, d.isFinite, d > 0 { avDuration = d }

        let statut = avPlayer.timeControlStatus
        if statut == .playing {
            if !started {
                started = true
                demarrage += 1
                isBuffering = false
                failure = nil
                dernierTemps = temps.isFinite ? temps : -1
                dernierProgres = Date()
                AudioSessionTV.configure()
            }
            if !avPistesChargees { chargerPistesAV() }
        } else if statut != .paused {
            if !started { isBuffering = true }
        }

        // Repli automatique : AVPlayer n'a pas démarré (statut en échec ou
        // toujours rien au bout de 8 s) → le moteur de Haizer prend le relais.
        if !started, !enRelance, !secoursEpuise {
            let echoue = avPlayer.currentItem?.status == .failed
            if echoue || Date().timeIntervalSince(avDebut) >= 8 {
                basculerSurVLC(url: avLien, headers: avEnTetes, live: avLive, settings: avSettings)
                return
            }
        }
        // Gel du direct : 8 s sans image → essai de la version suivante.
        if started, avLive, statut != .paused, !enRelance, !secoursEpuise,
           Date().timeIntervalSince(dernierProgres) >= 8 {
            dernierProgres = Date()
            declencherRelance()
        }
        // Fin d'un fichier VOD : rien à relancer (l'écran garde la dernière image).
    }

    // MARK: - Pistes audio / sous-titres (AVPlayer)

    private func chargerPistesAV() {
        guard let item = avPlayer.currentItem, let asset = item.asset as? AVURLAsset else { return }
        avPistesChargees = true
        Task { [weak self] in
            let gAudio = try? await asset.loadMediaSelectionGroup(for: .audible)
            let gTexte = try? await asset.loadMediaSelectionGroup(for: .legible)
            DispatchQueue.main.async {
                guard let self, self.utiliseAV else { return }
                self.avGroupeAudio = gAudio
                self.avOptionsAudio = gAudio?.options ?? []
                var selAudio: AVMediaSelectionOption? = nil
                if let gAudio { selAudio = item.currentMediaSelection.selectedMediaOption(in: gAudio) }
                self.audioTrackName = selAudio?.displayName ?? self.avOptionsAudio.first?.displayName ?? ""
                self.avGroupeSousTitres = gTexte
                self.avOptionsSousTitres = gTexte?.options ?? []
                self.subtitleCount = self.avOptionsSousTitres.count
                self.subtitleName = "AUCUN"
                self.avSousIdx = -1
            }
        }
    }

    // MARK: - Commandes

    func stop() {
        annulerRelance()
        arreterMinuteur()
        pontTimer?.invalidate()
        pontTimer = nil
        utiliseAV = false
        avPlayer.pause()
        avPlayer.replaceCurrentItem(with: nil)
        vlc.stop()
        started = false
        isBuffering = false
        failure = nil
        audioTrackName = ""
        subtitleName = "AUCUN"
        subtitleCount = 0
        avPosition = 0
        avDuration = 0
        ended = false
        majVisibilite()
    }

    func toggle() {
        if utiliseAV {
            if avPlayer.timeControlStatus == .playing { avPlayer.pause() } else { avPlayer.play() }
        } else {
            vlc.toggle()
        }
    }

    func seek(to seconds: Double) {
        if utiliseAV {
            let t = max(0, seconds)
            avPlayer.seek(to: CMTime(seconds: t, preferredTimescale: 600),
                          toleranceBefore: .zero, toleranceAfter: .zero)
            avPosition = t
        } else {
            vlc.seek(to: seconds)
        }
    }

    func seek(by seconds: Double) {
        if utiliseAV {
            seek(to: avPosition + seconds)
        } else {
            vlc.seek(by: seconds)
        }
    }

    func reopen(settings: AppSettings) {
        avSettings = settings
        avVue?.playerLayer.videoGravity = settings.aspect == "fill" ? .resizeAspectFill : .resizeAspect
        if utiliseAV {
            // Format d'image appliqué en direct ; pas besoin de rouvrir le flux.
            return
        }
        // Le moteur de Haizer ne force plus le format sur le flux (aucune
        // option : comme chez lui) — la rouverture n'est plus nécessaire.
    }

    func detachDrawable() {
        vlc.detachDrawable()
    }

    func reactivateAudio() {
        AudioSessionTV.configure()
    }

    func cycleAudio() {
        if utiliseAV {
            guard let item = avPlayer.currentItem, let g = avGroupeAudio, avOptionsAudio.count > 1 else { return }
            let courante = item.currentMediaSelection.selectedMediaOption(in: g)
            let i = avOptionsAudio.firstIndex(where: { $0 == courante }) ?? 0
            let suivante = avOptionsAudio[(i + 1) % avOptionsAudio.count]
            item.select(suivante, in: g)
            audioTrackName = suivante.displayName
        } else {
            let pistes = vlc.pistesAudio.filter { $0.id >= 0 }
            guard !pistes.isEmpty else { return }
            let cur = vlc.audioActif
            let i = pistes.firstIndex(where: { $0.id == cur }) ?? 0
            let next = pistes[(i + 1) % pistes.count].id
            vlc.choisirAudio(next)
            rafraichirNomsVLC()
        }
    }

    func cycleSubtitle() {
        if utiliseAV {
            guard let item = avPlayer.currentItem, let g = avGroupeSousTitres, !avOptionsSousTitres.isEmpty else { return }
            avSousIdx += 1
            if avSousIdx >= avOptionsSousTitres.count {
                avSousIdx = -1
                item.select(nil, in: g)
                subtitleName = "AUCUN"
            } else {
                let option = avOptionsSousTitres[avSousIdx]
                item.select(option, in: g)
                subtitleName = option.displayName
            }
        } else {
            let pistes = vlc.pistesSousTitres.filter { $0.id >= 0 }
            if pistes.isEmpty { vlc.choisirSousTitre(-1); rafraichirNomsVLC(); return }
            let cur = vlc.sousTitreActif
            if cur < 0 {
                vlc.choisirSousTitre(pistes[0].id)
            } else if let i = pistes.firstIndex(where: { $0.id == cur }), i + 1 < pistes.count {
                vlc.choisirSousTitre(pistes[i + 1].id)
            } else {
                vlc.choisirSousTitre(-1)
            }
            rafraichirNomsVLC()
        }
    }

    // MARK: - Relance automatique (gel d'une chaîne en AVPlayer)

    private func annulerRelance() {
        relanceTask?.cancel()
        relanceTask = nil
        enRelance = false
    }

    private func declencherRelance() {
        guard relanceTask == nil, !secoursEpuise else { return }
        enRelance = true
        let chercher = resolveFresh
        let lien = avLien
        relanceTask = Task { [weak self] in
            var reprise = false
            // Secours automatique borné : 4 essais (lien frais puis versions
            // suivantes de la même chaîne), jamais de boucle infinie.
            for _ in 0..<4 {
                if Task.isCancelled { break }
                var url = lien
                if let chercher, let s = await chercher() { url = s.url }
                if Task.isCancelled { break }
                await MainActor.run {
                    guard let self else { return }
                    self.demarrerAV(url: url, headers: self.avEnTetes, live: self.avLive, settings: self.avSettings)
                }
                for _ in 0..<16 {
                    try? await Task.sleep(nanoseconds: 500_000_000)
                    if Task.isCancelled { break }
                    let ok = await MainActor.run { () -> Bool in
                        guard let self else { return true }
                        return self.started && Date().timeIntervalSince(self.dernierProgres) < 2.5
                    }
                    if ok { reprise = true; break }
                }
                if reprise { break }
            }
            await MainActor.run {
                guard let self else { return }
                self.enRelance = false
                self.relanceTask = nil
                if !reprise && !Task.isCancelled {
                    self.secoursEpuise = true
                    self.started = false
                    self.isBuffering = false
                    self.failure = "Chaîne indisponible pour le moment."
                }
            }
        }
    }
}

/// Surface vidéo : AVPlayerLayer devant, la couche de dessin du moteur de
/// Haizer derrière.
struct SurfaceLecteur: UIViewRepresentable {
    @ObservedObject var engine: Lecteur

    func makeUIView(context: Context) -> UIView {
        let conteneur = UIView()
        conteneur.backgroundColor = .black
        let av = AVHostView()
        av.backgroundColor = .black
        let a = UIView(); a.backgroundColor = .black
        let b = UIView(); b.backgroundColor = .black
        conteneur.addSubview(a)
        conteneur.addSubview(b)
        conteneur.addSubview(av)
        for v in [a, b, av] {
            v.translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([
                v.leadingAnchor.constraint(equalTo: conteneur.leadingAnchor),
                v.trailingAnchor.constraint(equalTo: conteneur.trailingAnchor),
                v.topAnchor.constraint(equalTo: conteneur.topAnchor),
                v.bottomAnchor.constraint(equalTo: conteneur.bottomAnchor)
            ])
        }
        engine.brancher(avHost: av, vlcViews: [a, b])
        return conteneur
    }

    func updateUIView(_ conteneur: UIView, context: Context) {
        engine.majVisibilite()
    }
}
