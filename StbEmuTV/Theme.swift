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
    // 2.63 : memes familles de teintes, mais desaturees. Les anciennes
    // jaquettes de remplacement etaient des aplats tres vifs (magenta, violet,
    // vert criard) qui fatiguaient l'oeil sur toute la grille.
    let palettes: [[UInt32]] = [
        [0x1B2028, 0x3E6E9E, 0x7FA0BE],
        [0x2A1A22, 0x8C4A63, 0xC48A9C],
        [0x18261F, 0x3F6E52, 0x8FB4A0],
        [0x28201A, 0x8A6432, 0xC9A472],
        [0x1E1B2C, 0x5B4A92, 0xA096C4],
        [0x2A1A1A, 0x8A4A42, 0xC48C84],
        [0x16262A, 0x3E6C76, 0x92B6BE],
        [0x24262A, 0x5A5E66, 0xB8BCC4],
    ]
    let h = DemoData.hash(title)
    let p = palettes[Int(h % UInt32(palettes.count))]
    return p.map { Color(hex: $0) }
}
