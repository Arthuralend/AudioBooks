import Foundation

/// Один аудиофайл книги. Путь хранится относительно корня библиотеки.
nonisolated struct Track: Codable, Hashable, Sendable {
    var relativePath: String
    var duration: Double
    /// Имя файла-копии в папке конвертированных (для Ogg Opus → CAF).
    var cachedFile: String?
}

/// Глава: либо отдельный файл, либо встроенная глава m4b/m4a.
/// Время — глобальное, от начала книги.
nonisolated struct Chapter: Codable, Hashable, Identifiable, Sendable {
    var id: Int
    var title: String
    var start: Double
    var duration: Double
    var end: Double { start + duration }
}

nonisolated struct Bookmark: Codable, Hashable, Identifiable, Sendable {
    var id = UUID()
    var time: Double
    var note: String
    var created = Date()
}

/// Состояние прослушивания конкретной книги.
nonisolated struct BookProgress: Codable, Sendable {
    var position: Double = 0
    var lastPlayed: Date?
    var finished = false
    var speed: Double?
    var bookmarks: [Bookmark] = []
    /// Номер дизайнерской обложки (если у книги нет своей картинки).
    var coverStyle: Int?
}

nonisolated struct Book: Codable, Hashable, Identifiable, Sendable {
    /// Относительный путь папки/файла книги внутри библиотеки.
    var id: String
    var title: String
    var author: String?
    /// Название родительской папки (автор / серия), если книги сгруппированы.
    var collection: String?
    var tracks: [Track]
    var chapters: [Chapter]
    var duration: Double
    var coverFile: String?
    var addedAt: Date
    var fingerprint: String

    var trackStarts: [Double] {
        var starts: [Double] = []
        starts.reserveCapacity(tracks.count)
        var acc = 0.0
        for t in tracks {
            starts.append(acc)
            acc += t.duration
        }
        return starts
    }

    /// Индекс главы для глобального времени (бинарный поиск).
    func chapterIndex(at time: Double) -> Int {
        guard !chapters.isEmpty else { return 0 }
        var lo = 0, hi = chapters.count - 1, ans = 0
        while lo <= hi {
            let mid = (lo + hi) / 2
            if chapters[mid].start <= time + 0.05 {
                ans = mid
                lo = mid + 1
            } else {
                hi = mid - 1
            }
        }
        return ans
    }

    func chapter(at time: Double) -> Chapter? {
        chapters[safe: chapterIndex(at: time)]
    }

    /// Стабильное число для генерации обложек-заглушек и «волны».
    var seed: Int {
        var h: UInt64 = 5381
        for b in id.utf8 { h = (h &* 33) &+ UInt64(b) }
        return Int(truncatingIfNeeded: h & 0x7fff_ffff)
    }

    var displayAuthor: String { author ?? collection ?? "Неизвестный автор" }
}

nonisolated enum BookStatus {
    case new, listening, finished
}

extension Array {
    nonisolated subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
