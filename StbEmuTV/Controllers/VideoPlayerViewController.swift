import UIKit

class VideoPlayerViewController: UIViewController {

    private let playerService = PlayerService()
    private let remoteHandler = RemoteControlHandler()
    var vodItem: VODItem?

    private let playerLayer = VLCMediaPlayerLayer()
    private let titleLabel = UILabel()
    private let descriptionLabel = UILabel()
    private let progressView = UIProgressView(progressViewStyle: .default)
    private let colorMenuView = UIView()

    override func viewDidLoad() {
        super.viewDidLoad()
        setupPlayer()
        setupUI()
        setupRemoteControl()
        loadVOD()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        playerService.play(url: vodItem?.streamURL ?? "")
    }

    private func setupPlayer() {
        view.layer.addSublayer(playerLayer)
        playerService.stateDidChange = { [weak self] state in
            DispatchQueue.main.async { self?.updatePlayerState(state) }
        }
    }

    private func setupUI() {
        view.backgroundColor = .black
        playerLayer.frame = view.bounds

        let infoView = UIView()
        infoView.backgroundColor = UIColor.black.withAlphaComponent(0.7)
        infoView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(infoView)

        titleLabel.text = vodItem?.title ?? "VOD"
        titleLabel.font = .systemFont(ofSize: 20, weight: .bold)
        titleLabel.textColor = .white
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        infoView.addSubview(titleLabel)

        descriptionLabel.text = vodItem?.subtitle ?? ""
        descriptionLabel.font = .systemFont(ofSize: 14)
        descriptionLabel.textColor = .white.withAlphaComponent(0.7)
        descriptionLabel.translatesAutoresizingMaskIntoConstraints = false
        descriptionLabel.numberOfLines = 2
        infoView.addSubview(descriptionLabel)

        progressView.translatesAutoresizingMaskIntoConstraints = false
        progressView.progressTintColor = .systemBlue
        progressView.trackTintColor = UIColor.white.withAlphaComponent(0.3)
        infoView.addSubview(progressView)

        colorMenuView.backgroundColor = UIColor.black.withAlphaComponent(0.8)
        colorMenuView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(colorMenuView)

        NSLayoutConstraint.activate([
            infoView.bottomAnchor.constraint(equalTo: colorMenuView.topAnchor),
            infoView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            infoView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            infoView.heightAnchor.constraint(equalToConstant: 120),

            titleLabel.topAnchor.constraint(equalTo: infoView.topAnchor, constant: 12),
            titleLabel.leadingAnchor.constraint(equalTo: infoView.leadingAnchor, constant: 16),

            descriptionLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 4),
            descriptionLabel.leadingAnchor.constraint(equalTo: infoView.leadingAnchor, constant: 16),
            descriptionLabel.trailingAnchor.constraint(equalTo: infoView.trailingAnchor, constant: -16),

            progressView.topAnchor.constraint(equalTo: descriptionLabel.bottomAnchor, constant: 8),
            progressView.leadingAnchor.constraint(equalTo: infoView.leadingAnchor, constant: 16),
            progressView.trailingAnchor.constraint(equalTo: infoView.trailingAnchor, constant: -16),
            progressView.heightAnchor.constraint(equalToConstant: 4),

            colorMenuView.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),
            colorMenuView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            colorMenuView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            colorMenuView.heightAnchor.constraint(equalToConstant: 50)
        ])

        addColorMenu()
    }

    private func addColorMenu() {
        let buttons: [(RemoteControlHandler.ColorButton, String, String)] = [
            (.red, "FAV", "Favoris"),
            (.green, "INFO", "Info"),
            (.yellow, "SUB", "Sous-titres"),
            (.blue, "SET", "Settings")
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
        case .select:
            playerService.state == .playing ? playerService.pause() : playerService.resume()
        case .back: navigationController?.popViewController(animated: true)
        case .colorButton(let color): handleColorButton(color)
        case .volumeUp: playerService.setVolume(min(playerService.volume + 0.1, 1.0))
        case .volumeDown: playerService.setVolume(max(playerService.volume - 0.1, 0.0))
        default: break
        }
    }

    private func handleColorButton(_ color: RemoteControlHandler.ColorButton) {
        switch color {
        case .red: showFavorites()
        case .green: showInfo()
        case .yellow: showSubtitles()
        case .blue: showSettings()
        default: break
        }
    }

    private func loadVOD() {
        if let item = vodItem {
            titleLabel.text = item.title
            descriptionLabel.text = item.subtitle ?? ""
        }
    }

    private func updatePlayerState(_ state: PlayerService.State) {
        switch state {
        case .playing: break
        case .paused: break
        case .loading: showLoading()
        case .error(let message): showError(message)
        default: break
        }
    }

    private func showFavorites() {
        let alert = UIAlertController(title: "Favoris", message: "Liste des favoris", preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
    }

    private func showInfo() {
        let alert = UIAlertController(title: "Info", message: vodItem?.description ?? "", preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
    }

    private func showSubtitles() {
        let alert = UIAlertController(title: "Sous-titres", message: "Sélection des sous-titres", preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
    }

    private func showSettings() {}

    private func showLoading() {
        let alert = UIAlertController(title: "Chargement...", message: nil, preferredStyle: .alert)
        present(alert, animated: true)
    }

    private func showError(_ message: String) {
        let alert = UIAlertController(title: "Erreur", message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
    }

    @objc private func colorButtonTapped(_ sender: UIButton) {}
}

extension VODItem {
    var description: String {
        return "Titre: \(title)\nGenre: \(genre ?? "N/A")\nURL: \(streamURL)"
    }
}
