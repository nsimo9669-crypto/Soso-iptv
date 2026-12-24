import UIKit

class EPGViewController: UIViewController {

    var channelID: String?
    private let programs: [EPGProgram] = []
    private let remoteHandler = RemoteControlHandler()

    private let tableView = UITableView()
    private let colorMenuView = UIView()

    override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
        setupRemoteControl()
        loadEPG()
    }

    private func setupUI() {
        view.backgroundColor = UIColor.systemBackground
        title = "Guide EPG"

        tableView.delegate = self
        tableView.dataSource = self
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "EPGCell")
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
            (.green, "PLAY", "Lecture"),
            (.yellow, "INFO", "Info"),
            (.blue, "RECORD", "Enregistrer")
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
        case .select: break
        case .colorButton(.red): navigationController?.popViewController(animated: true)
        case .colorButton(.green): break
        case .colorButton(.yellow): break
        case .colorButton(.blue): break
        default: break
        }
    }

    private func loadEPG() {
        let now = Date()
        let programs: [EPGProgram] = (0..<10).map { i in
            let start = now.addingTimeInterval(Double(i * 3600))
            let end = start.addingTimeInterval(3600)
            return EPGProgram(
                id: "epg-\(i)",
                channelID: channelID ?? "",
                title: "Programme \(i + 1)",
                desc: "Description du programme \(i + 1)",
                start: start,
                end: end
            )
        }
        self.programs = programs
        tableView.reloadData()
    }
}

extension EPGViewController: UITableViewDataSource {
    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        programs.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "EPGCell", for: indexPath)
        let program = programs[indexPath.row]

        cell.textLabel?.text = program.title
        cell.detailTextLabel?.text = "\(formatTime(program.start)) - \(formatTime(program.end))"

        if program.isLiveNow {
            cell.backgroundColor = UIColor.systemBlue.withAlphaComponent(0.1)
            cell.accessoryType = .disclosureIndicator
        } else {
            cell.backgroundColor = .clear
        }

        return cell
    }
}

extension EPGViewController: UITableViewDelegate {
    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
    }
}

extension EPGViewController {
    private func formatTime(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: date)
    }
}

@objc private func colorButtonTapped(_ sender: UIButton) {}
