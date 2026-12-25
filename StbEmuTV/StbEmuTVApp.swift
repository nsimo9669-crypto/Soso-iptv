import SwiftUI

@main
struct StbEmuTVApp: App {
    @StateObject private var app = AppModel()

    init() {
        AudioSessionSetup.configure()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(app)
        }
    }
}

struct RootView: View {
    @EnvironmentObject var app: AppModel
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color(hex: 0x02071C)
            ZStack(alignment: .topLeading) {
                BgView()
                    .frame(width: 1920, height: 1080)
                screen
                if app.settings.clockShow {
                    ClockView()
                }
                Text("30702.3.18")
                    .font(.system(size: 19.5, weight: .semibold))
                    .foregroundColor(.white.opacity(0.42))
                    .position(x: 1920 - 108, y: 1080 - 21)
                if app.loading {
                    ProgressBarView(progress: app.loadProgress, status: app.loadStatus, width: 840)
                        .position(x: 960, y: 30)
                }
            }
            .frame(width: 1920, height: 1080, alignment: .topLeading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .ignoresSafeArea()
        .fullScreenCover(item: $app.player) { item in
            PlayerView(item: item)
                .environmentObject(app)
        }
        .onAppear { Veille.shared.activer() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Veille.shared.activer()
            } else if phase == .background {
                Veille.shared.desactiver()
            }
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
        case .sourcesOptions:
            SourcesOptionsView()
        case .sourceMenu(let id):
            SourceMenuView(sourceId: id)
        case .portals:
            PortalsView()
        case .favGenres:
            GenresPickerView(mode: "fav")
        case .deleteGenres:
            GenresPickerView(mode: "del")
        case .settings:
            SettingsView()
        case .backup:
            BackupView()
        case .recherche:
            GlobalSearchView()
        }
    }
}
