import UIKit

extension UIColor {
    static var systemBackground: UIColor {
        #if os(iOS)
        return UIColor.systemBackground
        #else
        return .white
        #endif
    }

    static var systemBlue: UIColor {
        #if os(iOS)
        return UIColor.systemBlue
        #else
        return .blue
        #endif
    }

    static var systemGreen: UIColor {
        #if os(iOS)
        return UIColor.systemGreen
        #else
        return .green
        #endif
    }

    static var systemRed: UIColor {
        #if os(iOS)
        return UIColor.systemRed
        #else
        return .red
        #endif
    }

    static var systemYellow: UIColor {
        #if os(iOS)
        return UIColor.systemYellow
        #else
        return .yellow
        #endif
    }
}

extension Date {
    func addingTimeInterval(_ interval: TimeInterval) -> Date {
        return self.addingTimeInterval(interval)
    }

    var timeIntervalSince1970: TimeInterval {
        return self.timeIntervalSince1970
    }
}

extension String {
    var hasSuffix: (String) -> Bool {
        return { self.hasSuffix($0) }
    }

    var dropLast: String {
        guard let last = self.lastIndex else { return "" }
        return String(self[self.index(before: last)...])
    }
}

extension Array {
    subscript(safe index: Index) -> Element? {
        return indices.contains(index) ? self[index] : nil
    }
}

extension UIView {
    func addGestureRecognizer(_ gesture: UITapGestureRecognizer) {
        addGestureRecognizer(gesture)
    }

    func makeRounded(cornerRadius: CGFloat = 8) {
        layer.cornerRadius = cornerRadius
        layer.masksToBounds = true
    }

    func addShadow(color: UIColor = .black, opacity: Float = 0.5, offset: CGSize = CGSize(width: 0, height: 2), radius: CGFloat = 4) {
        layer.shadowColor = color.cgColor
        layer.shadowOpacity = opacity
        layer.shadowOffset = offset
        layer.shadowRadius = radius
    }
}

extension UIViewController {
    func showError(_ message: String) {
        let alert = UIAlertController(title: "Erreur", message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
    }

    func showSuccess(_ message: String) {
        let alert = UIAlertController(title: "Succès", message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
    }

    func showLoading() {
        let alert = UIAlertController(title: "Chargement...", message: nil, preferredStyle: .alert)
        present(alert, animated: true)
    }

    func hideLoading() {
        view.window?.rootViewController?.dismiss(animated: true)
    }
}

extension URLSession {
    func data(from url: URL) async throws -> (Data, URLResponse) {
        return try await data(for: URLRequest(url: url))
    }
}

extension JSONDecoder {
    static let iso8601: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()
}
