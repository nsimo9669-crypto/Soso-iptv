import UIKit

class AboutViewController: UIViewController {

    override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
    }

    private func setupUI() {
        view.backgroundColor = UIColor.systemBackground
        title = "À propos"

        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 16
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)

        let logoLabel = UILabel()
        logoLabel.text = "📺"
        logoLabel.font = .systemFont(ofSize: 64)
        logoLabel.translatesAutoresizingMaskIntoConstraints = false
        stack.addArrangedSubview(logoLabel)

        let titleLabel = UILabel()
        titleLabel.text = "StbEmuTV Pro"
        titleLabel.font = .systemFont(ofSize: 28, weight: .bold)
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        stack.addArrangedSubview(titleLabel)

        let versionLabel = UILabel()
        versionLabel.text = "Version 4.4.2"
        versionLabel.font = .systemFont(ofSize: 16)
        versionLabel.textColor = .secondaryLabel
        versionLabel.translatesAutoresizingMaskIntoConstraints = false
        stack.addArrangedSubview(versionLabel)

        let descriptionLabel = UILabel()
        descriptionLabel.text = "Application de lecture TV, Radio et VOD.\nSupporte Stalker, Xtream Codes et playlists M3U."
        descriptionLabel.font = .systemFont(ofSize: 14)
        descriptionLabel.textAlignment = .center
        descriptionLabel.numberOfLines = 0
        descriptionLabel.translatesAutoresizingMaskIntoConstraints = false
        stack.addArrangedSubview(descriptionLabel)

        let creditsLabel = UILabel()
        creditsLabel.text = "Propulsé par MobileVLCKit\nGoogle Cast & AirPlay"
        creditsLabel.font = .systemFont(ofSize: 12)
        creditsLabel.textColor = .tertiaryLabel
        creditsLabel.textAlignment = .center
        creditsLabel.translatesAutoresizingMaskIntoConstraints = false
        stack.addArrangedSubview(creditsLabel)

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 40),
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            stack.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -40)
        ])
    }
}
