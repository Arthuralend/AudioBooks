import Foundation
import AVFoundation
import CryptoKit

/// Сканирует папку библиотеки и превращает папки/файлы в книги.
///
/// Правила:
/// * папка, в которой лежат аудиофайлы — одна книга (вложенные папки CD1/CD2/«Часть 1» входят в неё);
/// * папка без аудио, но с подпапками — группа (автор/серия), каждая подпапка — отдельная книга;
/// * отдельный файл (.m4b, .mp3 …) — книга; главы берутся из метаданных файла.
nonisolated struct LibraryScanner: Sendable {
    let root: URL
    let coversURL: URL
    let convertedURL: URL

    static let audioExtensions: Set<String> = Set(["mp3", "m4a", "m4b", "aac", "wav", "aif", "aiff", "aifc", "caf", "flac", "mp4", "alac"])
        .union(OggOpus.extensions)
    static let imageExtensions: Set<String> = ["jpg", "jpeg", "png", "heic", "webp"]
    private static let ignoredRootFolders: Set<String> = ["Inbox", ".Trash", "tmp"]

    nonisolated private struct FileEntry: Sendable {
        let url: URL
        let rel: String
    }

    nonisolated private struct Candidate: Sendable {
        let id: String
        let url: URL
        let files: [FileEntry]
        let isFolder: Bool
        let collection: String?
    }

    // MARK: - Public

    /// Всегда выполняется в фоне, а не на главном потоке.
    @concurrent func scan(cached: [String: Book]) async -> [Book] {
        let fm = FileManager.default
        try? fm.createDirectory(at: coversURL, withIntermediateDirectories: true)
        try? fm.createDirectory(at: convertedURL, withIntermediateDirectories: true)

        var result: [Book] = []
        for candidate in findCandidates() {
            let fp = fingerprint(candidate.files)
            if let old = cached[candidate.id], old.fingerprint == fp,
               old.coverFile.map({ fm.fileExists(atPath: coversURL.appendingPathComponent($0).path) }) ?? true,
               old.tracks.allSatisfy({ $0.cachedFile.map { fm.fileExists(atPath: convertedURL.appendingPathComponent($0).path) } ?? true }) {
                result.append(old)
                continue
            }
            if let book = await buildBook(candidate, fingerprint: fp, previous: cached[candidate.id]) {
                result.append(book)
            }
        }

        // Удаляем обложки, на которые больше никто не ссылается.
        let used = Set(result.compactMap(\.coverFile))
        for name in (try? fm.contentsOfDirectory(atPath: coversURL.path)) ?? [] where !used.contains(name) {
            try? fm.removeItem(at: coversURL.appendingPathComponent(name))
        }
        let usedConverted = Set(result.flatMap { $0.tracks.compactMap(\.cachedFile) })
        for name in (try? fm.contentsOfDirectory(atPath: convertedURL.path)) ?? [] where !usedConverted.contains(name) {
            try? fm.removeItem(at: convertedURL.appendingPathComponent(name))
        }
        return result
    }

    // MARK: - Discovery

    private func findCandidates() -> [Candidate] {
        var out: [Candidate] = []
        collect(in: root, rel: "", collection: nil, isRoot: true, into: &out)
        return out
    }

    private func children(of url: URL) -> [URL] {
        let items = (try? FileManager.default.contentsOfDirectory(
            at: url,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles, .skipsPackageDescendants]
        )) ?? []
        return items.sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
    }

    private func isDirectory(_ url: URL) -> Bool {
        (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
    }

    private func isAudio(_ url: URL) -> Bool {
        Self.audioExtensions.contains(url.pathExtension.lowercased())
    }

    private func isDiscFolder(_ name: String) -> Bool {
        let pattern = #"^\s*(cd|disc|disk|part|pt|vol|volume|диск|часть|том|кассета|сторона)[\s._-]*\d+"#
        if name.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil { return true }
        // Папки, названные просто числом: «01», «2»
        return name.trimmingCharacters(in: .whitespaces).allSatisfy(\.isNumber) && !name.isEmpty
    }

    private func join(_ rel: String, _ name: String) -> String {
        rel.isEmpty ? name : rel + "/" + name
    }

    private func collect(in dir: URL, rel: String, collection: String?, isRoot: Bool, into out: inout [Candidate]) {
        for item in children(of: dir) {
            let name = item.lastPathComponent
            let itemRel = join(rel, name)
            if isDirectory(item) {
                if isRoot && Self.ignoredRootFolders.contains(name) { continue }
                let direct = children(of: item)
                let hasDirectAudio = direct.contains(where: isAudio)
                let subdirs = direct.filter(isDirectory)
                let discLike = !subdirs.isEmpty && subdirs.allSatisfy { isDiscFolder($0.lastPathComponent) }
                if hasDirectAudio || discLike {
                    let files = allAudio(in: item, rel: itemRel)
                    if !files.isEmpty {
                        out.append(Candidate(id: itemRel, url: item, files: files, isFolder: true, collection: collection))
                    }
                } else if !subdirs.isEmpty {
                    collect(in: item, rel: itemRel, collection: name, isRoot: false, into: &out)
                }
            } else if isAudio(item) {
                out.append(Candidate(id: itemRel, url: item, files: [FileEntry(url: item, rel: itemRel)], isFolder: false, collection: collection))
            }
        }
    }

    private func allAudio(in dir: URL, rel: String) -> [FileEntry] {
        var result: [FileEntry] = []
        for item in children(of: dir) {
            let itemRel = join(rel, item.lastPathComponent)
            if isDirectory(item) {
                result.append(contentsOf: allAudio(in: item, rel: itemRel))
            } else if isAudio(item) {
                result.append(FileEntry(url: item, rel: itemRel))
            }
        }
        return result
    }

    private func fingerprint(_ files: [FileEntry]) -> String {
        var total: Int64 = 0
        var latest: Double = 0
        for f in files {
            let v = try? f.url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
            total += Int64(v?.fileSize ?? 0)
            latest = max(latest, v?.contentModificationDate?.timeIntervalSince1970 ?? 0)
        }
        return "\(files.count)-\(total)-\(Int(latest))"
    }

    // MARK: - Metadata

    nonisolated private struct FileInfo {
        let entry: FileEntry
        let duration: Double
        let metaTitle: String?
        let cachedFile: String?
        let embedded: [(title: String?, start: Double, duration: Double)]
    }

    private func buildBook(_ c: Candidate, fingerprint: String, previous: Book?) async -> Book? {
        var infos: [FileInfo] = []
        var album: String?
        var artist: String?
        var firstTitle: String?
        var artwork: Data?
        let languages = Locale.preferredLanguages

        for (index, entry) in c.files.enumerated() {
            // Ogg Opus: переупаковываем в CAF (один раз, результат кэшируется).
            var playURL = entry.url
            var cachedFile: String?
            var opusTags: OggOpus.Tags?
            if OggOpus.extensions.contains(entry.url.pathExtension.lowercased()) {
                let v = try? entry.url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
                let key = "\(entry.rel)|\(v?.fileSize ?? 0)|\(Int(v?.contentModificationDate?.timeIntervalSince1970 ?? 0))"
                let name = Self.hash(key) + ".caf"
                let dest = convertedURL.appendingPathComponent(name)
                if FileManager.default.fileExists(atPath: dest.path) {
                    opusTags = OggOpus.readTags(entry.url)
                } else {
                    guard let tags = try? OggOpus.remux(entry.url, to: dest) else { continue }
                    opusTags = tags
                }
                playURL = dest
                cachedFile = name
            }

            let asset = AVURLAsset(url: playURL)
            guard let cmDuration = try? await asset.load(.duration) else { continue }
            let seconds = cmDuration.seconds
            guard seconds.isFinite, seconds > 0.5 else { continue }

            let meta = (try? await asset.load(.commonMetadata)) ?? []
            var title = await string(meta, .commonKeyTitle)
            if let opusTags {
                title = title ?? opusTags.title
                if album == nil { album = opusTags.album }
                if artist == nil { artist = opusTags.artist }
                if artwork == nil { artwork = opusTags.picture }
            }
            if index == 0 { firstTitle = title }
            if album == nil { album = await string(meta, .commonKeyAlbumName) }
            if artist == nil { artist = await string(meta, .commonKeyArtist) }
            if artist == nil { artist = await string(meta, .commonKeyCreator) }
            if artwork == nil, let item = meta.first(where: { $0.commonKey == .commonKeyArtwork }) {
                artwork = try? await item.load(.dataValue)
            }

            var embedded: [(title: String?, start: Double, duration: Double)] = []
            let groups = (try? await asset.loadChapterMetadataGroups(bestMatchingPreferredLanguages: languages)) ?? []
            if groups.count > 1 {
                for group in groups {
                    let start = group.timeRange.start.seconds
                    let dur = group.timeRange.duration.seconds
                    guard start.isFinite, dur.isFinite, dur > 0 else { continue }
                    let chapterTitle = await string(group.items, .commonKeyTitle)
                    embedded.append((title: chapterTitle, start: start, duration: dur))
                }
            }
            infos.append(FileInfo(entry: entry, duration: seconds, metaTitle: title, cachedFile: cachedFile, embedded: embedded))
        }
        guard !infos.isEmpty else { return nil }

        // Названия глав из тегов используем, только если они есть у всех файлов и различаются.
        let metaTitles = infos.map(\.metaTitle)
        let useMeta = metaTitles.allSatisfy { $0 != nil } && Set(metaTitles.compactMap { $0 }).count == infos.count

        var tracks: [Track] = []
        var chapters: [Chapter] = []
        var offset = 0.0
        for info in infos {
            tracks.append(Track(relativePath: info.entry.rel, duration: info.duration, cachedFile: info.cachedFile))
            if !info.embedded.isEmpty {
                for ch in info.embedded {
                    chapters.append(Chapter(
                        id: chapters.count,
                        title: ch.title ?? "Глава \(chapters.count + 1)",
                        start: offset + ch.start,
                        duration: ch.duration
                    ))
                }
            } else {
                let fileName = cleanName(info.entry.url.deletingPathExtension().lastPathComponent)
                let title = infos.count == 1 ? (info.metaTitle ?? fileName) : (useMeta ? info.metaTitle! : fileName)
                chapters.append(Chapter(id: chapters.count, title: title, start: offset, duration: info.duration))
            }
            offset += info.duration
        }

        // Название и автор
        var title: String
        var author = artist
        if c.isFolder {
            title = cleanName(c.url.lastPathComponent)
        } else {
            title = firstTitle ?? album ?? cleanName(c.url.deletingPathExtension().lastPathComponent)
        }
        if let range = title.range(of: " - ") ?? title.range(of: " — ") {
            let left = title[..<range.lowerBound].trimmingCharacters(in: .whitespaces)
            let right = title[range.upperBound...].trimmingCharacters(in: .whitespaces)
            if !left.isEmpty, !right.isEmpty, author == nil || author == left {
                author = left
                title = right
            }
        }
        if author == nil { author = c.collection }

        // Обложка
        let coverName = Self.hash(c.id + "|" + fingerprint) + ".jpg"
        let coverURL = coversURL.appendingPathComponent(coverName)
        var coverFile: String?
        if FileManager.default.fileExists(atPath: coverURL.path) {
            coverFile = coverName
        } else if let imageURL = findCoverImage(c), let data = try? Data(contentsOf: imageURL),
                  ImageUtil.writeThumbnail(data, to: coverURL) {
            coverFile = coverName
        } else if let artwork, ImageUtil.writeThumbnail(artwork, to: coverURL) {
            coverFile = coverName
        }

        return Book(
            id: c.id,
            title: title,
            author: author,
            collection: c.collection,
            tracks: tracks,
            chapters: chapters,
            duration: offset,
            coverFile: coverFile,
            addedAt: previous?.addedAt ?? Date(),
            fingerprint: fingerprint
        )
    }

    private func string(_ items: [AVMetadataItem], _ key: AVMetadataKey) async -> String? {
        guard let item = items.first(where: { $0.commonKey == key }) else { return nil }
        guard let value = try? await item.load(.stringValue) else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private func cleanName(_ name: String) -> String {
        name.replacingOccurrences(of: "_", with: " ").trimmingCharacters(in: .whitespaces)
    }

    private func findCoverImage(_ c: Candidate) -> URL? {
        guard c.isFolder else { return nil }
        var images: [URL] = children(of: c.url).filter { Self.imageExtensions.contains($0.pathExtension.lowercased()) }
        if images.isEmpty {
            for sub in children(of: c.url) where isDirectory(sub) {
                images += children(of: sub).filter { Self.imageExtensions.contains($0.pathExtension.lowercased()) }
            }
        }
        let preferred = ["cover", "folder", "front", "обложка", "album", "art"]
        if let best = images.first(where: { url in
            let n = url.deletingPathExtension().lastPathComponent.lowercased()
            return preferred.contains(where: { n.contains($0) })
        }) {
            return best
        }
        // Иначе — самый большой файл картинки
        return images.max { a, b in
            let sa = (try? a.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            let sb = (try? b.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            return sa < sb
        }
    }

    static func hash(_ s: String) -> String {
        SHA256.hash(data: Data(s.utf8)).prefix(10).map { String(format: "%02x", $0) }.joined()
    }
}
