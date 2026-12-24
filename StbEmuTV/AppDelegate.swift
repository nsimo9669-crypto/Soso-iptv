import UIKit

@main
class AppDelegate: UIResponder, UIApplicationDelegate {

    var window: UIWindow?

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        window = UIWindow(frame: UIScreen.main.bounds)
        window?.rootViewController = NavigationController()
        window?.makeKeyAndVisible()
        return true
    }

    func application(_ application: UIApplication,
                     configurationForConnecting connectingSession: UISession?,
                     options: UIApplication.SessionConnectionOptions) -> UIApplicationConfiguration {
        return UIApplicationConfiguration()
    }
}

class NavigationController: UINavigationController {

    override func viewDidLoad() {
        super.viewDidLoad()
        navigationBar.prefersLargeTitles = true
        navigationBar.barTintColor = UIColor.systemBackground
        navigationBar.tintColor = UIColor.systemBlue
    }
}
