import AVFoundation

/// Petit clic de navigation, synthétisé à la volée : aucun fichier audio à
/// embarquer, et il fonctionne aussi bien que le son d'un vrai décodeur.
///
/// Le son est très court (22 ms) et de faible niveau, pour rester discret
/// quand on parcourt une longue liste de catégories.
final class ClickNavigateur {

    static let shared = ClickNavigateur()

    private let moteur = AVAudioEngine()
    private let lecteur = AVAudioPlayerNode()
    private var tampon: AVAudioPCMBuffer?
    private var pret = false

    private init() {}

    private func preparer() {
        guard !pret else { return }

        // Session partagée avec le lecteur vidéo : on ne coupe jamais le son
        // d'un film en cours, on se contente de le mélanger.
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, options: [.mixWithOthers])
        try? AVAudioSession.sharedInstance().setActive(true)

        guard let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1) else { return }

        moteur.attach(lecteur)
        moteur.connect(lecteur, to: moteur.mainMixerNode, format: format)

        // Impulsion courte : sinus 1,8 kHz avec extinction rapide.
        let frequence = 44_100.0
        let duree = 0.022
        let trames = AVAudioFrameCount(frequence * duree)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: trames) else { return }
        buffer.frameLength = trames
        if let canal = buffer.floatChannelData?[0] {
            for index in 0..<Int(trames) {
                let temps = Double(index) / frequence
                let extinction = exp(-temps * 240.0)
                let onde = sin(2.0 * Double.pi * 1_800.0 * temps)
                canal[index] = Float(onde * extinction * 0.30)
            }
        }
        tampon = buffer
        moteur.mainMixerNode.outputVolume = 0.45

        do {
            try moteur.start()
            lecteur.play()
            pret = true
        } catch {
            pret = false
        }
    }

    /// Joue le clic. Sans effet si le moteur n'a pas pu démarrer.
    func clic() {
        preparer()
        guard pret, let tampon = self.tampon else { return }
        lecteur.scheduleBuffer(tampon, at: nil, options: .interrupts, completionHandler: nil)
        if !lecteur.isPlaying { lecteur.play() }
    }

    /// Coupe le moteur quand on quitte l'écran : il ne garde pas la main sur
    /// la sortie audio pendant la lecture d'un film.
    func arreter() {
        guard pret else { return }
        lecteur.stop()
        moteur.stop()
        pret = false
    }
}
