import Foundation

/// Sources embarquées au premier lancement (aucune saisie requise sur la
/// télécommande Apple TV). Injectées par SettingsStore uniquement si aucun
/// profil n'est encore enregistré, puis persistées comme les autres.
enum EmbeddedSources {

    /// Compte XTREAM HIT (expiration 08/06/2027, TZ Africa/Cairo).
    static func firstLaunch() -> [SourceConfig] {
        var xt = SourceConfig()
        xt.kind = .xtream
        xt.name = "XTREAM HIT"
        xt.server = "http://dhplus21.vip:80"
        xt.username = "mo.emad777"
        xt.password = "487152444"
        xt.m3uURL = "http://dhplus21.vip:80/get.php?username=mo.emad777&password=487152444&type=m3u_plus"
        xt.isActive = true

        var m3u = SourceConfig()
        m3u.kind = .m3u
        m3u.name = "XTREAM HIT (M3U)"
        m3u.m3uURL = "http://dhplus21.vip:80/get.php?username=mo.emad777&password=487152444&type=m3u_plus"
        m3u.isActive = false

        return [xt, m3u]
    }
}
