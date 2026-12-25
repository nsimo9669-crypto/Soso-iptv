import SwiftUI

struct HomeView: View {
    @EnvironmentObject var app: AppModel
    @FocusState private var focus: HomeFocus?

    enum HomeFocus: Hashable {
        case row(Int)
        case tile(String)
    }

    private var rows: [HomeRow] { app.homeRows() }

    private var showStars: Bool {
        app.section == "live" || app.section == "vod" || app.section == "series" || app.section == "sources"
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            listPanel
            tilesRow
        }
        .onExitCommand { app.back() }
        .onChange(of: focus) { f in
            if case .tile(let id) = f, id != app.section {
                app.section = id
            }
        }
        .onMoveCommand { dir in
            if case .row = focus {
                switch dir {
                case .left: switchSection(-1)
                case .right: switchSection(1)
                default: break
                }
            }
        }
    }

    // MARK: liste

    private var listPanel: some View {
        ScrollViewReader { proxy in
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 10) {
                    ForEach(Array(rows.enumerated()), id: \.element.id) { idx, r in
                        Button {
                            activate(r)
                        } label: {
                            RowView(title: r.title,
                                    showCat: r.isCat,
                                    showStar: showStars,
                                    isFav: rowIsFav(r),
                                    selected: focus == .row(idx))
                        }
                        .buttonStyle(PlainButtonStyle())
                        .focused($focus, equals: .row(idx))
                        .id(idx)
                    }
                }
                .padding(10)
            }
            .frame(width: 460, height: 464, alignment: .top)
            .background(RoundedRectangle(cornerRadius: 10).fill(Color(hex: 0x08206E, alpha: 0.40)))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color(hex: 0x5A96FF, alpha: 0.20), lineWidth: 1))
            .offset(x: 410, y: 44)
            .onChange(of: focus) { f in
                if case .row(let i) = f {
                    withAnimation(.easeOut(duration: 0.15)) { proxy.scrollTo(i, anchor: .center) }
                }
            }
        }
    }

    private func rowIsFav(_ r: HomeRow) -> Bool {
        if app.section == "sources" {
            return r.id == "src:" + app.activeSourceId
        }
        if app.section == "reglages" { return false }
        return app.isFavCat(app.section, r.id)
    }

    // MARK: tuiles du bas

    private var tilesRow: some View {
        let list = AppModel.sections
        let pos = list.firstIndex(of: app.section) ?? 0
        let prev = list[(pos - 1 + list.count) % list.count]
        let next = list[(pos + 1) % list.count]
        return HStack(spacing: 22) {
            tileView(prev, active: false)
            tileView(app.section, active: true)
            tileView(next, active: false)
        }
        .frame(width: 1280, alignment: .center)
        .offset(y: 720 - 44 - 142)
    }

    private func tileView(_ id: String, active: Bool) -> some View {
        let label = AppModel.tileLabel(id)
        let imgName = AppModel.tileImage(id)
        let focused = (focus == .tile(id))
        let fontSize: CGFloat = label.count > 6 ? 25 : (label.count > 4 ? 29 : 34)
        return Button {
            if id == app.section {
                focus = .row(0)
            } else {
                app.section = id
                focus = .tile(id)
            }
        } label: {
            ZStack {
                if let ui = loadBundleImage(imgName, ext: "png") {
                    Image(uiImage: ui).resizable().scaledToFill().frame(width: 368, height: 142).clipped()
                } else {
                    Color(hex: 0x1B5FE3)
                }
                Color.black.opacity(0.18)
                Text(label)
                    .font(.system(size: fontSize, weight: .bold))
                    .kerning(1.5)
                    .foregroundColor(.white)
                    .shadow(color: .black.opacity(0.65), radius: 6, x: 0, y: 2)
            }
            .frame(width: 368, height: 142)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(active ? Color.white : (focused ? Color.white.opacity(0.85) : Color(hex: 0x3C82FF, alpha: 0.45)),
                            lineWidth: active ? 3 : 2)
            )
            .scaleEffect(active ? (focused ? 1.04 : 1.0) : 0.94)
        }
        .buttonStyle(PlainButtonStyle())
        .focused($focus, equals: .tile(id))
    }

    // MARK: actions

    private func switchSection(_ dir: Int) {
        let list = AppModel.sections
        guard let i = list.firstIndex(of: app.section) else { return }
        let n = (i + dir + list.count) % list.count
        app.section = list[n]
    }

    private func activate(_ r: HomeRow) {
        let sec = app.section
        switch sec {
        case "sources":
            if r.id == "add" {
                app.go(.addSource)
            } else if r.id.hasPrefix("src:") {
                let id = String(r.id.dropFirst(4))
                if let s = app.sources.first(where: { $0.id == id }) {
                    app.activateSource(s)
                }
            }
        case "reglages":
            switch r.id {
            case "apropos":
                app.go(.info(view: "apropos"))
            case "support":
                app.go(.info(view: "support"))
            case "clear":
                app.clearFavorites()
            default:
                break
            }
        case "live":
            app.go(.tv(catId: r.id, title: r.title))
        default:
            app.openGrid(section: sec, catId: r.id, title: r.title)
        }
    }
}
