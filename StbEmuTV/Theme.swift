import SwiftUI
import UIKit

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255.0,
                  green: Double((hex >> 8) & 0xFF) / 255.0,
                  blue: Double(hex & 0xFF) / 255.0,
                  opacity: alpha)
    }
}

enum Theme {
    static let bg = Color(hex: 0x14181D)
    static let selText = Color(hex: 0x14171C)
    static let softText = Color(hex: 0xC6CFDC)
    static let gold = Color(hex: 0xE3B45C)
}

let hhmmFormatter: DateFormatter = {
    let f = DateFormatter()
    f.locale = Locale(identifier: "fr_FR")
    f.dateFormat = "HH:mm"
    return f
}()

func epgClock(_ t: TimeInterval) -> String {
    hhmmFormatter.string(from: Date(timeIntervalSince1970: t))
}

func clockNow() -> String {
    hhmmFormatter.string(from: Date())
}

private var bundleImageCache: [String: UIImage] = [:]

func loadBundleImage(_ name: String, ext: String) -> UIImage? {
    let key = name + "." + ext
    if let cached = bundleImageCache[key] { return cached }
    if let url = Bundle.main.url(forResource: name, withExtension: ext),
       let data = try? Data(contentsOf: url),
       let img = UIImage(data: data) {
        bundleImageCache[key] = img
        return img
    }
    if let img = UIImage(named: key) {
        bundleImageCache[key] = img
        return img
    }
    return nil
}

func paletteColors(_ title: String) -> [Color] {
    let palettes: [[UInt32]] = [
        [0x181C24, 0x3E74AC, 0x7FA8CC],
        [0x4A0D2E, 0xB3265A, 0xFF7AA2],
        [0x102A1F, 0x1F7A4D, 0x6EE7A8],
        [0x2A1A05, 0xA8620A, 0xD8A468],
        [0x1B0B3A, 0x5B2FC9, 0xA98BFF],
        [0x3A0A0A, 0xB3261E, 0xD18C84],
        [0x062B33, 0x0F7A8A, 0x98C2D0],
        [0x2B2B2B, 0x6B6B6B, 0xD0D0D0],
    ]
    let h = DemoData.hash(title)
    let p = palettes[Int(h % UInt32(palettes.count))]
    return p.map { Color(hex: $0) }
}
