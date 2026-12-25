import SwiftUI

// MARK: - Fond

/// Style de bouton sans aucun fond ni effet : sur tvOS, PlainButtonStyle
/// dessine un fond clair plein cadre derrière le label (le « fond blanc
/// parasite » qui masquait l'image de fond et la vidéo plein écran).
struct BoutonSansEffet: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
    }
}

// MARK: - Cache d'images (fluidité)

/// Charge chaque affiche une seule fois (mémoire + fichiers Caches). AsyncImage
/// relançait la requête et re-créait la vue à chaque redessin de la grille :
/// c'était une des causes des saccades en parcourant la VOD.
final class ImageCache {
    static let shared = ImageCache()

    private let cache = NSCache<NSString, UIImage>()
    private let lock = NSLock()
    private var enVol = Set<String>()
    private var attentes: [String: [(UIImage?) -> Void]] = [:]
    private let session: URLSession = {
        let c = URLSessionConfiguration.default
        c.timeoutIntervalForRequest = 12
        c.requestCachePolicy = .returnCacheDataElseLoad
        c.httpMaximumConnectionsPerHost = 6
        return URLSession(configuration: c)
    }()

    private init() {
        cache.countLimit = 500
        cache.totalCostLimit = 120 * 1024 * 1024
    }

    func cached(_ url: String) -> UIImage? {
        cache.object(forKey: url as NSString)
    }

    private static func diskURL(_ url: String) -> URL? {
        guard let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first else { return nil }
        let dir = base.appendingPathComponent("StbEmuImages", isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        var hash: UInt64 = 0xcbf29ce484222325
        for b in url.utf8 { hash ^= UInt64(b); hash = hash &* 0x100000001b3 }
        return dir.appendingPathComponent(String(hash, radix: 16) + ".img")
    }

    func image(_ urlString: String) async -> UIImage? {
        if let hit = cached(urlString) { return hit }
        if let fichier = Self.diskURL(urlString), let data = try? Data(contentsOf: fichier),
           let disque = UIImage(data: data) {
            cache.setObject(disque, forKey: urlString as NSString, cost: data.count)
            return disque
        }
        guard let url = URL(string: urlString) else { return nil }
        return await withCheckedContinuation { continuation in
            lock.lock()
            if let hit = cache.object(forKey: urlString as NSString) {
                lock.unlock()
                continuation.resume(returning: hit)
                return
            }
            if enVol.contains(urlString) {
                attentes[urlString, default: []].append { continuation.resume(returning: $0) }
                lock.unlock()
                return
            }
            enVol.insert(urlString)
            lock.unlock()

            session.dataTask(with: url) { [weak self] data, response, _ in
                var image: UIImage? = nil
                if let data, let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) {
                    image = UIImage(data: data)
                    if let image {
                        if let fichier = Self.diskURL(urlString) { try? data.write(to: fichier, options: .atomic) }
                        self?.cache.setObject(image, forKey: urlString as NSString, cost: data.count)
                    }
                }
                guard let self else { continuation.resume(returning: image); return }
                self.lock.lock()
                self.enVol.remove(urlString)
                let liste = self.attentes.removeValue(forKey: urlString) ?? []
                self.lock.unlock()
                for attente in liste { attente(image) }
                continuation.resume(returning: image)
            }.resume()
        }
    }
}

/// Image distante mise en cache (logo de chaîne, affiche).
struct CachedImage: View {
    let url: String?
    @State private var image: UIImage? = nil

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Color.clear
            }
        }
        .onAppear {
            if image == nil, let url { image = ImageCache.shared.cached(url) }
        }
        .task(id: url) {
            guard let url, !url.isEmpty else { return }
            if image == nil { image = ImageCache.shared.cached(url) }
            if image == nil { image = await ImageCache.shared.image(url) }
        }
    }
}

// MARK: - Son de navigation tvOS

/// Le bip de navigation d'Apple TV est joué par le moteur de focus uniquement
/// quand le FOCUS UTILISATEUR change d'élément (documentation UIKit : le son
/// n'est jamais joué sur un changement de focus programmatique).
///
/// Cette interface garde son curseur maison : on place donc cinq vrais
/// boutons invisibles — un bouton central focusable (qui reçoit OK) et
/// quatre « capteurs » dans les quatre directions. À chaque flèche, le
/// moteur de focus déplace réellement le focus du centre vers le capteur
/// correspondant : c'est un déplacement utilisateur, donc tvOS joue son
/// bip système. On exécute ensuite l'action de navigation, puis on remet
/// le focus au centre (changement programmatique, silencieux).
struct NavigationSonore: ViewModifier {
    let actif: Bool
    let alternance: Bool
    let onSelect: () -> Void
    let onMove: (MoveCommandDirection) -> Void

