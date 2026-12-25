import Foundation
import AVFoundation
import UIKit

/// Empêche la veille et l'économiseur d'écran de l'Apple TV pendant que
/// l'application est ouverte.
///
/// tvOS ignore `UIApplication.isIdleTimerDisabled` : l'économiseur d'écran
/// (« veille ») revient donc au bout de quelques minutes même en pleine
/// lecture. Le seul blocage fiable est de maintenir une lecture média active :
/// on boucle ici une vidéo minuscule, noire et muette (`veille.mp4`, sans son)
/// dans un lecteur invisible, tant que l'application est au premier plan.
final class Veille {
    static let shared = Veille()

    private var lecteur: AVQueuePlayer?
    private var boucle: AVPlayerLooper?
    private var couche: AVPlayerLayer?
    private var minuteur: Timer?
    private var actif = false
    private var essaisFenetre = 0

    private init() {}

    /// Démarre (ou relance) le maintien éveillé.
    func activer() {
        if Thread.isMainThread {
            activerSurPrincipal()
        } else {
            DispatchQueue.main.async { [weak self] in self?.activerSurPrincipal() }
        }
    }

    /// Arrête le maintien éveillé (application en arrière-plan).
    func desactiver() {
        if Thread.isMainThread {
            desactiverSurPrincipal()
        } else {
            DispatchQueue.main.async { [weak self] in self?.desactiverSurPrincipal() }
        }
    }

    private func activerSurPrincipal() {
        guard !actif else {
            lecteur?.play()
            return
        }
        guard let url = Bundle.main.url(forResource: "veille", withExtension: "mp4") else { return }
        actif = true
        essaisFenetre = 0
        let item = AVPlayerItem(url: url)
        let p = AVQueuePlayer()
        p.isMuted = true
        p.preventsDisplaySleepDuringVideoPlayback = true
        p.actionAtItemEnd = .none
        boucle = AVPlayerLooper(player: p, templateItem: item)
        lecteur = p
        attacherCouche(p)
        p.play()
        demarrerMinuteur()
    }

    private func desactiverSurPrincipal() {
        guard actif else { return }
        actif = false
        minuteur?.invalidate()
        minuteur = nil
        boucle?.disableLooping()
        lecteur?.pause()
        lecteur?.replaceCurrentItem(with: nil)
        couche?.removeFromSuperlayer()
        couche = nil
        boucle = nil
        lecteur = nil
    }

    /// Pose la couche vidéo (4x4 points, quasi transparente) derrière tout le
    /// contenu de la fenêtre : le lecteur doit être réellement affiché pour
    /// que tvOS le considère comme une lecture en cours.
    private func attacherCouche(_ p: AVPlayer) {
        guard couche == nil else { return }
        guard let fenetre = Self.fenetre() else {
            essaisFenetre += 1
            if essaisFenetre < 20 {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                    guard let self, self.actif, self.couche == nil, let p = self.lecteur else { return }
                    self.attacherCouche(p)
                }
            }
            return
        }
        let l = AVPlayerLayer(player: p)
        l.videoGravity = .resizeAspect
        l.frame = CGRect(x: 0, y: 0, width: 4, height: 4)
        l.opacity = 0.01
        fenetre.layer.insertSublayer(l, at: 0)
        couche = l
    }

    private static func fenetre() -> UIWindow? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        for s in scenes {
            if let w = s.windows.first(where: { $0.isKeyWindow }) { return w }
        }
        return scenes.flatMap { $0.windows }.first
    }

    /// Filet de sécurité : si tvOS met la boucle en pause (interruption,
    /// changement de focus), on la relance.
    private func demarrerMinuteur() {
        minuteur?.invalidate()
        let t = Timer.scheduledTimer(withTimeInterval: 10, repeats: true) { [weak self] _ in
            guard let self, self.actif, let p = self.lecteur else { return }
            if p.timeControlStatus != .playing { p.play() }
            if self.couche == nil { self.attacherCouche(p) }
        }
        RunLoop.main.add(t, forMode: .common)
        minuteur = t
    }
}
