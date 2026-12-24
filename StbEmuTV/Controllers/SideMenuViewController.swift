import UIKit

class SideMenuViewController: UIViewController {

    private let menuItems = [
        ("🏠", "Accueil", MainMenuViewController.self),
        ("📺", "TV en direct", TVPlayerViewController.self),
        ("🎬", "VOD", VideoPlayerViewController.self),
        ("📻", "Radio", RadioPlayerViewController.self),
        ("📅", "Guide EPG", EPGViewController.self),
        ("⚙️", "Paramètres", SettingsViewController.self),
        ("ℹ️", "À propos", AboutViewController.self)
    ]

    private let tableView = UITableView()
    private let remoteHandler = RemoteControlHandler()

    override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
        setupRemoteControl()
    }

    private func setupUI() {
        view.backgroundColor = UIColor.systemBackground
        title = "Menu"

        tableView.delegate = self
        tableView.dataSource = self
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "MenuCell")
        tableView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tableView)

        NSLayoutConstraint.activate([
            tableView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor)
        ])
    }

    private func setupRemoteControl() {
        remoteHandler.onAction = { [weak self] action in
            guard let self = self else { return }
            self.handleAction(action)
        }
    }

    private func handleAction(_ action: RemoteControlHandler.Action) {
        switch action {
        case .select: break
        case .back: navigationController?.popViewController(animated: true)
        default: break
        }
    }
}

extension SideMenuViewController: UITableViewDataSource {
    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        menuItems.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "MenuCell", for: indexPath)
        let (icon, title, _) = menuItems[indexPath.row]

        cell.textLabel?.text = "\(icon)  \(title)"
        cell.textLabel?.font = .systemFont(ofSize: 16, weight: .medium)
        cell.accessoryType = .disclosureIndicator

        return cell
    }
}

extension SideMenuViewController: UITableViewDelegate {
    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let (_, _, viewControllerClass) = menuItems[indexPath.row]

        if let vc = viewControllerClass.init() {
            navigationController?.pushViewController(vc, animated: true)
        }
    }
}
