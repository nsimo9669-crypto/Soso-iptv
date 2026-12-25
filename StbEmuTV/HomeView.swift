import SwiftUI

struct HomeView: View {
    @EnvironmentObject var app: AppModel
    @FocusState private var focus: HomeFocus?

    enum HomeFocus: Hashable {
        case row(Int)
        case tile(String)
    }

    private var rows: [HomeRow] { app.homeRows() }

    var body: some View {
        ZStack(alignment: .topLeading) {
            listPanel
            tilesRow
        }
        .onExitCommand { app.back() }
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
                                    showStar: app.section != "info",
                                    isFav: app.isFavCat(app.section, r.id),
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
                Color.black.opacity(0.16)
                Text(label)
                    .font(.system(size: 34, weight: .bold))
                    .kerning(2)
                    .foregroundColor(.white)
                    .shadow(color: .black.opacity(0.65), radius: 6, x: 0, y: 2)
            }
            .frame(width: 368, height: 142)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(active ? Color.white : Color(hex: 0x3C82FF, alpha: 0.45),
                            lineWidth: active ? 3 : 2)
            )
            .scaleEffect(active ? 1.0 : 0.94)
        }
        .buttonStyle(PlainButtonStyle())
        .focused($focus, equals: .tile(id))
    }

    // MARK: actions

    private func activate(_ r: HomeRow) {
        let sec = app.section
        if sec == "info" {
            switch r.id {
            case "profils", "profil": app.go(.profiles)
            case "parametres": app.go(.settings)
            default: app.go(.info(view: r.id))
            }
            return
        }
        if sec == "tv" {
            app.go(.tv(catId: r.id, title: r.title))
        } else {
            app.openGrid(section: sec, catId: r.id, title: r.title)
        }
    }
}
