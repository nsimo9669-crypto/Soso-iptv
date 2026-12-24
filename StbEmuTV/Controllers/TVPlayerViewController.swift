import UIKit
import AVFoundation

class TVPlayerViewController: UIViewController {

    private let playerService = PlayerService()
    private let remoteHandler = RemoteControlHandler()
    var channel: Channel?
    var category: String?

    private let playerLayer = VLCMediaPlayerLayer()
    private let channelInfoView = UIView()
    private let progressView = UIProgressView(progressViewStyle: .default)
    private let currentTimeLabel = UILabel()
    private let durationLabel = UILabel()
    private let channelNameLabel = UILabel()
    private let programInfoLabel = UILabel()
    private let colorMenuView = UIView()

    override func viewDidLoad() {
        super.viewDidLoad()
        setupPlayer()
        setupUI()
        setupRemoteControl()
        loadChannel()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        playerLayer.frame = view.bounds
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        playerService.play(url: channel?.streamURL ?? "")
    }

    private func setupPlayer() {
        view.layer.addSublayer(playerLayer)
        playerService.stateDidChange = { [weak self] state in
            DispatchQueue.main.async { self?.updatePlayerState(state) }
        }
        playerService.timeDidChange = { [weak self] current, duration in
            DispatchQueue.main.async { self?.updateProgress(current: current, duration: duration) }
        }
    }

    private func setupUI() {
        view.backgroundColor = .black

        playerLayer.frame = view.bounds

        channelInfoView.backgroundColor = UIColor.black.withAlphaComponent(0.7)
        channelInfoView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(channelInfoView)

        channelNameLabel.text = channel?.name ?? "Chaîne"
        channelNameLabel.font = .systemFont(ofSize: 20, weight: .bold)
        channelNameLabel.textColor = .white
        channelNameLabel.translatesAutoresizingMaskIntoConstraints = false
        channelInfoView.addSubview(channelNameLabel)

        programInfoLabel.text = "Programme en cours..."
        programInfoLabel.font = .systemFont(ofSize: 14)
        programInfoLabel.textColor = .white
        programInfoLabel.translatesAutoresizingMaskIntoConstraints = false
        channelInfoView.addSubview(programInfoLabel)

        progressView.translatesAutoresizingMaskIntoConstraints = false
        progressView.progressTintColor = .systemBlue
        progressView.trackTintColor = UIColor.white.withAlphaComponent(0.3)
        channelInfoView.addSubview(progressView)

        currentTimeLabel.text = "00:00"
        currentTimeLabel.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        currentTimeLabel.textColor = .white
        currentTimeLabel.translatesAutoresizingMaskIntoConstraints = false
        channelInfoView.addSubview(currentTimeLabel)

        durationLabel.text = "00:00"
        durationLabel.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        durationLabel.textColor = .white
        durationLabel.translatesAutoresizingMaskIntoConstraints = false
        channelInfoView.addSubview(durationLabel)

        colorMenuView.backgroundColor = UIColor.black.withAlphaComponent(0.8)
        colorMenuView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(colorMenuView)

        NSLayoutConstraint.activate([
            channelInfoView.bottomAnchor.constraint(equalTo: colorMenuView.topAnchor),
            channelInfoView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            channelInfoView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            channelInfoView.heightAnchor.constraint(equalToConstant: 120),

            channelNameLabel.topAnchor.constraint(equalTo: channelInfoView.topAnchor, constant: 12),
            channelNameLabel.leadingAnchor.constraint(equalTo: channelInfoView.leadingAnchor, constant: 16),

            programInfoLabel.topAnchor.constraint(equalTo: channelNameLabel.bottomAnchor, constant: 4),
            programInfoLabel.leadingAnchor.constraint(equalTo: channelInfoView.leadingAnchor, constant: 16),

            progressView.topAnchor.constraint(equalTo: programInfoLabel.bottomAnchor, constant: 8),
            progressView.leadingAnchor.constraint(equalTo: channelInfoView.leadingAnchor, constant: 16),
            progressView.trailingAnchor.constraint(equalTo: channelInfoView.trailingAnchor, constant: -16),
            progressView.heightAnchor.constraint(equalToConstant: 4),

            currentTimeLabel.topAnchor.constraint(equalTo: progressView.bottomAnchor, constant: 4),
            currentTimeLabel.leadingAnchor.constraint(equalTo: channelInfoView.leadingAnchor, constant: 16),

            durationLabel.topAnchor.constraint(equalTo: progressView.bottomAnchor, constant: 4),
            durationLabel.trailingAnchor.constraint(equalTo: channelInfoView.trailingAnchor, constant: -16),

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
            (.yellow, "EPG", "Guide"),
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
        case .back:
            navigationController?.popViewController(animated: true)
        case .colorButton(let color):
            handleColorButton(color)
        case .volumeUp:
            playerService.setVolume(min(playerService.volume + 0.1, 1.0))
        case .volumeDown:
            playerService.setVolume(max(playerService.volume - 0.1, 0.0))
        default: break
        }
    }

    private func handleColorButton(_ color: RemoteControlHandler.ColorButton) {
        switch color {
        case .red: showFavorites()
        case .green: showChannelInfo()
        case .yellow: showEPG()
        case .blue: showSettings()
        default: break
        }
    }

    private func loadChannel() {
        if let channel = channel {
            channelNameLabel.text = "\(channel.number). \(channel.name)"
            programInfoLabel.text = "Groupe: \(channel.group)"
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

    private func updateProgress(current: TimeInterval, duration: TimeInterval) {
        progressView.progress = duration > 0 ? Float(current / duration) : 0
        currentTimeLabel.text = formatTime(current)
        durationLabel.text = formatTime(duration)
    }

    private func formatTime(_ time: TimeInterval) -> String {
        let hours = Int(time) / 3600
        let minutes = (Int(time) % 3600) / 60
        let seconds = Int(time) % 60
        if hours > 0 {
            return String(format: "%02d:%02d:%02d", hours, minutes, seconds)
        }
        return String(format: "%02d:%02d", minutes, seconds)
    }

    private func showFavorites() {
        let alert = UIAlertController(title: "Favoris", message: "Liste des favoris", preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
    }

    private func showChannelInfo() {
        let alert = UIAlertController(title: "Info", message: channel?.description ?? "", preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
    }

    private func showEPG() {
        let epgVC = EPGViewController()
        epgVC.channelID = channel?.id
        navigationController?.pushViewController(epgVC, animated: true)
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

extension Channel {
    var description: String {
        return "Nom: \(name)\nGroupe: \(group)\nURL: \(streamURL)"
    }
}
