import Foundation

/// Ключи настроек (используются и в @AppStorage, и в плеере).
enum Prefs {
    static let skipBack = "skipBack"
    static let skipForward = "skipForward"
    static let smartRewind = "smartRewind"
    static let perBookSpeed = "perBookSpeed"
    static let defaultRate = "defaultRate"
    static let chapterNowPlaying = "chapterNowPlaying"
    static let autoMarkFinished = "autoMarkFinished"
    static let lastBookID = "lastBookID"
    static let libraryLayout = "libraryLayout"
    static let librarySort = "librarySort"
    static let appearance = "appearance"

    static let skipOptions: [Double] = [5, 10, 15, 30, 45, 60]
    static let speedPresets: [Double] = [0.75, 1.0, 1.1, 1.25, 1.5, 1.75, 2.0, 2.5, 3.0]

    private static var d: UserDefaults { .standard }
    private static func double(_ key: String, _ def: Double) -> Double { d.object(forKey: key) as? Double ?? def }
    private static func bool(_ key: String, _ def: Bool) -> Bool { d.object(forKey: key) as? Bool ?? def }

    static var skipBackSeconds: Double { double(skipBack, 15) }
    static var skipForwardSeconds: Double { double(skipForward, 30) }
    static var smartRewindOn: Bool { bool(smartRewind, true) }
    static var perBookSpeedOn: Bool { bool(perBookSpeed, true) }
    static var chapterNowPlayingOn: Bool { bool(chapterNowPlaying, true) }
    static var defaultRateValue: Double { double(defaultRate, 1.0) }
}

enum Fmt {
    /// 1:02:03 / 4:05
    static func clock(_ seconds: Double) -> String {
        guard seconds.isFinite else { return "0:00" }
        let t = Int(max(0, seconds).rounded(.down))
        let h = t / 3600, m = (t % 3600) / 60, s = t % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
    }

    /// 5 ч 12 мин
    static func long(_ seconds: Double) -> String {
        guard seconds.isFinite else { return "—" }
        let t = Int(max(0, seconds))
        let h = t / 3600, m = (t % 3600) / 60
        if h > 0 { return m > 0 ? "\(h) ч \(m) мин" : "\(h) ч" }
        if m > 0 { return "\(m) мин" }
        return "< 1 мин"
    }

    static func rate(_ r: Double) -> String {
        let s = String(format: "%.2f", r)
        var trimmed = s
        while trimmed.hasSuffix("0") { trimmed.removeLast() }
        if trimmed.hasSuffix(".") { trimmed.removeLast() }
        return trimmed + "×"
    }
}
