import AVFoundation
import SwiftUI

/// Petit lecteur d'aperçu : dès qu'une chaîne reçoit le focus, elle démarre ici
/// **avec le son** (l'utilisateur doit entendre la chaîne avant de passer en
/// plein écran). Un second appui (OK) bascule en plein écran : l'aperçu est
/// alors coupé pour éviter deux bandes-son simultanées.
@MainActor
final class PreviewPlayer: ObservableObject {

    let player = AVPlayer()

    /// Moteur libVLC de l'aperçu, distinct de celui du plein écran.
    ///
    /// Le direct Stalker est du MPEG-TS servi après une redirection 302 vers un
    /// CDN, avec l'identité MAG (MAC + jeton) : AVPlayer ne sait ni le décoder
    /// ni porter ces en-têtes. C'est exactement pour cela que le petit écran
    /// restait noir alors que le plein écran marchait — le plein écran utilise
    /// libVLC. L'aperçu l'utilise donc aussi.
    let vlc = VLCEngine()

    @Published private(set) var currentURL: String = ""
    /// Vrai quand l'aperçu est dessiné par libVLC (et non par AVPlayer).
    @Published private(set) var usesVLC = false

    private var audioReady = false
    private var currentHeaders: [String: String] = [:]

    init() {
        // Le son est actif dès l'aperçu : plus besoin d'attendre le plein écran.
        player.isMuted = false
        player.volume = 1.0
        player.automaticallyWaitsToMinimizeStalling = true
        activateAudioSession()
    }

    /// tvOS coupe le son si la session audio n'est pas en `.playback` :
    /// sans elle, l'aperçu reste muet même avec `isMuted = false`.
    private func activateAudioSession() {
        guard !audioReady else { return }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .moviePlayback, options: [])
            try session.setActive(true)
            audioReady = true
        } catch {
            // Non bloquant : la lecture continue, simplement sans garantie de son.
        }
    }

    func play(url: String, muted: Bool = false,
              headers: [String: String] = [:], engineVLC: Bool = false) {
        // Une adresse udp/rtsp ou une commande de portail ferait échouer
        // AVPlayer en -1002 : elle part donc directement à libVLC.
        guard let address = StreamAddress.normalize(url) else { return }
        guard address != currentURL || engineVLC != usesVLC else {
            player.isMuted = muted
            return
        }
        activateAudioSession()
        currentURL = address
        currentHeaders = headers
        usesVLC = engineVLC

        if engineVLC {
            // Un seul moteur actif à la fois : AVPlayer s'arrête, sinon sa
            // bande-son se superpose à celle de libVLC.
            player.pause()
            player.replaceCurrentItem(with: nil)
            vlc.open(url: address, headers: headers, startAt: 0, live: true)
            return
        }

        vlc.stop()
        guard StreamAddress.isHTTP(address), let link = URL(string: address) else { return }
        player.isMuted = muted
        player.replaceCurrentItem(with: AVPlayerItem(url: link))
        player.play()
    }

    /// Coupe le son de l'aperçu (utilisé avant d'ouvrir le plein écran).
    func mute() {
        player.isMuted = true
        if usesVLC { vlc.stop() }
    }

    /// 2.56 : stoppe TOUT l'aperçu (AVPlayer ET libVLC) avant d'ouvrir le
    /// plein écran, sans oublier la chaîne en cours. `mute()` ne coupait que
    /// libVLC : l'aperçu AVPlayer gardait le flux ouvert, et beaucoup de
    /// portails n'autorisent QU'UNE connexion par compte — la résolution du
    /// plein écran échouait alors (sonde sans réponse) et « rien ne se
    /// passait » sur certaines chaînes. `unmute()` relance le bon moteur.
    func pauseForFullScreen() {
        player.pause()
        player.replaceCurrentItem(with: nil)
        vlc.stop()
        // currentURL et usesVLC restent mémorisés : unmute() relancera le
        // moteur qui jouait réellement cette chaîne.
    }

    /// Remet le son de l'aperçu (retour depuis le plein écran).
    func unmute() {
        activateAudioSession()
        player.isMuted = false
        // 2.56 : le moteur arrêté avant le plein écran est relancé, quel
        // qu'il soit — avant, seuls les flux libVLC revenaient à l'image ;
        // un aperçu AVPlayer restait noir au retour du plein écran.
        guard !currentURL.isEmpty else { return }
        if usesVLC {
            vlc.open(url: currentURL, headers: currentHeaders, startAt: 0, live: true)
        } else if let link = URL(string: currentURL) {
            player.replaceCurrentItem(with: AVPlayerItem(url: link))
            player.play()
        }
    }

    func stop() {
        currentURL = ""
        usesVLC = false
        player.pause()
        player.replaceCurrentItem(with: nil)
        vlc.stop()
    }
}

extension Notification.Name {
    /// Émis par `PlayerScreen` à la fermeture du plein écran : l'aperçu peut
    /// reprendre le son (sinon il resterait muet après un retour).
    static let mystbPlayerClosed = Notification.Name("mystb.player.closed")
}

/// Surface d'aperçu, même rendu que le plein écran.
struct PreviewSurface: View {
    let player: AVPlayer

    var body: some View {
        PlayerSurface(player: player, aspect: .fill)
    }
}
