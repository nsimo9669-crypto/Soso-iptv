import SwiftUI

// MARK: - Fond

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
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(.white)
                .shadow(color: .black.opacity(0.35), radius: 2, x: 0, y: 1)
                .position(x: 1280 - 60, y: 26)
        }
    }
}

// MARK: - Petits éléments

struct CatIcon: View {
    var size: CGFloat = 18
    var color: Color = .white
    var body: some View {
        HStack(spacing: size * 0.06) {
            Circle()
                .stroke(color, lineWidth: 1.6)
                .frame(width: size * 0.72, height: size * 0.72)
            Circle()
                .stroke(color, lineWidth: 1.6)
                .frame(width: size * 0.72, height: size * 0.72)
        }
        .frame(width: size * 1.5, height: size)
    }
}

struct HeaderView: View {
    let section: String
    let title: String

    var body: some View {
        HStack(spacing: 6) {
            Text(section + " /")
                .font(.system(size: 24, weight: .semibold))
                .foregroundColor(.white)
            if !title.isEmpty {
                CatIcon(size: 20, color: .white)
                Text("|").font(.system(size: 22, weight: .semibold)).foregroundColor(.white.opacity(0.85))
                Text(title)
                    .font(.system(size: 21, weight: .semibold))
                    .foregroundColor(.white)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .frame(width: 1060, height: 30, alignment: .leading)
        .offset(x: 150, y: 46)
    }
}

// MARK: - Ligne de liste (catégories)

struct RowView: View {
    let title: String
    var showCat: Bool = false
    var showStar: Bool = true
    var isFav: Bool = false
    var selected: Bool = false
    var width: CGFloat = 440
    var height: CGFloat = 54
    var fontSize: CGFloat = 17

    var body: some View {
        HStack(spacing: 9) {
            if showCat {
                CatIcon(size: 20, color: selected ? Theme.selText : .white)
                Text("|")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(selected ? Theme.selText : .white.opacity(0.85))
            }
            Text(title)
                .font(.system(size: fontSize, weight: .semibold))
                .lineLimit(1)
                .foregroundColor(selected ? Theme.selText : .white)
            Spacer(minLength: 0)
            if showStar {
                Image(systemName: isFav ? "star.fill" : "star")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundColor(isFav ? Theme.gold : (selected ? Color(hex: 0x9DB0CF) : Color(hex: 0xCFE2FF)))
            }
        }
        .padding(.horizontal, 14)
        .frame(width: width, height: height)
        .background(
            RoundedRectangle(cornerRadius: 5)
                .fill(LinearGradient(colors: selected ? [Color.white, Color(hex: 0xEEF4FF)] : [Color(hex: 0x2477F5), Color(hex: 0x1B5FE3), Color(hex: 0x1548BD)],
                                     startPoint: .leading, endPoint: .trailing))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 5)
                .stroke(selected ? Color.clear : Color(hex: 0x82B9FF, alpha: 0.25), lineWidth: 1)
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
            VStack(spacing: 5) {
                Image(systemName: symbol)
                    .font(.system(size: 22, weight: .semibold))
                Text(label)
                    .font(.system(size: 11, weight: .semibold))
                    .lineLimit(1)
            }
            .frame(width: 76, height: 76)
            .foregroundColor(focused ? Theme.selText : .white)
            .background(
                Group {
                    if focused {
                        RoundedRectangle(cornerRadius: 7).fill(Color.white)
                    } else {
                        RoundedRectangle(cornerRadius: 7).fill(
                            LinearGradient(colors: [Color(hex: 0x1A54D6, alpha: 0.78), Color(hex: 0x0D2F8C, alpha: 0.78)],
                                           startPoint: .top, endPoint: .bottom))
                    }
                }
            )
            .overlay(RoundedRectangle(cornerRadius: 7).stroke(Color(hex: 0x78AAFF, alpha: 0.25), lineWidth: 1))
        }
        .buttonStyle(PlainButtonStyle())
    }
}

/// Icône de barre d'outils non focusable : la navigation se fait au niveau
/// de l'écran (un seul bouton racine reçoit toutes les flèches).
struct ToolTile: View {
    let symbol: String
    let label: String
    let focused: Bool

