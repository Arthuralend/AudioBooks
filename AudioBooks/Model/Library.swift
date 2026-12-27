import Foundation
import Observation
#if os(macOS)
import AppKit
#endif

@MainActor
@Observable
final class Library {
    private(set) var books: [Book] = []
    private(set) var progress: [String: BookProgress] = [:]
    private(set) var isScanning = false
    private(set) var importMessage: String?
    var isImporterPresented = false
    var lastError: String?

    /// Папка с книгами. На iOS — «Документы» приложения (видна в «Файлах» и Finder),
    /// на macOS — папка «Audiobooks» внутри контейнера приложения.
    let rootURL: URL
    let supportURL: URL
    var coversURL: URL { supportURL.appendingPathComponent("Covers", isDirectory: true) }
    /// Переупакованные из Ogg файлы Opus (.caf). Не попадают в резервную копию iCloud.
    var convertedURL: URL { supportURL.appendingPathComponent("Converted", isDirectory: true) }

    private var booksFile: URL { supportURL.appendingPathComponent("library.json") }
    private var progressFile: URL { supportURL.appendingPathComponent("progress.json") }
    @ObservationIgnored private var rescanRequested = false

    init() {
        let fm = FileManager.default
        let documents = fm.urls(for: .documentDirectory, in: .userDomainMask)[0]
        #if os(macOS)
        rootURL = documents.appendingPathComponent("Audiobooks", isDirectory: true)
        #else
        rootURL = documents
        #endif
        supportURL = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("AudiobooksData", isDirectory: true)
        try? fm.createDirectory(at: rootURL, withIntermediateDirectories: true)
        try? fm.createDirectory(at: supportURL, withIntermediateDirectories: true)
        try? fm.createDirectory(at: coversURL, withIntermediateDirectories: true)
        try? fm.createDirectory(at: convertedURL, withIntermediateDirectories: true)
        var noBackup = URLResourceValues()
        noBackup.isExcludedFromBackup = true
        var converted = convertedURL
        try? converted.setResourceValues(noBackup)
        loadState()
    }

    // MARK: - Lookup

    func book(id: String) -> Book? { books.first { $0.id == id } }

    func fileURL(_ track: Track) -> URL {
        if let cached = track.cachedFile { return convertedURL.appendingPathComponent(cached) }
        return rootURL.appendingPathComponent(track.relativePath)
    }

    func bookURL(_ book: Book) -> URL { rootURL.appendingPathComponent(book.id) }

    func progress(for id: String) -> BookProgress { progress[id] ?? BookProgress() }

    func fraction(for book: Book) -> Double {
        let p = progress(for: book.id)
        if p.finished { return 1 }
        guard book.duration > 0 else { return 0 }
        return min(1, max(0, p.position / book.duration))
    }

    func status(for book: Book) -> BookStatus {
        let p = progress(for: book.id)
        if p.finished { return .finished }
        if p.position > 1 || p.lastPlayed != nil { return .listening }
        return .new
    }

    func remaining(for book: Book) -> Double {
        let p = progress(for: book.id)
        return p.finished ? 0 : max(0, book.duration - p.position)
    }

    /// Последняя книга, которую слушали и не закончили.
    var recentBook: Book? {
        books
            .filter { status(for: $0) == .listening }
            .max { (progress(for: $0.id).lastPlayed ?? .distantPast) < (progress(for: $1.id).lastPlayed ?? .distantPast) }
    }

    // MARK: - Scanning

