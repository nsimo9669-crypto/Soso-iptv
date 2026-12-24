import UIKit

class M3USettingsViewController: UIViewController {

    private let m3uService = M3UService()
    private let remoteHandler = RemoteControlHandler()

    private let urlField = UITextField()
    private let fileButton = UIButton()
    private let tableView = UITableView()
    private let colorMenuView = UIView()

    override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
        setupRemoteControl()
        loadSavedURL()
    }

    private func setupUI() {
        view.backgroundColor = UIColor.systemBackground
        title = "Playlist M3U"

        urlField.placeholder = "https://example.com/playlist.m3u"
        urlField.borderStyle = .roundedRect
        urlField.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(urlField)

        fileButton.setTitle("📁 Upload fichier M3U", for: .normal)
        fileButton.backgroundColor = .systemBlue
        fileButton.setTitleColor(.white, for: .normal)
        fileButton.layer.cornerRadius = 8
        fileButton.addTarget(self, action: #selector(uploadFileTapped), for: .touchUpInside)
        fileButton.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(fileButton)

        tableView.delegate = self
        tableView.dataSource = self
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "M3UCell")
        tableView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tableView)

        colorMenuView.backgroundColor = UIColor.black.withAlphaComponent(0.8)
        colorMenuView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(colorMenuView)

        NSLayoutConstraint.activate([
            urlField.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 20),
            urlField.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            urlField.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            urlField.heightAnchor.constraint(equalToConstant: 44),

            fileButton.topAnchor.constraint(equalTo: urlField.bottomAnchor, constant: 16),
            fileButton.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            fileButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            fileButton.heightAnchor.constraint(equalToConstant: 48),

            tableView.topAnchor.constraint(equalTo: fileButton.bottomAnchor, constant: 16),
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
            (.green, "LOAD", "Charger"),
            (.yellow, "SAVE", "Sauvegarder"),
            (.blue, "DELETE", "Supprimer")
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
        case .colorButton(.green): loadPlaylist()
        case .colorButton(.yellow): saveSettings()
        case .colorButton(.blue): deletePlaylist()
        default: break
        }
    }

    @objc private func uploadFileTapped() {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.m3u, .plainText])
        picker.delegate = self
        present(picker, animated: true)
    }

    @objc private func loadPlaylist() {
        guard let url = urlField.text, !url.isEmpty else {
            showError("URL requise")
            return
        }

        showLoading()
        m3uService.fetch(urlString: url) { [weak self] result in
            DispatchQueue.main.async {
                self?.hideLoading()
                switch result {
                case .success(let playlist):
                    self?.displayChannels(playlist.channels)
                    self?.saveSettings()
                case .failure(let error):
                    self?.showError("Erreur: \(error.localizedDescription)")
                }
            }
        }
    }

    private func saveSettings() {
        UserDefaults.standard.set(urlField.text, forKey: "m3u_url")
        showSuccess("Paramètres sauvegardés")
    }

    private func deletePlaylist() {
        let alert = UIAlertController(title: "Supprimer", message: "Voulez-vous supprimer la playlist sauvegardée ?", preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Annuler", style: .cancel))
        alert.addAction(UIAlertAction(title: "Supprimer", style: .destructive) { _ in
            UserDefaults.standard.removeObject(forKey: "m3u_url")
            self.tableView.reloadData()
            self.showSuccess("Playlist supprimée")
        })
        present(alert, animated: true)
    }

    private func loadSavedURL() {
        if let url = UserDefaults.standard.string(forKey: "m3u_url") {
            urlField.text = url
        }
    }

    private func displayChannels(_ channels: [Channel]) {
        tableView.reloadData()
    }

    private func showLoading() {
        let alert = UIAlertController(title: "Chargement...", message: nil, preferredStyle: .alert)
        present(alert, animated: true)
    }

    private func hideLoading() {
        view.window?.rootViewController?.dismiss(animated: true)
    }

    private func showError(_ message: String) {
        let alert = UIAlertController(title: "Erreur", message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
    }

    private func showSuccess(_ message: String) {
        let alert = UIAlertController(title: "Succès", message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
    }

    @objc private func colorButtonTapped(_ sender: UIButton) {}
}

extension M3USettingsViewController: UITableViewDataSource {
    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        return 0
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "M3UCell", for: indexPath)
        cell.textLabel?.text = "Chaîne \(indexPath.row + 1)"
        return cell
    }
}

extension M3USettingsViewController: UITableViewDelegate {
    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
    }
}

extension M3USettingsViewController: UIDocumentPickerDelegate {
    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        guard let url = urls.first else { return }

        do {
            let localPath = try m3uService.uploadFile(from: url)
            urlField.text = localPath
            showSuccess("Fichier uploadé")
        } catch {
            showError("Erreur upload: \(error.localizedDescription)")
        }
    }
}
