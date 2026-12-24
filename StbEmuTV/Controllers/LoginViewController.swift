import UIKit

class LoginViewController: UIViewController {

    var profileKind: ProfileKind = .stalker
    var onComplete: ((MediaProfile) -> Void)?

    private let profileStack = UIStackView()
    private let portalField = UITextField()
    private let usernameField = UITextField()
    private let passwordField = UITextField()
    private let connectButton = UIButton()
    private let profileNameField = UITextField()
    private let colorMenuView = UIView()

    override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
        setupRemoteControl()
        updateFieldsVisibility()
    }

    private func setupUI() {
        view.backgroundColor = UIColor.systemBackground

        let titleLabel = UILabel()
        titleLabel.text = profileKind == .stalker ? "Stalker MAG" : "Xtream Codes"
        titleLabel.font = .systemFont(ofSize: 28, weight: .bold)
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(titleLabel)

        profileNameField.placeholder = "Nom du profil"
        profileNameField.borderStyle = .roundedRect
        profileNameField.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(profileNameField)

        profileStack.axis = .vertical
        profileStack.spacing = 12
        profileStack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(profileStack)

        portalField.placeholder = "URL du portail (http://host:port)"
        portalField.borderStyle = .roundedRect
        profileStack.addArrangedSubview(portalField)

        usernameField.placeholder = "Nom d'utilisateur"
        usernameField.borderStyle = .roundedRect
        profileStack.addArrangedSubview(usernameField)

        passwordField.placeholder = "Mot de passe"
        passwordField.borderStyle = .roundedRect
        passwordField.isSecureTextEntry = true
        profileStack.addArrangedSubview(passwordField)

        connectButton.setTitle("Connecter", for: .normal)
        connectButton.backgroundColor = .systemBlue
        connectButton.setTitleColor(.white, for: .normal)
        connectButton.layer.cornerRadius = 8
        connectButton.addTarget(self, action: #selector(connectTapped), for: .touchUpInside)
        connectButton.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(connectButton)

        colorMenuView.backgroundColor = UIColor.black.withAlphaComponent(0.8)
        colorMenuView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(colorMenuView)

        NSLayoutConstraint.activate([
            titleLabel.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 40),
            titleLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),

            profileNameField.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 24),
            profileNameField.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            profileNameField.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            profileNameField.heightAnchor.constraint(equalToConstant: 44),

            profileStack.topAnchor.constraint(equalTo: profileNameField.bottomAnchor, constant: 24),
            profileStack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            profileStack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),

            connectButton.topAnchor.constraint(equalTo: profileStack.bottomAnchor, constant: 24),
            connectButton.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            connectButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            connectButton.heightAnchor.constraint(equalToConstant: 48),

            colorMenuView.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),
            colorMenuView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            colorMenuView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            colorMenuView.heightAnchor.constraint(equalToConstant: 50)
        ])

        addColorMenu()
    }

    private func addColorMenu() {
        let buttons: [(RemoteControlHandler.ColorButton, String, String)] = [
            (.red, "SAVE", "Sauvegarder"),
            (.green, "CONNECT", "Connecter"),
            (.yellow, "TEST", "Tester"),
            (.blue, "BACK", "Retour")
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
        RemoteControlHandler().onAction = { [weak self] action in
            guard let self = self else { return }
            self.handleAction(action)
        }
    }

    private func handleAction(_ action: RemoteControlHandler.Action) {
        switch action {
        case .select: connectTapped()
        case .back: navigationController?.popViewController(animated: true)
        case .colorButton(.red): saveProfile()
        case .colorButton(.green): connectTapped()
        case .colorButton(.yellow): testConnection()
        case .colorButton(.blue): navigationController?.popViewController(animated: true)
        default: break
        }
    }

    private func updateFieldsVisibility() {
        usernameField.isHidden = profileKind != .stalker && profileKind != .xtream
        passwordField.isHidden = profileKind != .stalker && profileKind != .xtream
    }

    @objc private func connectTapped() {
        guard let portal = portalField.text, !portal.isEmpty else {
            showError("URL du portail requise")
            return
        }

        let profile = MediaProfile(
            name: profileNameField.text ?? "Profil",
            kind: profileKind,
            portalURL: portal,
            username: usernameField.text,
            password: passwordField.text
        )

        let service = createService(for: profile)
        service.login { [weak self] success in
            guard let self = self else { return }
            if success {
                self.saveProfile()
                self.onComplete?(profile)
                self.navigationController?.popViewController(animated: true)
            } else {
                self.showError("Connexion échouée")
            }
        }
    }

    @objc private func saveProfile() {
        guard let portal = portalField.text, !portal.isEmpty else { return }

        let profile = MediaProfile(
            name: profileNameField.text ?? "Profil",
            kind: profileKind,
            portalURL: portal,
            username: usernameField.text,
            password: passwordField.text
        )

        UserDefaults.standard.set(profile.name, forKey: "currentProfile")
        let data = try? JSONEncoder().encode(profile)
        UserDefaults.standard.set(data, forKey: "profile_\(profile.id)")

        var profiles = loadProfiles()
        if let index = profiles.firstIndex(where: { $0.id == profile.id }) {
            profiles[index] = profile
        } else {
            profiles.append(profile)
        }
        let profilesData = try? JSONEncoder().encode(profiles)
        UserDefaults.standard.set(profilesData, forKey: "profiles")

        onComplete?(profile)
        navigationController?.popViewController(animated: true)
    }

    @objc private func testConnection() {
        guard let portal = portalField.text, !portal.isEmpty else {
            showError("URL du portail requise")
            return
        }

        let service = createService(for: MediaProfile(
            name: "", kind: profileKind, portalURL: portal,
            username: usernameField.text, password: passwordField.text
        ))

        showLoading()
        service.login { [weak self] success in
            DispatchQueue.main.async {
                self?.hideLoading()
                if success {
                    self?.showSuccess("Connexion réussie")
                } else {
                    self?.showError("Connexion échouée")
                }
            }
        }
    }

    private func createService(for profile: MediaProfile) -> LoginServiceProtocol {
        switch profile.kind {
        case .stalker:
            return StalkerService(
                portal: profile.portalURL ?? "",
                user: profile.username ?? "",
                pass: profile.password ?? ""
            )
        case .xtream:
            return XtreamService(
                portal: profile.portalURL ?? "",
                user: profile.username ?? "",
                pass: profile.password ?? ""
            )
        default:
            return StalkerService(portal: "", user: "", pass: "")
        }
    }

    private func loadProfiles() -> [MediaProfile] {
        guard let data = UserDefaults.standard.data(forKey: "profiles"),
              let profiles = try? JSONDecoder().decode([MediaProfile].self, from: data) else {
            return []
        }
        return profiles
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

    private func showLoading() {
        let alert = UIAlertController(title: "Chargement...", message: nil, preferredStyle: .alert)
        present(alert, animated: true)
    }

    private func hideLoading() {
        view.window?.rootViewController?.dismiss(animated: true)
    }

    @objc private func colorButtonTapped(_ sender: UIButton) {}
}

protocol LoginServiceProtocol {
    func login(completion: @escaping (Bool) -> Void)
}

extension StalkerService: LoginServiceProtocol {
    func login(completion: @escaping (Bool) -> Void) {
        login { result in
            completion(result.success)
        }
    }
}

extension XtreamService: LoginServiceProtocol {
    func login(completion: @escaping (Bool) -> Void) {
        Task {
            let result = try? await self.login()
            completion(result ?? false)
        }
    }
}
