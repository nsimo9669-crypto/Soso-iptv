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
            tabBar
        }
        .onExitCommand { app.back() }
        .onChange(of: focus) { f in
            guard let cur = f else { return }
            switch cur {
            case .tile(let id):
                if id != app.section { app.section = id }
            case .row(let i):
                if i >= rows.count && !rows.isEmpty {
                    focus = .row(rows.count - 1)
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
                        .onMoveCommand { dir in
                            switch dir {
                            case .left: switchSection(-1, keepRow: idx)
                            case .right: switchSection(1, keepRow: idx)
                            default: break
                            }
                        }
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

    // MARK: barre d'onglets (positions fixes : Live, VOD, Serie, Sources, Réglages)

    private var tabBar: some View {
        let list = AppModel.sections
        return HStack(spacing: 14) {
            ForEach(list, id: \.self) { id in
                tabButton(id)
            }
        }
        .frame(width: 1280, alignment: .center)
        .offset(y: 720 - 34 - 104)
    }

    private func tabButton(_ id: String) -> some View {
        let label = AppModel.tileLabel(id)
        let imgName = AppModel.tileImage(id)
        let active = (app.section == id)
        let focused = (focus == .tile(id))
        let fontSize: CGFloat = label.count > 6 ? 19 : (label.count > 4 ? 23 : 27)
        let list = AppModel.sections
        return Button {
            app.section = id
            focus = .row(0)
        } label: {
            ZStack {
                if let ui = loadBundleImage(imgName, ext: "png") {
                    Image(uiImage: ui).resizable().scaledToFill().frame(width: 226, height: 104).clipped()
                } else {
                    Color(hex: 0x1B5FE3)
                }
                Color.black.opacity(active ? 0.12 : 0.38)
                Text(label)
                    .font(.system(size: fontSize, weight: .bold))
                    .kerning(1)
                    .foregroundColor(.white)
                    .shadow(color: .black.opacity(0.7), radius: 5, x: 0, y: 2)
            }
            .frame(width: 226, height: 104)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(active ? Color.white : Color(hex: 0x3C82FF, alpha: 0.35),
                            lineWidth: active ? 3 : 1.5)
            )
            .scaleEffect(focused ? 1.06 : (active ? 1.0 : 0.96))
            .opacity(active || focused ? 1.0 : 0.82)
        }
        .buttonStyle(PlainButtonStyle())
        .focused($focus, equals: .tile(id))
        .onMoveCommand { dir in
            guard let i = list.firstIndex(of: id) else { return }
            switch dir {
            case .right:
                if i == list.count - 1 { focus = .tile(list[0]) }
            case .left:
                if i == 0 { focus = .tile(list[list.count - 1]) }
            default: break
            }
        }
    }

    // MARK: actions

    private func switchSection(_ dir: Int, keepRow: Int?) {
        let list = AppModel.sections
        guard let i = list.firstIndex(of: app.section) else { return }
        let n = (i + dir + list.count) % list.count
        app.section = list[n]
        let count = app.homeRows().count
        if let r = keepRow, count > 0 {
            focus = .row(min(r, count - 1))
        } else {
            focus = .tile(list[n])
        }
    }

    private func activate(_ r: HomeRow) {
        let sec = app.section
        switch sec {
        case "sources":
            if r.id == "add" {
                app.go(.sourceForm(id: ""))
            } else if r.id == "edit" {
                if let cur = app.currentSource {
                    app.go(.sourceForm(id: cur.id))
                }
            } else if r.id == "delete" {
                if app.sources.count <= 1 {
                    return
                }
                app.deleteActiveSource()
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