    var body: some View {
        VStack(spacing: 5) {
            Image(systemName: symbol)
                .font(.system(size: 22, weight: .semibold))
            Text(label)
                .font(.system(size: 11, weight: .semibold))
                .lineLimit(1)
        }
        .frame(width: 76, height: 76)
        .foregroundColor(focused ? Theme.selText : .white)
        .background(
            Group {
                if focused {
                    RoundedRectangle(cornerRadius: 7).fill(Color.white)
                } else {
                    RoundedRectangle(cornerRadius: 7).fill(
                        LinearGradient(colors: [Color(hex: 0x1A54D6, alpha: 0.78), Color(hex: 0x0D2F8C, alpha: 0.78)],
                                       startPoint: .top, endPoint: .bottom))
                }
            }
        )
        .overlay(RoundedRectangle(cornerRadius: 7).stroke(Color(hex: 0x78AAFF, alpha: 0.25), lineWidth: 1))
    }
}

// MARK: - Affiche (poster) avec visuel généré de secours

struct PosterView: View {
    let item: CatalogItem
    var selected: Bool = false
    var favorite: Bool = false
    var showBadge: Bool = true
    var width: CGFloat = 132
    var height: CGFloat = 182
    var corner: CGFloat = 6

    var body: some View {
        ZStack(alignment: .topLeading) {
            if let p = item.poster, let url = URL(string: p) {
                AsyncImage(url: url) { phase in
                    if let image = phase.image {
                        image.resizable().scaledToFill()
                    } else {
                        generated
                    }
                }
            } else {
                generated
            }
            if showBadge && !item.badge.isEmpty {
                Text(item.badge)
                    .font(.system(size: 9, weight: .bold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(RoundedRectangle(cornerRadius: 3).fill(Color.black.opacity(0.62)))
                    .padding(.top, 6)
                    .padding(.leading, 6)
            }
            Image(systemName: favorite ? "star.fill" : "star")
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(favorite ? Theme.gold : .white)
                .shadow(color: .black.opacity(0.6), radius: 1, x: 0, y: 1)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                .padding(.top, 5)
                .padding(.trailing, 5)
        }
        .frame(width: width, height: height)
        .clipShape(RoundedRectangle(cornerRadius: corner))
        .overlay(
            RoundedRectangle(cornerRadius: corner)
                .stroke(selected ? Color.white : Color.clear, lineWidth: 3)
        )
        .scaleEffect(selected ? 1.04 : 1.0)
    }

    private var generated: some View {
        let c = paletteColors(item.name)
        return ZStack(alignment: .bottomLeading) {
            LinearGradient(colors: [c[0], c[1], c[2]], startPoint: .topLeading, endPoint: .bottomTrailing)
            VStack(alignment: .leading, spacing: 4) {
                if let y = item.year {
                    Text(String(y))
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(.white.opacity(0.8))
                }
                Text(item.name.uppercased())
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(.white)
                    .lineLimit(4)
                    .multilineTextAlignment(.leading)
                    .shadow(color: .black.opacity(0.7), radius: 3, x: 0, y: 1)
            }
            .padding(8)
        }
        .frame(width: width, height: height)
    }
}

// MARK: - Ligne de programme EPG

struct EpgRow: View {
    let program: EPGProgram
    var live: Bool = false

    var body: some View {
        HStack(spacing: 8) {
            Text(epgClock(program.start))
                .font(.system(size: 17, weight: .semibold))
                .foregroundColor(.white)
                .frame(width: 52, alignment: .leading)
            Text(program.title)
                .font(.system(size: 17, weight: live ? .bold : .semibold))
                .foregroundColor(.white)
                .lineLimit(1)
            Spacer(minLength: 0)
        }
        .frame(width: 706, alignment: .leading)
    }
}

// MARK: - Barre de progression (chargement d'une source)

struct ProgressBarView: View {
    let progress: Double
    let status: String
    var width: CGFloat = 560

    var body: some View {
        let p = max(0.0, min(1.0, progress))
        return VStack(spacing: 8) {
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.white.opacity(0.22))
                    .frame(width: width, height: 10)
                Capsule()
                    .fill(Color.white)
                    .frame(width: max(8, width * CGFloat(p)), height: 10)
            }
            if !status.isEmpty {
                Text(status)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(.white)
                    .lineLimit(1)
            }
        }
    }
}