    func rescan() async {
        if isScanning { rescanRequested = true; return }
        isScanning = true
        repeat {
            rescanRequested = false
            let cached = Dictionary(books.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
            let scanner = LibraryScanner(root: rootURL, coversURL: coversURL, convertedURL: convertedURL)
            let result = await scanner.scan(cached: cached)
            books = result
            saveBooks()
            assignCoverStyles()
        } while rescanRequested
        isScanning = false
    }

    // MARK: - Import

    func importItems(_ urls: [URL]) {
        guard !urls.isEmpty else { return }
        Task { await performImport(urls) }
    }

    private func performImport(_ urls: [URL]) async {
        importMessage = urls.count == 1 ? "Импорт «\(urls[0].deletingPathExtension().lastPathComponent)»…" : "Импорт (\(urls.count))…"
        let root = rootURL
        let errors: [String] = await Task.detached(priority: .userInitiated) {
            var errors: [String] = []
            let fm = FileManager.default
            let rootPath = root.resolvingSymlinksInPath().standardizedFileURL.path
            for url in urls {
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                let path = url.resolvingSymlinksInPath().standardizedFileURL.path
                let insideRoot = path.hasPrefix(rootPath + "/")
                // Файл уже лежит в библиотеке (например, скопирован через «Файлы»)
                if insideRoot && !path.contains("/Inbox/") { continue }
                let destination = Library.uniqueDestination(for: url.lastPathComponent, in: root)
                do {
                    if insideRoot {
                        try fm.moveItem(at: url, to: destination)
                    } else {
                        try fm.copyItem(at: url, to: destination)
                    }
                } catch {
                    errors.append("\(url.lastPathComponent): \(error.localizedDescription)")
                }
            }
            return errors
        }.value
        importMessage = nil
        if !errors.isEmpty {
            lastError = "Не удалось импортировать:\n" + errors.joined(separator: "\n")
        }
        await rescan()
    }

    nonisolated static func uniqueDestination(for name: String, in dir: URL) -> URL {
        let fm = FileManager.default
        var candidate = dir.appendingPathComponent(name)
        guard fm.fileExists(atPath: candidate.path) else { return candidate }
        let base = (name as NSString).deletingPathExtension
        let ext = (name as NSString).pathExtension
        var i = 2
        repeat {
            let newName = ext.isEmpty ? "\(base) \(i)" : "\(base) \(i).\(ext)"
            candidate = dir.appendingPathComponent(newName)
            i += 1
        } while fm.fileExists(atPath: candidate.path)
        return candidate
    }

    // MARK: - Progress

    func updatePosition(_ id: String, position: Double) {
        var p = progress(for: id)
        p.position = position
        p.lastPlayed = Date()
        progress[id] = p
        saveProgress()
    }

    func markOpened(_ id: String) {
        var p = progress(for: id)
        if p.finished { p.finished = false; p.position = 0 }
        p.lastPlayed = Date()
        progress[id] = p
        saveProgress()
    }

    func setFinished(_ id: String, _ finished: Bool) {
        var p = progress(for: id)
        p.finished = finished
        if !finished, let book = book(id: id), p.position >= book.duration - 1 { p.position = 0 }
        progress[id] = p
        saveProgress()
    }

    func resetProgress(_ id: String) {
        var p = progress(for: id)
        p.position = 0
        p.finished = false
        p.lastPlayed = nil
        progress[id] = p
        saveProgress()
    }

    func setSpeed(_ speed: Double, for id: String) {
        var p = progress(for: id)
        p.speed = speed
        progress[id] = p
        saveProgress()
    }

    // MARK: - Дизайнерские обложки

    func coverStyle(for book: Book) -> Int {
        progress[book.id]?.coverStyle ?? book.seed % GeneratedCover.count
    }

    /// Раздаёт обложки так, чтобы они не повторялись, пока не использованы все.
    /// Уже выданные не меняются.
    private func assignCoverStyles() {
        let count = GeneratedCover.count
        let plain = books.filter { $0.coverFile == nil }
        var used = [Int](repeating: 0, count: count)
        for book in plain {
            if let style = progress[book.id]?.coverStyle { used[style % count] += 1 }
        }
        var changed = false
        for book in plain.sorted(by: { $0.addedAt < $1.addedAt }) where progress[book.id]?.coverStyle == nil {
            let least = used.min() ?? 0
            let style = (0..<count).map { (book.seed + $0) % count }.first { used[$0] == least } ?? 0
            used[style] += 1
            var p = progress(for: book.id)
            p.coverStyle = style
            progress[book.id] = p
            changed = true
        }
        if changed { saveProgress() }
    }

    func nextCoverStyle(for book: Book) {
        var p = progress(for: book.id)
        p.coverStyle = (coverStyle(for: book) + 1) % GeneratedCover.count
        progress[book.id] = p
        saveProgress()
    }

    // MARK: - Bookmarks

    func addBookmark(_ id: String, time: Double, note: String = "") {
        var p = progress(for: id)
        p.bookmarks.append(Bookmark(time: time, note: note))
        p.bookmarks.sort { $0.time < $1.time }
        progress[id] = p
        saveProgress()
    }

    func updateBookmark(_ id: String, bookmark: Bookmark) {
        var p = progress(for: id)
        guard let i = p.bookmarks.firstIndex(where: { $0.id == bookmark.id }) else { return }
        p.bookmarks[i] = bookmark
        progress[id] = p
        saveProgress()
    }

    func deleteBookmark(_ id: String, bookmarkID: UUID) {
        var p = progress(for: id)
        p.bookmarks.removeAll { $0.id == bookmarkID }
        progress[id] = p
        saveProgress()
    }

    // MARK: - Files

    func delete(_ book: Book) {
        let url = bookURL(book)
        let fm = FileManager.default
        #if os(macOS)
        if (try? fm.trashItem(at: url, resultingItemURL: nil)) == nil {
            try? fm.removeItem(at: url)
        }
        #else
        try? fm.removeItem(at: url)
        #endif
        books.removeAll { $0.id == book.id }
        progress[book.id] = nil
        saveBooks()
        saveProgress()
    }

    #if os(macOS)
    func revealInFinder(_ book: Book? = nil) {
        if let book {
            NSWorkspace.shared.activateFileViewerSelecting([bookURL(book)])
        } else {
            NSWorkspace.shared.open(rootURL)
        }
    }
    #endif

    // MARK: - Persistence

    private func loadState() {
        let decoder = JSONDecoder()
        if let data = try? Data(contentsOf: booksFile), let value = try? decoder.decode([Book].self, from: data) {
            books = value
        }
        if let data = try? Data(contentsOf: progressFile), let value = try? decoder.decode([String: BookProgress].self, from: data) {
            progress = value
        }
    }

    private func saveBooks() {
        if let data = try? JSONEncoder().encode(books) {
            try? data.write(to: booksFile, options: .atomic)
        }
    }

    private func saveProgress() {
        if let data = try? JSONEncoder().encode(progress) {
            try? data.write(to: progressFile, options: .atomic)
        }
    }
}
