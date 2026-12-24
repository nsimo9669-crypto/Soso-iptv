import UIKit

class MainMenuViewController: UIViewController {

    private let profileService = ProfileService()
    private let remoteHandler = RemoteControlHandler()
    private var currentProfile: MediaProfile?

    private let titleLabel = UILabel()
    private let profileLabel = UILabel()
    private let categoriesStack = UIStackView()
    private let quickActionsStack = UIStackView()
    private let colorMenuView = UIView()

    override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
        setupRemoteControl()
        loadProfile()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        refreshData()
    }

    private func setupUI() {
        view.backgroundColor = UIColor.systemBackground

        titleLabel.text = "StbEmuTV"
        titleLabel.font = .systemFont(ofSize: 28, weight: .bold)
        titleLabel.textColor = .primaryLabel
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(titleLabel)

        profileLabel.text = "Sélectionnez un profil"
        profileLabel.font = .systemFont(ofSize: 16, weight: .medium)
        profileLabel.textColor = .secondaryLabel
        profileLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(profileLabel)

        categoriesStack.axis = .vertical
        categoriesStack.spacing = 8
        categoriesStack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(categoriesStack)

        quickActionsStack.axis = .horizontal
        quickActionsStack.spacing = 12
        quickActionsStack.distribution = .fillEqually
        quickActionsStack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(quickActionsStack)

        colorMenuView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(colorMenuView)

        NSLayoutConstraint.activate([
            titleLabel.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 24),
            titleLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),

            profileLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 8),
            profileLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),

            categoriesStack.topAnchor.constraint(equalTo: profileLabel.bottomAnchor, constant: 24),
            categoriesStack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            categoriesStack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            categoriesStack.heightAnchor.constraint(equalToConstant: 200),

            quickActionsStack.bottomAnchor.constraint(equalTo: colorMenuView.topAnchor, constant: -16),
            quickActionsStack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            quickActionsStack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            quickActionsStack.heightAnchor.constraint(equalToConstant: 50),

            colorMenuView.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -16),
            colorMenuView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            colorMenuView.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            colorMenuView.heightAnchor.constraint(equalToConstant: 44)
        ])

        addColorMenu()
    }

    private func addColorMenu() {
        let buttons: [(RemoteControlHandler.ColorButton, String, String)] = [
            (.red, "FAV", "Favoris"),
            (.green, "SEARCH", "Recherche"),
            (.yellow, "SETTINGS", "Paramètres"),
            (.blue, "INFO", "Info")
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
        case .select: break
        case .back:
            navigationController?.popViewController(animated: true)
        case .colorButton(let color):
            handleColorButton(color)
        default: break
        }
    }

    private func handleColorButton(_ color: RemoteControlHandler.ColorButton) {
        switch color {
        case .red: showFavorites()
        case .green: showSearch()
        case .yellow: showSettings()
        case .blue: showChannelInfo()
        default: break
        }
    }

    private func loadProfile() {
        currentProfile = profileService.currentProfile
        if let profile = currentProfile {
            profileLabel.text = "Profil : \(profile.name)"
        }
    }

    private func refreshData() {
        categoriesStack.arrangedSubviews.forEach { $0.removeFromSuperview() }

        let categories = ["Toutes les chaînes", "Généralistes", "Sport HD", "Cinéma & Séries", "Documentaires"]
        for (index, category) in categories.enumerated() {
            let button = UIButton(type: .system)
            button.setTitle(category, for: .normal)
            button.titleLabel?.font = .systemFont(ofSize: 16, weight: .medium)
            button.backgroundColor = index == 0 ? UIColor.systemBlue.withAlphaComponent(0.1) : .clear
            button.setTitleColor(index == 0 ? .systemBlue : .primaryLabel, for: .normal)
            button.layer.cornerRadius = 8
            button.layer.borderWidth = 0.5
            button.layer.borderColor = UIColor.separator.cgColor

            button.addTarget(self, action: #selector(categoryTapped(_:)), for: .touchUpInside)
            categoriesStack.addArrangedSubview(button)
        }
    }

    @objc private func categoryTapped(_ sender: UIButton) {
        let tvPlayer = TVPlayerViewController()
        tvPlayer.category = sender.title
        navigationController?.pushViewController(tvPlayer, animated: true)
    }

    private func showFavorites() {
        let alert = UIAlertController(title: "Favoris", message: "Liste des favoris", preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
    }

    private func showSearch() {}
    private func showSettings() {}
    private func showChannelInfo() {}

    @objc private func colorButtonTapped(_ sender: UIButton) {
        // Gestion des boutons colorés
    }
}

final class ProfileService {
    var currentProfile: MediaProfile? {
        get {
            guard let data = UserDefaults.standard.data(forKey: "currentProfile"),
                  let profile = try? JSONDecoder().decode(MediaProfile.self, from: data) else {
                return nil
            }
            return profile
        }
        set {
            if let profile = newValue {
                let data = try? JSONEncoder().encode(profile)
                UserDefaults.standard.set(data, forKey: "currentProfile")
            } else {
                UserDefaults.standard.removeObject(forKey: "currentProfile")
            }
        }
    }

    func loadProfiles() -> [MediaProfile] {
        guard let data = UserDefaults.standard.data(forKey: "profiles"),
              let profiles = try? JSONDecoder().decode([MediaProfile].self, from: data) else {
            return []
        }
        return profiles
    }

    func saveProfile(_ profile: MediaProfile) {
        var profiles = loadProfiles()
        if let index = profiles.firstIndex(where: { $0.id == profile.id }) {
            profiles[index] = profile
        } else {
            profiles.append(profile)
        }
        let data = try? JSONEncoder().encode(profiles)
        UserDefaults.standard.set(data, forKey: "profiles")
        currentProfile = profile
    }

    func deleteProfile(_ profile: MediaProfile) {
        var profiles = loadProfiles()
        profiles.removeAll { $0.id == profile.id }
        let data = try? JSONEncoder().encode(profiles)
        UserDefaults.standard.set(data, forKey: "profiles")
    }
}
