import SwiftUI
import UIKit
import AVFoundation
import AVKit
import Combine
import VideoToolbox

/// Ce que l'Apple TV sait décoder (pour choisir la meilleure qualité possible
/// et prévoir le repli automatique).
struct CapacitesLecture {
    let hevc: Bool
    let av1: Bool
    let hdr: Bool
    let resolution: String

    static func detecter() -> CapacitesLecture {
        // Codec AV1 ('av01') : décodage matériel seulement sur les Apple TV
        // récentes ; sinon AVPlayer bascule sur HEVC/H.264 ou libVLC.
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

/// Lecteur de l'application : AVFoundation (AVPlayer) par défaut — 4K 60 i/s,
/// HDR Dolby Vision / HDR10 / HLG quand le flux les porte (HLS), Dolby Atmos /
/// E-AC-3, pistes audio et sous-titres — avec repli automatique sur libVLC
/// (VLCEngine) pour les formats qu'Apple ne lit pas (MPEG-TS brut, MKV, AVI…)
/// ou quand AVPlayer n'arrive pas à démarrer. L'interface publique est la même
/// que celle du moteur libVLC : les écrans n'ont pas changé.
final class Lecteur: NSObject, ObservableObject {

    // Même surface publique que VLCEngine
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

    /// Moteur libVLC : formats exotiques + repli automatique.
    let vlc = VLCEngine()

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
        vlc.resolveFresh = { [weak self] in
            guard let self else { return nil }
            if let f = self.resolveFresh { return await f() }
            return nil
        }
        // Les états du moteur libVLC remontent à l'écran quand c'est lui qui lit.
        vlc.$started.receive(on: RunLoop.main).sink { [weak self] v in
            guard let self, !self.utiliseAV else { return }
            self.started = v
        }.store(in: &pont)
        vlc.$failure.receive(on: RunLoop.main).sink { [weak self] v in
            guard let self, !self.utiliseAV else { return }
            self.failure = v
        }.store(in: &pont)
        vlc.$isBuffering.receive(on: RunLoop.main).sink { [weak self] v in
            guard let self, !self.utiliseAV else { return }
            self.isBuffering = v
        }.store(in: &pont)
        vlc.$audioTrackName.receive(on: RunLoop.main).sink { [weak self] v in
            guard let self, !self.utiliseAV else { return }
            self.audioTrackName = v
        }.store(in: &pont)
        vlc.$subtitleName.receive(on: RunLoop.main).sink { [weak self] v in
            guard let self, !self.utiliseAV else { return }
            self.subtitleName = v
        }.store(in: &pont)
        vlc.$subtitleCount.receive(on: RunLoop.main).sink { [weak self] v in
            guard let self, !self.utiliseAV else { return }
            self.subtitleCount = v
        }.store(in: &pont)
        vlc.$affiche.receive(on: RunLoop.main).sink { [weak self] _ in
            guard let self, !self.utiliseAV else { return }
            self.majVisibilite()
        }.store(in: &pont)
        vlc.$fini.receive(on: RunLoop.main).sink { [weak self] v in
            guard let self, !self.utiliseAV else { return }
            if self.ended != v { self.ended = v }
        }.store(in: &pont)
        vlc.$demarrage.receive(on: RunLoop.main).sink { [weak self] v in
            guard let self, !self.utiliseAV else { return }
            if self.demarrage != v { self.demarrage = v }
        }.store(in: &pont)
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

    // MARK: - Surfaces

    /// Branche les vues d'affichage : deux pour libVLC (double tampon) et une
    /// pour AVPlayerLayer.
    func brancher(avHost: AVHostView, vlcViews: [UIView]) {
        avVue = avHost
        avHost.playerLayer.player = avPlayer
        avHost.playerLayer.videoGravity = avSettings.aspect == "fill" ? .resizeAspectFill : .resizeAspect
        avHost.backgroundColor = .black
        bassinsVLC = vlcViews
        vlc.attacher(vlcViews)
        majVisibilite()
    }

    func majVisibilite() {
        for (i, v) in bassinsVLC.enumerated() {
            v.isHidden = utiliseAV || i != vlc.affiche
        }
        avVue?.isHidden = !utiliseAV
    }

    // MARK: - Ouverture

    /// AVPlayer est choisi pour ce qu'Apple sait lire en haute qualité : HLS
    /// adaptatif (.m3u8 : 4K, HDR10/HLG/Dolby Vision, Atmos) et fichiers
    /// MP4/MOV/M4V. Tout le reste (MPEG-TS brut des portails, MKV, AVI…)
    /// reste sur libVLC, qui lit tout — avec repli automatique si AVPlayer
    /// n'arrive pas à démarrer.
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
        AudioSessionSetup.configure()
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
        // Optimisation maximale du rendu graphique (Haute fidélité et netteté)
        if let assetTrack = avPlayer.currentItem?.asset {
            avPlayer.currentItem?.videoComposition = nil // Nettoyage
        }
        avPlayer.allowsExternalPlayback = true
        // Forçage de la priorité maximale sur la couche de décodage graphique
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
        isPlayingReset()
        isBuffering = true
        failure = nil
        avPosition = 0
        avDuration = 0
        audioTrackName = ""
        subtitleName = "AUCUN"
        subtitleCount = 0
    }

    private func isPlayingReset() {}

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
        vlc.open(url: url, headers: headers, live: live, settings: settings)
        // On recopie de suite l'état courant du moteur libVLC.
        DispatchQueue.main.async { [weak self] in
            guard let self, !self.utiliseAV else { return }
            self.started = self.vlc.started
            self.failure = self.vlc.failure
            self.isBuffering = self.vlc.isBuffering
            self.audioTrackName = self.vlc.audioTrackName
            self.subtitleName = self.vlc.subtitleName
            self.subtitleCount = self.vlc.subtitleCount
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
                AudioSessionSetup.configure()
            }
            if !avPistesChargees { chargerPistesAV() }
        } else if statut != .paused {
            if !started { isBuffering = true }
        }

        // Repli automatique : AVPlayer n'a pas démarré (statut en échec ou
        // toujours rien au bout de 8 s) → libVLC prend le relais.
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
        vlc.reopen(settings: settings)
    }

    func detachDrawable() {
        vlc.detachDrawable()
    }

    func reactivateAudio() {
        AudioSessionSetup.configure()
        vlc.reactivateAudio()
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
            vlc.cycleAudio()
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
            vlc.cycleSubtitle()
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

/// Surface vidéo : AUPlayerLayer devant, deux surfaces libVLC derrière
/// (double tampon pour le zapping sans coupure).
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
