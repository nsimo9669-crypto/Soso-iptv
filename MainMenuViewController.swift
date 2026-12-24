import UIKit

class MainMenuViewController: UIViewController, UITableViewDelegate, UITableViewDataSource {
    let tableView = UITableView()
    let items = ["📺 TV en direct", "🎬 VOD", "⚙️ Paramètres", "ℹ️ À propos"]

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "StbEmuTV Pro 4.4.2"
        view.backgroundColor = .black

        tableView.frame = CGRect(x: 100, y: 150, width: 1720, height: 800)
        tableView.delegate = self
        tableView.dataSource = self
        tableView.backgroundColor = .clear
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "Cell")
        view.addSubview(tableView)
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { return items.count }
    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = UITableViewCell(style: .default, reuseIdentifier: "Cell")
        cell.textLabel?.text = items[indexPath.row]
        cell.textLabel?.textColor = .white
        cell.textLabel?.font = .systemFont(ofSize: 40, weight: .bold)
        cell.backgroundColor = .darkGray
        return cell
    }
    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        if indexPath.row == 0 {
            navigationController?.pushViewController(TVPlayerViewController(), animated: true)
        }
    }
}