    private enum Zone: Hashable { case centre, haut, bas, gauche, droite }
    @FocusState private var zone: Zone?

    func body(content: Content) -> some View {
        content
            .overlay {
                if actif {
                    GeometryReader { geo in
                        bouton(.centre, geo, onSelect)
                        bouton(.haut, geo) {}
                        bouton(.bas, geo) {}
                        bouton(.gauche, geo) {}
                        bouton(.droite, geo) {}
                    }
                }
            }
            .defaultFocus($zone, .centre)
            .onChange(of: zone) { _, z in
                guard actif, let z, z != .centre else { return }
                onMove(direction(z))
                DispatchQueue.main.async { zone = .centre }
            }
            .onAppear { armer() }
            .onChange(of: alternance) { _, _ in armer() }
            .onChange(of: actif) { _, nouveau in if nouveau { armer() } }
    }

    private func bouton(_ z: Zone, _ geo: GeometryProxy, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Color(hex: 0x02071C).opacity(0.02)
                .frame(width: 64, height: 64)
                .contentShape(Rectangle())
        }
        .buttonStyle(BoutonSansEffet())
        .focusEffectDisabled()
        .focused($zone, equals: z)
        .position(point(z, geo.size))
    }

    private func point(_ z: Zone, _ size: CGSize) -> CGPoint {
        let w = size.width, h = size.height
        switch z {
        case .centre: return CGPoint(x: w / 2, y: h / 2)
        case .haut:   return CGPoint(x: w / 2, y: h / 2 - 340)
        case .bas:    return CGPoint(x: w / 2, y: h / 2 + 340)
        case .gauche: return CGPoint(x: w / 2 - 700, y: h / 2)
        case .droite: return CGPoint(x: w / 2 + 700, y: h / 2)
        }
    }

    private func direction(_ z: Zone) -> MoveCommandDirection {
        switch z {
        case .haut: return .up
        case .bas: return .down
        case .gauche: return .left
        case .droite: return .right
        case .centre: return .up
        }
    }

    /// Remet le focus sur le bouton central. La vue peut ne pas encore être
    /// installée au premier essai (changement d'écran, retour de lecteur) : on
    /// redemande aussi un peu plus tard, sans déranger une navigation en cours.
    private func armer() {
        DispatchQueue.main.async {
            if zone != .centre { zone = .centre } else { reaffirmer() }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { reaffirmer() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { reaffirmer() }
    }

    private func reaffirmer() {
        guard actif else { return }
        switch zone {
        case .centre?:
            // Même valeur : on la repose pour que le focus revienne réellement
            // au centre après une feuille ou un lecteur fermé.
            zone = nil
            DispatchQueue.main.async { zone = .centre }
        case nil:
            zone = .centre
        default:
            // L'utilisateur a déjà déplacé le focus : on n'y touche pas.
            break
        }
    }
}

extension View {
    func navigationSonore(actif: Bool = true, alternance: Bool,
                          onSelect: @escaping () -> Void,
                          onMove: @escaping (MoveCommandDirection) -> Void) -> some View {
        modifier(NavigationSonore(actif: actif, alternance: alternance,
                                  onSelect: onSelect, onMove: onMove))
    }
}

struct BgView: View {
    var body: some View {
        GeometryReader { g in
            if let ui = loadBundleImage("bg2", ext: "png") {
                Image(uiImage: ui)
                    .resizable()
                    .scaledToFill()
                    .frame(width: g.size.width, height: g.size.height)
                    .clipped()
                    .saturation(1.25)
                    .brightness(0.06)
            } else {
                Color(hex: 0x0A2F9E)
            }
        }
    }
}

struct ClockView: View {
    var body: some View {
        TimelineView(.periodic(from: Date(), by: 30)) { _ in
            Text(clockNow())
                .font(.system(size: 22.5, weight: .semibold))
                .foregroundColor(.white)
                .shadow(color: .black.opacity(0.35), radius: 2, x: 0, y: 1)
                .position(x: 1920 - 90, y: 39)
        }
    }
}

// MARK: - Petits éléments

struct CatIcon: View {
    var size: CGFloat = 27
    var color: Color = .white
    var body: some View {
        HStack(spacing: size * 0.06) {
            Circle()
                .stroke(color, lineWidth: 2.4)
                .frame(width: size * 0.72, height: size * 0.72)
            Circle()
                .stroke(color, lineWidth: 2.4)
                .frame(width: size * 0.72, height: size * 0.72)
        }
        .frame(width: size * 1.5, height: size)
    }
}

struct HeaderView: View {
    let section: String
    let title: String

    var body: some View {
        HStack(spacing: 9) {
            Text(section + " /")
                .font(.system(size: 36, weight: .semibold))
                .foregroundColor(.white)
            if !title.isEmpty {
                CatIcon(size: 30, color: .white)
                Text("|").font(.system(size: 33, weight: .semibold)).foregroundColor(.white.opacity(0.85))
                Text(title)
                    .font(.system(size: 31.5, weight: .semibold))
                    .foregroundColor(.white)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .frame(width: 1590, height: 45, alignment: .leading)
        .offset(x: 225, y: 69)
    }
}

// MARK: - Ligne de liste (catégories)

struct RowView: View {
    let title: String
    var showCat: Bool = false
    var showStar: Bool = true
    var isFav: Bool = false
    var selected: Bool = false
    var width: CGFloat = 660
    var height: CGFloat = 81
    var fontSize: CGFloat = 25.5
    var value: String = ""

    var body: some View {
        HStack(spacing: 13.5) {
            if showCat {
                CatIcon(size: 30, color: selected ? Theme.selText : .white)
                Text("|")
                    .font(.system(size: 25.5, weight: .semibold))
                    .foregroundColor(selected ? Theme.selText : .white.opacity(0.85))
            }
            Text(title)
                .font(.system(size: fontSize, weight: .semibold))
                .lineLimit(1)
                .foregroundColor(selected ? Theme.selText : .white)
            Spacer(minLength: 0)
            if !value.isEmpty {
                Text(value)
                    .font(.system(size: 21, weight: .semibold))
                    .lineLimit(1)
                    .foregroundColor(selected ? Theme.selText.opacity(0.85) : Color(hex: 0xCFE2FF))
            }
            if showStar {
                Image(systemName: isFav ? "star.fill" : "star")
                    .font(.system(size: 25.5, weight: .medium))
                    .foregroundColor(isFav ? Theme.gold : (selected ? Color(hex: 0x9DB0CF) : Color(hex: 0xCFE2FF)))
            }
        }
        .padding(.horizontal, 21)
        .frame(width: width, height: height)
        .background(
            RoundedRectangle(cornerRadius: 7.5)
                .fill(LinearGradient(colors: selected ? [Color.white, Color(hex: 0xEEF4FF)] : [Color(hex: 0x2477F5), Color(hex: 0x1B5FE3), Color(hex: 0x1548BD)],
                                     startPoint: .leading, endPoint: .trailing))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 7.5)
                .stroke(selected ? Color.clear : Color(hex: 0x82B9FF, alpha: 0.25), lineWidth: 1.5)
        )
    }
}

// MARK: - Bouton de la barre d'outils

struct ToolButton: View {
    let symbol: String
    let label: String
    let focused: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 7.5) {
                Image(systemName: symbol)
                    .font(.system(size: 33, weight: .semibold))
                Text(label)
                    .font(.system(size: 16.5, weight: .semibold))
                    .lineLimit(1)
            }
            .frame(width: 114, height: 114)
            .foregroundColor(focused ? Theme.selText : .white)
            .background(
                Group {
                    if focused {
                        RoundedRectangle(cornerRadius: 10.5).fill(Color.white)
                    } else {
                        RoundedRectangle(cornerRadius: 10.5).fill(
                            LinearGradient(colors: [Color(hex: 0x1A54D6, alpha: 0.78), Color(hex: 0x0D2F8C, alpha: 0.78)],
                                           startPoint: .top, endPoint: .bottom))
                    }
                }
            )
            .overlay(RoundedRectangle(cornerRadius: 10.5).stroke(Color(hex: 0x78AAFF, alpha: 0.25), lineWidth: 1.5))
        }
        .buttonStyle(BoutonSansEffet())
    }
}

