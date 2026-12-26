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
    /// 2.57 : relais du compteur de blocages du moteur libVLC (position figée
    /// plus de 6 s alors que VLC se croit en lecture). La boucle de relance de
    /// l'écran s'en sert pour relancer une chaîne gelée en cours de lecture.
    @Published var stalls = 0

    /// Liens frais pour la relance automatique (fournis par l'application).
    var resolveFresh: (() async -> ResolvedStream?)?

    /// MOTEUR DE HAIZER (copie de A à Z) : formats exotiques + repli auto.
    let vlc = HaizerVLC()

    private let avPlayer = AVPlayer()
    /// 2.61 : second emplacement AVPlayer pour un zapping instantane. La chaine
    /// en cours reste a l'ecran pendant que la suivante se charge dans l'autre
    /// emplacement ; permutation des que la nouvelle a sa premiere image.
    private let avPlayerB = AVPlayer()
    private var avActif = 0
    private var avPrecharge = false
    private var avDebutPrecharge = Date()
    private var avLienPrecharge = ""
    private var avEnTetesPrecharge: [String: String] = [:]
    private var avVueB: AVHostView?
    var enPrechargement: Bool { avPrecharge }
    private var avActuel: AVPlayer { avActif == 0 ? avPlayer : avPlayerB }
    private var avSuivant: AVPlayer { avActif == 0 ? avPlayerB : avPlayer }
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
    private var vueVLC: UIView?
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
        for p in [avPlayer, avPlayerB] {
            p.automaticallyWaitsToMinimizeStalling = true
            p.preventsDisplaySleepDuringVideoPlayback = true
            p.actionAtItemEnd = .pause
        }
        // Fin de lecture AVPlayer : l'élément courant est arrivé au bout.
        finObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime, object: nil, queue: .main) { [weak self] note in
            guard let self, self.utiliseAV,
                  let objet = note.object as? AVPlayerItem,
                  objet === self.avActuel.currentItem else { return }
            self.ended = true
        }
        // NOTE : le moteur de Haizer n'a pas de membre resolveFresh (sa
        // relance était pilotée par son propre PlayerModel via le compteur
        // stalls). Ici, la relance est déjà assurée par la boucle de
        // PlayerView (tenterRelance, chaque seconde) et par le repli
        // automatique AVPlayer → VLC ci-dessous : rien à brancher.
        // Les états du moteur de Haizer remontent à l'écran quand c'est lui
        // qui lit.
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
            // 2.57 : ne compter que les vraies remises en tampon, une fois la
            // première image affichée. À l'ouverture, isBuffering passe à vrai
            // pour chaque chaîne : c'était compté comme un incident et le
            // cache réseau montait à 1 200 ms après trois zaps.
            if v, self.vlc.started { HaizerVLC.noteBuffering() }
        }.store(in: &pont)
        vlc.$stalls.receive(on: RunLoop.main).sink { [weak self] v in
            guard let self, !self.utiliseAV else { return }
            self.stalls = v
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

    // MARK: - Valeurs lues par les écrans

    var position: Double {
        get { utiliseAV ? avPosition : vlc.position }
        set { if utiliseAV { avPosition = newValue } else { vlc.position = newValue } }
    }

    var duration: Double {
        utiliseAV ? avDuration : vlc.duration
    }

    var isPlaying: Bool {
        utiliseAV ? (avActuel.timeControlStatus == .playing) : vlc.isPlaying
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

    /// Branche les vues d'affichage. Même montage que HaizerIPTV : libVLC
    /// dessine directement dans la vue de la surface (celle que SwiftUI
    /// dimensionne à l'écran) ; la couche AVPlayerLayer vient par-dessus pour
    /// les flux HLS/MP4.
    func brancher(avHost: AVHostView, avHostB: AVHostView, vlcVue: UIView) {
        avVue = avHost
        avVueB = avHostB
        let aspect: AVLayerVideoGravity = avSettings.aspect == "fill" ? .resizeAspectFill : .resizeAspect
        for (hote, lecteur) in [(avHost, avPlayer), (avHostB, avPlayerB)] {
            hote.playerLayer.player = lecteur
            hote.playerLayer.videoGravity = aspect
            hote.backgroundColor = .black
            hote.isHidden = true
        }
        vueVLC = vlcVue
        vlc.attacher(vlcVue)
        majVisibilite()
    }

    func majVisibilite() {
        avVue?.isHidden = !utiliseAV || avActif != 0
        avVueB?.isHidden = !utiliseAV || avActif != 1
        if utiliseAV, let av = (avActif == 0 ? avVue : avVueB), let parent = av.superview {
            parent.bringSubviewToFront(av)
        }
        if !utiliseAV, let v = vueVLC { vlc.attacher(v) }
    }

    /// 2.61 : permutation des emplacements (la nouvelle chaine est a l'image).
    private func permuter() {
        let t = avSuivant.currentTime().seconds
        let ancien = avActuel
        ancien.pause()
        ancien.replaceCurrentItem(with: nil)
        avActif = 1 - avActif
        avLien = avLienPrecharge
        avEnTetes = avEnTetesPrecharge
        avPosition = t.isFinite ? t : 0
        dernierTemps = avPosition
        dernierProgres = Date()
        avDebut = Date()
        avPistesChargees = false
        avGroupeAudio = nil
        avGroupeSousTitres = nil
        avOptionsAudio = []
        avOptionsSousTitres = []
        avSousIdx = -1
        avPrecharge = false
        ended = false
        failure = nil
        isBuffering = false
        started = true
        demarrage += 1
        AudioSessionTV.configure()
        majVisibilite()
        // Retour a la cadence normale de 500 ms maintenant que la chaine est
        // a l'image.
        demarrerMinuteur()
        chargerPistesAV()
    }

    // MARK: - Ouverture

    /// AVPlayer est choisi pour ce qu'Apple sait lire en haute qualité : HLS
    /// adaptatif (.m3u8 : 4K, HDR10/HLG/Dolby Vision, Atmos) et fichiers
    /// MP4/MOV/M4V. Tout le reste (MPEG-TS brut des portails, MKV, AVI…)
    /// part sur le moteur de Haizer.
    private func doitUtiliserAV(_ url: String, live: Bool) -> Bool {
        let bas = url.lowercased()
        let chemin = bas.split(separator: "?").first.map(String.init) ?? bas
        let ext = (chemin as NSString).pathExtension
        if ext == "m3u8" || ext == "mp4" || ext == "mov" || ext == "m4v" { return true }
        if live, StreamAddress.isHTTP(url) { return true }
        return false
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
        if doitUtiliserAV(propre, live: live), !(live && directSansAV) {
            demarrerAV(url: propre, headers: headers, live: live, settings: settings)
        } else {
            basculerSurVLC(url: propre, headers: headers, live: live, settings: settings)
        }
    }

    private func demarrerAV(url: String, headers: [String: String], live: Bool, settings: AppSettings) {
        // 2.64 : direct Stalker (`extension=ts`) -> on demande la meme chaine
        // en HLS, seule forme que le decodeur materiel d'Apple sait lire.
        let urlAV = varianteHLS(url, live: live) ?? url
        guard let address = URL(string: urlAV) else {
            failure = "Adresse de flux invalide."
            return
        }
        // 2.61 : zapping instantane. Une chaine est deja a l'image -> la
        // suivante se charge dans l'autre emplacement, l'ancienne continue.
        // 2.64 : l'emplacement qui affiche la chaine en cours n'est JAMAIS
        // touche. Si une precharge est deja en route (zap rapide : droite,
        // droite), on remplace simplement son contenu dans l'autre
        // emplacement. Avant, un second zap pendant une precharge tombait
        // dans la branche « demarrage » et vidait l'emplacement actif :
        // ecran noir et gel de la zapette.
        if live, utiliseAV, avPrecharge || (started && avActuel.timeControlStatus == .playing) {
            precharger(address: address, headers: headers, settings: settings, brut: url)
            return
        }
        if !utiliseAV { vlc.stop() }
        utiliseAV = true
        avSettings = settings
        ended = false
        demoAV()
        majVisibilite()
        AudioSessionTV.configure()
        avActuel.pause()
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
        avActuel.automaticallyWaitsToMinimizeStalling = settings.buffer != "fast"
        avActuel.allowsExternalPlayback = true
        avActuel.audiovisualBackgroundPlaybackPolicy = .continuesIfPossible

        avActuel.replaceCurrentItem(with: item)
        avDebut = Date()
        avPistesChargees = false
        avGroupeAudio = nil
        avGroupeSousTitres = nil
        avOptionsAudio = []
        avOptionsSousTitres = []
        avSousIdx = -1
        avActuel.play()
        demarrerMinuteur()
    }

    /// 2.64 : charge une chaine dans l'emplacement libre pendant que
    /// l'ancienne reste a l'image. Peut etre rappelee a tout moment (zap
    /// rapide) : elle ecrase la precharge precedente sans toucher au direct
    /// en cours.
    private func precharger(address: URL, headers: [String: String], settings: AppSettings, brut: String) {
        let p = avSuivant
        p.pause()
        let asset = AVURLAsset(url: address, options: ["AVURLAssetHTTPHeaderFieldsKey": headers])
        let item = AVPlayerItem(asset: asset)
        // 2.64 : tampon de depart plus court (1,0 s en ULTRA RAPIDE) — la
        // premiere image arrive d'autant plus vite, le reste du flux se
        // remplit derriere.
        item.preferredForwardBufferDuration = settings.buffer == "fast" ? 1.0 : 1.5
        item.preferredMaximumResolution = CGSize(width: 3840, height: 2160)
        item.preferredPeakBitRate = 0
        p.automaticallyWaitsToMinimizeStalling = false
        p.replaceCurrentItem(with: item)
        p.play()
        avPrecharge = true
        avDebutPrecharge = Date()
        avLienPrecharge = brut
        avEnTetesPrecharge = headers
        avSettings = settings
        // Sonde a 100 ms pendant la precharge : on veut permuter a la
        // premiere image, pas au prochain tour de 500 ms.
        demarrerMinuteur()
    }

    /// 2.64 : le portail sert le direct en MPEG-TS ; AVPlayer ne lit pas le
    /// TS brut. Quand le lien porte `extension=ts` (portails Stalker), on
    /// demande la meme chaine en HLS (verifie : playlist #EXTM3U 1920x1080
    /// H.264 + AAC) — decodeur materiel Apple, premiere image en moins d'une
    /// seconde, ce qui rend la precharge utile sur le direct.
    private func varianteHLS(_ url: String, live: Bool) -> String? {
        guard live, url.lowercased().contains("extension=ts") else { return nil }
        return url.replacingOccurrences(of: "extension=ts", with: "extension=m3u8", options: .caseInsensitive)
    }

    /// 2.64 : mis a vrai quand le direct HLS echoue : les zaps suivants
    /// repartent en libVLC sans repayer l'attente du repli.
    private var directSansAV = false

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
            avActuel.pause()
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
        // 2.64 : 100 ms pendant une precharge (premiere image detectee tout
        // de suite), 500 ms le reste du temps.
        let pas: TimeInterval = avPrecharge ? 0.1 : 0.5
        let t = Timer.scheduledTimer(withTimeInterval: pas, repeats: true) { [weak self] _ in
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
        if avPrecharge {
            let p = avSuivant
            let t = p.currentTime().seconds
            if p.timeControlStatus == .playing, p.currentItem?.status == .readyToPlay, t.isFinite, t > 0.01 {
                permuter()
            } else if p.currentItem?.status == .failed || Date().timeIntervalSince(avDebutPrecharge) >= 6 {
                // 2.64 : la chaine ne demarre pas en AVPlayer. Avant, on
                // relancait AVPlayer a l'identique toutes les 15 s : le nom de
                // la nouvelle chaine s'affichait mais l'image restait celle de
                // la precedente — le gel constate au zapping. Maintenant le
                // moteur de Haizer (libVLC, natif MPEG-TS) prend le relais
                // tout de suite, et les zaps suivants y vont directement.
                p.pause()
                p.replaceCurrentItem(with: nil)
                avPrecharge = false
                directSansAV = true
                basculerSurVLC(url: avLienPrecharge, headers: avEnTetesPrecharge, live: true, settings: avSettings)
            }
            return
        }
        let temps = avActuel.currentTime().seconds
        if temps.isFinite, temps >= 0 {
            avPosition = temps
            if temps > dernierTemps + 0.05 {
                dernierTemps = temps
                dernierProgres = Date()
            }
        }
        if let d = avActuel.currentItem?.duration.seconds, d.isFinite, d > 0 { avDuration = d }

        let statut = avActuel.timeControlStatus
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
        // toujours rien) → le moteur de Haizer prend le relais. 2.64 : le
        // délai du direct passe de 8 s à 4 s (et le TS entre par la variante
        // HLS, donc l'échec est immédiat quand la chaîne n'a pas de HLS).
        if !started, !enRelance, !secoursEpuise {
            let echoue = avActuel.currentItem?.status == .failed
            if echoue || Date().timeIntervalSince(avDebut) >= (avLive ? 4 : 8) {
                if avLive { directSansAV = true }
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
        guard let item = avActuel.currentItem, let asset = item.asset as? AVURLAsset else { return }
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
        for p in [avPlayer, avPlayerB] {
            p.pause()
            p.replaceCurrentItem(with: nil)
        }
        avPrecharge = false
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
            if avActuel.timeControlStatus == .playing { avActuel.pause() } else { avActuel.play() }
        } else {
            vlc.toggle()
        }
    }

    func seek(to seconds: Double) {
        if utiliseAV {
            let t = max(0, seconds)
            avActuel.seek(to: CMTime(seconds: t, preferredTimescale: 600),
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
            guard let item = avActuel.currentItem, let g = avGroupeAudio, avOptionsAudio.count > 1 else { return }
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
            guard let item = avActuel.currentItem, let g = avGroupeSousTitres, !avOptionsSousTitres.isEmpty else { return }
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

/// Surface vidéo : la vue de la surface elle-même est donnée à libVLC (même
/// montage que HaizerIPTV), avec la couche AVPlayerLayer par-dessus pour les
/// flux HLS/MP4.
struct SurfaceLecteur: UIViewRepresentable {
    @ObservedObject var engine: Lecteur

    func makeUIView(context: Context) -> UIView {
        let conteneur = UIView()
        conteneur.backgroundColor = .black
        let av = AVHostView()
        av.backgroundColor = .black
        let avB = AVHostView()
        avB.backgroundColor = .black
        conteneur.addSubview(av)
        conteneur.addSubview(avB)
        av.translatesAutoresizingMaskIntoConstraints = false
        avB.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            av.leadingAnchor.constraint(equalTo: conteneur.leadingAnchor),
            av.trailingAnchor.constraint(equalTo: conteneur.trailingAnchor),
            av.topAnchor.constraint(equalTo: conteneur.topAnchor),
            av.bottomAnchor.constraint(equalTo: conteneur.bottomAnchor),
            avB.leadingAnchor.constraint(equalTo: conteneur.leadingAnchor),
            avB.trailingAnchor.constraint(equalTo: conteneur.trailingAnchor),
            avB.topAnchor.constraint(equalTo: conteneur.topAnchor),
            avB.bottomAnchor.constraint(equalTo: conteneur.bottomAnchor)
        ])
        engine.brancher(avHost: av, avHostB: avB, vlcVue: conteneur)
        return conteneur
    }

    func updateUIView(_ conteneur: UIView, context: Context) {
        engine.majVisibilite()
    }
}
