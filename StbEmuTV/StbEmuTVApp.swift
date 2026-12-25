import SwiftUI

@main
struct StbEmuTVApp: App {
    @StateObject private var app = AppModel()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(app)
        }
    }
}

struct RootView: View {
    @EnvironmentObject var app: AppModel

    var body: some View {
        GeometryReader { geo in
            let scale = geo.size.width / 1280
            ZStack(alignment: .topLeading) {
                Color(hex: 0x02071C)
                ZStack(alignment: .topLeading) {
                    BgView()
                        .frame(width: 1280, height: 720)
                    screen
                    ClockView()
                    Text("30702.3.18")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.white.opacity(0.42))
                        .position(x: 1280 - 72, y: 720 - 14)
                    if app.loading {
                        ProgressBarView(progress: app.loadProgress, status: app.loadStatus, width: 560)
                            .position(x: 640, y: 34)
                    }
                }
                .frame(width: 1280, height: 720, alignment: .topLeading)
                .scaleEffect(scale, anchor: .topLeading)
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
        }
        .ignoresSafeArea()
        .fullScreenCover(item: $app.player) { item in
            PlayerView(item: item)
                .environmentObject(app)
        }
    }

    @ViewBuilder private var screen: some View {
        switch app.route {
        case .home:
            HomeView()
        case .tv(let catId, let title):
            TvView(catId: catId, title: title)
        case .grid(let section, let catId, let title):
            GridView(section: section, catId: catId, title: title)
        case .episodes:
            EpisodesView()
        case .info(let view):
            InfoView(view: view)
        case .sourceForm(let id):
            SourceFormView(sourceId: id)
        }
    }
}