/// Icône de barre d'outils non focusable : la navigation se fait au niveau
/// de l'écran (un seul bouton racine reçoit toutes les flèches).
struct ToolTile: View {
    let symbol: String
    let label: String
    let focused: Bool

    var body: some View {
        VStack(spacing: 7.5) {
            Image(systemName: symbol)
                .font(.system(size: 33, weight: .semibold))
            Text(label)
                .font(.system(size: 16.5, weight: .semibold))
                .lineLimit(1)
        }
        .frame(width: 114, height: 114)
        .foregroundColor(focused ? Theme.selText : .white)
        .background(
            Group {
                if focused {
                    RoundedRectangle(cornerRadius: 10.5).fill(Color.white)
                } else {
                    RoundedRectangle(cornerRadius: 10.5).fill(
                        LinearGradient(colors: [Color(hex: 0x1A54D6, alpha: 0.78), Color(hex: 0x0D2F8C, alpha: 0.78)],
                                       startPoint: .top, endPoint: .bottom))
                }
            }
        )
        .overlay(RoundedRectangle(cornerRadius: 10.5).stroke(Color(hex: 0x78AAFF, alpha: 0.25), lineWidth: 1.5))
    }
}

// MARK: - Affiche (poster) avec visuel généré de secours

struct PosterView: View {
    let item: CatalogItem
    var selected: Bool = false
    var favorite: Bool = false
    var showBadge: Bool = true
    var width: CGFloat = 198
    var height: CGFloat = 273
    var corner: CGFloat = 9
    @State private var image: UIImage? = nil

