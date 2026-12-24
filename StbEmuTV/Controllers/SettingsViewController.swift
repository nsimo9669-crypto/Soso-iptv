import UIKit

class SettingsViewController: UIViewController {

    private let remoteHandler = RemoteControlHandler()
    private let tableView = UITableView()
    private let colorMenuView = UIView()

    override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
        setupRemoteControl()
    }

    private func setupUI() {
        view.backgroundColor = UIColor.systemBackground
        title = "Paramètres"

        tableView.delegate = self
        tableView.dataSource = self
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "SettingsCell")
        tableView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tableView)

        colorMenuView.backgroundColor = UIColor.black.withAlphaComponent(0.8)
        colorMenuView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(colorMenuView)

        NSLayoutConstraint.activate([
            tableView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: colorMenuView.topAnchor),

            colorMenuView.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),
            colorMenuView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            colorMenuView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            colorMenuView.heightAnchor.constraint(equalToConstant: 50)
        ])

        addColorMenu()
    }

    private func addColorMenu() {
        let buttons: [(RemoteControlHandler.ColorButton, String, String)] = [
            (.red, "BACK", "Retour"),
            (.green, "SAVE", "Sauvegarder"),
            (.yellow, "RESET", "Réinitialiser"),
            (.blue, "CLOSE", "Fermer")
        ]

        let stack = UIStackView()
        stack.axis = .horizontal
        stack.spacing = 8
        stack.distribution = .fillEqually

        for (color, label, title) in buttons {
            let btn = UIButton(type: .system)
            btn.setTitle(label, for: .normal)
            btn.titleLabel?.font = .systemFont(ofSize: 12, weight: .bold)
            btn.backgroundColor = getColorForButton(color).withAlphaComponent(0.2)
            btn.setTitleColor(getColorForButton(color), for: .normal)
            btn.layer.cornerRadius = 6
            btn.layer.borderWidth = 1
            btn.layer.borderColor = getColorForButton(color).cgColor

            btn.addTarget(self, action: #selector(colorButtonTapped(_:)), for: .touchUpInside)
            stack.addArrangedSubview(btn)
        }

        stack.translatesAutoresizingMaskIntoConstraints = false
        colorMenuView.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: colorMenuView.topAnchor),
            stack.leadingAnchor.constraint(equalTo: colorMenuView.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: colorMenuView.trailingAnchor),
            stack.bottomAnchor.constraint(equalTo: colorMenuView.bottomAnchor),
            stack.heightAnchor.constraint(equalTo: colorMenuView.heightAnchor)
        ])
    }

    private func getColorForButton(_ color: RemoteControlHandler.ColorButton) -> UIColor {
        switch color {
        case .red: return .systemRed
        case .green: return .systemGreen
        case .yellow: return .systemYellow
        case .blue: return .systemBlue
        default: return .white
        }
    }

    private func setupRemoteControl() {
        remoteHandler.onAction = { [weak self] action in
            guard let self = self else { return }
            self.handleAction(action)
        }
    }

    private func handleAction(_ action: RemoteControlHandler.Action) {
        switch action {
        case .back: navigationController?.popViewController(animated: true)
        case .colorButton(.red): navigationController?.popViewController(animated: true)
        case .colorButton(.green): saveSettings()
        case .colorButton(.yellow): resetSettings()
        case .colorButton(.blue): navigationController?.popViewController(animated: true)
        default: break
        }
    }

    private func saveSettings() {
        showSuccess("Paramètres sauvegardés")
    }

    private func resetSettings() {
        let alert = UIAlertController(title: "Réinitialiser", message: "Voulez-vous réinitialiser les paramètres ?", preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Annuler", style: .cancel))
        alert.addAction(UIAlertAction(title: "Réinitialiser", style: .destructive) { _ in
            UserDefaults.standard.removeObject(forKey: "settings")
            self.showSuccess("Paramètres réinitialisés")
        })
        present(alert, animated: true)
    }

    private func showSuccess(_ message: String) {
        let alert = UIAlertController(title: "Succès", message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
    }

    @objc private func colorButtonTapped(_ sender: UIButton) {}
}

extension SettingsViewController: UITableViewDataSource {
    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        return 5
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "SettingsCell", for: indexPath)

        let settings = [
            ("🌐", "Réseau"),
            ("🎨", "Apparence"),
            ("🔊", "Audio"),
            ("📡", "Cast / AirPlay"),
            ("ℹ️", "À propos")
        ]

        cell.textLabel?.text = settings[indexPath.row].1
        cell.textLabel?.font = .systemFont(ofSize: 16)

        return cell
    }
}

extension SettingsViewController: UITableViewDelegate {
    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
    }
}
