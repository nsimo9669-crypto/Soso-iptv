import Foundation

struct EPGProgram: Codable, Identifiable, Equatable {
    let id: String
    let channelID: String
    let title: String
    let desc: String?
    let start: Date
    let end: Date

    var isLiveNow: Bool {
        let now = Date()
        return now >= start && now <= end
    }
    var durationText: String {
        let s = end.timeIntervalSince(start)
        return String(format: "%02d:%02d", Int(s) / 3600, (Int(s) % 3600) / 60)
    }
}