    var body: some View {
        ZStack(alignment: .topLeading) {
            if let ui = image {
                Image(uiImage: ui).resizable().scaledToFill()
            } else {
                generated
            }
            if showBadge && !item.badge.isEmpty {
                Text(item.badge)
                    .font(.system(size: 13.5, weight: .bold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 7.5)
                    .padding(.vertical, 3)
                    .background(RoundedRectangle(cornerRadius: 4.5).fill(Color.black.opacity(0.62)))
                    .padding(.top, 9)
                    .padding(.leading, 9)
            }
            Image(systemName: favorite ? "star.fill" : "star")
                .font(.system(size: 19.5, weight: .bold))
                .foregroundColor(favorite ? Theme.gold : .white)
                .shadow(color: .black.opacity(0.6), radius: 1, x: 0, y: 1)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                .padding(.top, 7.5)
                .padding(.trailing, 7.5)
        }
        .frame(width: width, height: height)
        .clipShape(RoundedRectangle(cornerRadius: corner))
        .overlay(
            RoundedRectangle(cornerRadius: corner)
                .stroke(selected ? Color.white : Color.clear, lineWidth: 4.5)
        )
        .scaleEffect(selected ? 1.04 : 1.0)
        .onAppear {
            if image == nil, let p = item.poster, !p.isEmpty { image = ImageCache.shared.cached(p) }
        }
        .task(id: item.poster) {
            guard let p = item.poster, !p.isEmpty else { image = nil; return }
            if image == nil { image = ImageCache.shared.cached(p) }
            if image == nil { image = await ImageCache.shared.image(p) }
        }
    }

    private var generated: some View {
        let c = paletteColors(item.name)
        return ZStack(alignment: .bottomLeading) {
            LinearGradient(colors: [c[0], c[1], c[2]], startPoint: .topLeading, endPoint: .bottomTrailing)
            VStack(alignment: .leading, spacing: 6) {
                if let y = item.year {
                    Text(String(y))
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(.white.opacity(0.8))
                }
                Text(item.name.uppercased())
                    .font(.system(size: 19.5, weight: .bold))
                    .foregroundColor(.white)
                    .lineLimit(4)
                    .multilineTextAlignment(.leading)
                    .shadow(color: .black.opacity(0.7), radius: 3, x: 0, y: 1)
            }
            .padding(12)
        }
        .frame(width: width, height: height)
    }
}

// MARK: - Ligne de programme EPG

struct EpgRow: View {
    let program: EPGProgram
    var live: Bool = false

    var body: some View {
        HStack(spacing: 12) {
            Text(epgClock(program.start))
                .font(.system(size: 25.5, weight: .semibold))
                .foregroundColor(.white)
                .frame(width: 78, alignment: .leading)
            Text(program.title)
                .font(.system(size: 25.5, weight: live ? .bold : .semibold))
                .foregroundColor(.white)
                .lineLimit(1)
            Spacer(minLength: 0)
        }
        .frame(width: 1059, alignment: .leading)
    }
}

// MARK: - Barre de progression (chargement d'une source)

struct ProgressBarView: View {
    let progress: Double
    let status: String
    var width: CGFloat = 840

    var body: some View {
        let p = max(0.0, min(1.0, progress))
        return VStack(spacing: 12) {
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.white.opacity(0.22))
                    .frame(width: width, height: 15)
                Capsule()
                    .fill(Color.white)
                    .frame(width: max(12, width * CGFloat(p)), height: 15)
            }
            if !status.isEmpty {
                Text(status)
                    .font(.system(size: 22.5, weight: .semibold))
                    .foregroundColor(.white)
                    .lineLimit(1)
            }
        }
    }
}
