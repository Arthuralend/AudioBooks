import Foundation
import AVFoundation
import MediaPlayer
import Observation
import SwiftUI
#if os(iOS)
import UIKit
#else
import AppKit
#endif

/// Выполняет код на главном потоке (колбэки AVFoundation / MediaPlayer).
nonisolated func runOnMain(_ work: @escaping @MainActor () -> Void) {
    if Thread.isMainThread {
        MainActor.assumeIsolated { work() }
    } else {
        Task { @MainActor in work() }
    }
}

@MainActor
@Observable
final class Player {
    let library: Library

    private(set) var book: Book?
    private(set) var isPlaying = false
    /// Глобальная позиция в книге, секунды.
    private(set) var position: Double = 0
    private(set) var rate: Double = 1.0
    /// Оставшееся время таймера сна (секунды), если он включён.
    private(set) var sleepRemaining: TimeInterval?
    private(set) var sleepAtChapterEnd = false
    /// Открыта ли библиотека: выдвижная панель на iPhone, боковая колонка на Mac и iPad.
    var isLibraryOpen = false
    /// Откуда мы «прыгнули» — чтобы вернуться после случайной перемотки.
    private(set) var returnPosition: Double?
    /// Широкий экран: библиотека и плеер помещаются рядом.
    @ObservationIgnored var isWide = false
    /// Короткое уведомление внизу экрана («Закладка добавлена»).
    var toast: String?

    let avPlayer = AVPlayer()
    @ObservationIgnored private var trackIndex = -1
    @ObservationIgnored private var trackStarts: [Double] = []
    @ObservationIgnored private var timeObserver: Any?
    @ObservationIgnored private var lastTick = Date()
    @ObservationIgnored private var lastSave = Date.distantPast
    @ObservationIgnored private var pausedAt: Date?
    @ObservationIgnored private var lastChapterIndex = 0
    @ObservationIgnored private var wasInterrupted = false
    @ObservationIgnored private var artwork: MPMediaItemArtwork?
    @ObservationIgnored private var tokens: [NSObjectProtocol] = []
    @ObservationIgnored private var toastTask: Task<Void, Never>?
    @ObservationIgnored private var returnTask: Task<Void, Never>?

    init(library: Library) {
        self.library = library
        avPlayer.automaticallyWaitsToMinimizeStalling = false
        avPlayer.actionAtItemEnd = .pause
        configureAudioSession()
        setupRemoteCommands()
        addObservers()
    }

    // MARK: - Derived

    var currentChapterIndex: Int { book?.chapterIndex(at: position) ?? 0 }
    var currentChapter: Chapter? { book?.chapters[safe: currentChapterIndex] }
    var hasChapters: Bool { (book?.chapters.count ?? 0) > 1 }
    var bookFraction: Double {
        guard let book, book.duration > 0 else { return 0 }
        return min(1, position / book.duration)
    }
    var remainingInBook: Double { max(0, (book?.duration ?? 0) - position) }
    var isSleepTimerActive: Bool { sleepRemaining != nil || sleepAtChapterEnd }

    // MARK: - Loading

    func open(_ newBook: Book, autoplay: Bool = true) {
        if book?.id == newBook.id {
            if autoplay && !isPlaying { play() }
            return
        }
        if book != nil {
            saveProgress()
            avPlayer.pause()
            isPlaying = false
        }
        book = newBook
        trackStarts = newBook.trackStarts
        trackIndex = -1
        pausedAt = nil

        let p = library.progress(for: newBook.id)
        var start = p.position
        if p.finished || start >= newBook.duration - 1 { start = 0 }
        rate = (Prefs.perBookSpeedOn ? p.speed : nil) ?? Prefs.defaultRateValue
        position = start
        lastChapterIndex = newBook.chapterIndex(at: start)
        returnPosition = nil
        if autoplay { library.markOpened(newBook.id) }
        UserDefaults.standard.set(newBook.id, forKey: Prefs.lastBookID)

        loadTrack(containing: start)
        loadArtwork(for: newBook)
        updateNowPlaying()
        if autoplay { play() }
    }

    /// Выбор книги в библиотеке: начинает играть и на узком экране сворачивает библиотеку.
    func choose(_ newBook: Book) {
        open(newBook)
        if !isWide { isLibraryOpen = false }
    }

    /// Восстанавливает последнюю книгу при запуске (без автозапуска).
    func restoreLastSession() {
        guard book == nil, let id = UserDefaults.standard.string(forKey: Prefs.lastBookID),
              let saved = library.book(id: id) else { return }
        open(saved, autoplay: false)
    }

    /// Обновляет данные книги после пересканирования или закрывает её, если она удалена.
    func syncWithLibrary() {
        guard let current = book else { return }
        if let fresh = library.book(id: current.id) {
            if fresh != current {
                let wasPlaying = isPlaying
                let pos = position
                avPlayer.pause()
                book = fresh
                trackStarts = fresh.trackStarts
                trackIndex = -1
                loadTrack(containing: min(pos, fresh.duration - 1))
                loadArtwork(for: fresh)
                if wasPlaying { avPlayer.playImmediately(atRate: Float(rate)) }
            }
        } else {
            close()
        }
    }

    func close() {
        saveProgress()
        avPlayer.pause()
        avPlayer.replaceCurrentItem(with: nil)
        isPlaying = false
        book = nil
        returnPosition = nil
        if !isWide { isLibraryOpen = false } // без книги библиотека и так на весь экран
        cancelSleepTimer()
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
        UserDefaults.standard.removeObject(forKey: Prefs.lastBookID)
    }

    private func locate(_ time: Double) -> (index: Int, offset: Double) {
        guard let book, !book.tracks.isEmpty else { return (0, 0) }
        var idx = 0
        for (i, s) in trackStarts.enumerated() where s <= time + 0.001 { idx = i }
        let offset = max(0, min(time - trackStarts[idx], book.tracks[idx].duration - 0.05))
        return (idx, offset)
    }

    private func loadTrack(containing time: Double) {
        guard let book else { return }
        let (idx, offset) = locate(time)
        if idx != trackIndex || avPlayer.currentItem == nil {
            trackIndex = idx
            let item = AVPlayerItem(url: library.fileURL(book.tracks[idx]))
            item.audioTimePitchAlgorithm = .timeDomain
            avPlayer.replaceCurrentItem(with: item)
        }
        avPlayer.seek(to: CMTime(seconds: offset, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
    }

    // MARK: - Transport

    func play() {
        guard let book else { return }
        activateAudioSession()
        if library.progress(for: book.id).finished { library.setFinished(book.id, false) }
        if position >= book.duration - 0.5 {
            seek(to: 0)
        } else if let pausedAt, Prefs.smartRewindOn {
            // Умная перемотка: чем дольше пауза, тем больше откатываемся назад.
            let gap = Date().timeIntervalSince(pausedAt)
            let back: Double = gap > 3600 ? 30 : gap > 600 ? 15 : gap > 60 ? 5 : gap > 15 ? 2 : 0
            if back > 0 { seek(to: max(0, position - back)) }
        }
        pausedAt = nil
        avPlayer.volume = 1
        avPlayer.playImmediately(atRate: Float(rate))
        isPlaying = true
        lastTick = Date()
        updateRemoteSkipIntervals()
        updateNowPlaying()
    }

    func pause() {
        avPlayer.pause()
        avPlayer.volume = 1
        isPlaying = false
        pausedAt = Date()
        saveProgress()
        updateNowPlaying()
    }

    func toggle() { isPlaying ? pause() : play() }

    func seek(to time: Double) {
        guard let book else { return }
        let clamped = max(0, min(time, book.duration - 0.25))
        position = clamped
        pausedAt = nil // место выбрано вручную — умная перемотка не нужна
        lastChapterIndex = book.chapterIndex(at: clamped)
        loadTrack(containing: clamped)
        if isPlaying { avPlayer.playImmediately(atRate: Float(rate)) }
        saveProgress()
        updateNowPlaying()
    }

    /// Большой прыжок (глава, закладка, скраббер) с возможностью вернуться.
    func jump(to time: Double) {
        let origin = returnPosition ?? position // несколько прыжков подряд — возвращаемся к началу
        seek(to: time)
        guard abs(position - origin) > 45 else { returnPosition = nil; return }
        returnPosition = origin
        returnTask?.cancel()
        returnTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 10_000_000_000)
            guard !Task.isCancelled else { return }
            self?.returnPosition = nil
        }
    }

    func undoJump() {
        guard let origin = returnPosition else { return }
        returnTask?.cancel()
        returnPosition = nil
        seek(to: origin)
    }

    func skipBackward() { seek(to: position - Prefs.skipBackSeconds) }
    func skipForward() { seek(to: position + Prefs.skipForwardSeconds) }

    func nextChapter() {
        guard let book else { return }
        let i = currentChapterIndex
        if i + 1 < book.chapters.count { jump(to: book.chapters[i + 1].start) }
    }

    func previousChapter() {
        guard let book, let chapter = currentChapter else { return }
        let i = currentChapterIndex
        if position - chapter.start > 3 || i == 0 {
            jump(to: chapter.start)
        } else {
            jump(to: book.chapters[i - 1].start)
        }
    }

    func play(chapter: Chapter) {
        jump(to: chapter.start)
        if !isPlaying { play() }
    }

    func setRate(_ newRate: Double) {
        let r = min(3.5, max(0.5, (newRate * 100).rounded() / 100))
        rate = r
        if isPlaying { avPlayer.rate = Float(r) }
        if let book, Prefs.perBookSpeedOn {
            library.setSpeed(r, for: book.id)
        } else {
            UserDefaults.standard.set(r, forKey: Prefs.defaultRate)
        }
        updateNowPlaying()
    }

    // MARK: - Bookmarks

    func addBookmark(note: String = "") {
        guard let book else { return }
        library.addBookmark(book.id, time: position, note: note)
        showToast("Закладка на \(Fmt.clock(position))")
    }

    func showToast(_ text: String) {
        toast = text
        toastTask?.cancel()
        toastTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            guard !Task.isCancelled else { return }
            self?.toast = nil
        }
    }

    // MARK: - Sleep timer

    func setSleepTimer(minutes: Int) {
        sleepAtChapterEnd = false
        sleepRemaining = TimeInterval(minutes * 60)
        avPlayer.volume = 1
        showToast("Таймер сна: \(minutes) мин")
    }

    func setSleepAtChapterEnd() {
        sleepRemaining = nil
        sleepAtChapterEnd = true
        avPlayer.volume = 1
        showToast("Остановка в конце главы")
    }

    func extendSleepTimer(minutes: Int = 5) {
        sleepRemaining = (sleepRemaining ?? 0) + TimeInterval(minutes * 60)
        sleepAtChapterEnd = false
        avPlayer.volume = 1
    }

    func cancelSleepTimer() {
        sleepRemaining = nil
        sleepAtChapterEnd = false
        avPlayer.volume = 1
    }

    // MARK: - Ticking

    private func tick(_ time: CMTime) {
        guard let book, isPlaying, trackIndex >= 0, trackIndex < trackStarts.count else { return }
        let local = time.seconds
        guard local.isFinite else { return }
        position = min(trackStarts[trackIndex] + local, book.duration)

        let now = Date()
        let dt = max(0, min(2, now.timeIntervalSince(lastTick)))
        lastTick = now

        // Смена главы
        let ci = book.chapterIndex(at: position)
        if ci != lastChapterIndex {
            let movedForward = ci > lastChapterIndex
            lastChapterIndex = ci
            updateNowPlaying()
            if sleepAtChapterEnd && movedForward {
                sleepAtChapterEnd = false
                pause()
                seek(to: book.chapters[ci].start)
                return
            }
        }

        // Таймер сна с плавным затуханием в последние 10 секунд
        if var remaining = sleepRemaining {
            remaining -= dt
            if remaining <= 0 {
                sleepRemaining = nil
                pause()
                return
            }
            sleepRemaining = remaining
            avPlayer.volume = remaining < 10 ? Float(max(0.05, remaining / 10)) : 1
        }

        if now.timeIntervalSince(lastSave) > 5 { saveProgress() }
    }

    private func itemDidEnd(_ item: AVPlayerItem?) {
        guard let book, let item, item === avPlayer.currentItem else { return }
        if trackIndex + 1 < book.tracks.count {
            let nextStart = trackStarts[trackIndex + 1]
            position = nextStart
            loadTrack(containing: nextStart)
            if sleepAtChapterEnd {
                sleepAtChapterEnd = false
                lastChapterIndex = book.chapterIndex(at: nextStart)
                pause()
                return
            }
            if isPlaying { avPlayer.playImmediately(atRate: Float(rate)) }
        } else {
            // Книга дослушана
            avPlayer.pause()
            isPlaying = false
            position = book.duration
            cancelSleepTimer()
            library.updatePosition(book.id, position: book.duration)
            library.setFinished(book.id, true)
            updateNowPlaying()
        }
    }

    func saveProgress() {
        guard let book else { return }
        lastSave = Date()
        library.updatePosition(book.id, position: position)
    }

    // MARK: - Observers

    private func addObservers() {
        timeObserver = avPlayer.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 0.5, preferredTimescale: 600),
            queue: .main
        ) { [weak self] time in
            runOnMain { self?.tick(time) }
        }

        tokens.append(NotificationCenter.default.addObserver(
            forName: AVPlayerItem.didPlayToEndTimeNotification, object: nil, queue: .main
        ) { [weak self] note in
            let item = note.object as? AVPlayerItem
            runOnMain { self?.itemDidEnd(item) }
        })

        #if os(iOS)
        let session = AVAudioSession.sharedInstance()
        tokens.append(NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification, object: session, queue: .main
        ) { [weak self] note in
            guard let info = note.userInfo,
                  let raw = info[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
            let optionsRaw = info[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
            let shouldResume = AVAudioSession.InterruptionOptions(rawValue: optionsRaw).contains(.shouldResume)
            runOnMain {
                guard let self else { return }
                if type == .began {
                    if self.isPlaying {
                        self.wasInterrupted = true
                        self.pause()
                    }
                } else if shouldResume && self.wasInterrupted {
                    self.wasInterrupted = false
                    self.play()
                }
            }
        })
        tokens.append(NotificationCenter.default.addObserver(
            forName: AVAudioSession.routeChangeNotification, object: session, queue: .main
        ) { [weak self] note in
            guard let raw = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
                  AVAudioSession.RouteChangeReason(rawValue: raw) == .oldDeviceUnavailable else { return }
            // Наушники отключены — ставим на паузу.
            runOnMain {
                guard let self, self.isPlaying else { return }
                self.pause()
            }
        })
        #endif
    }

    // MARK: - Audio session

    private func configureAudioSession() {
        #if os(iOS)
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio, policy: .longFormAudio, options: [])
        #endif
    }

    private func activateAudioSession() {
        #if os(iOS)
        try? AVAudioSession.sharedInstance().setActive(true)
        #endif
    }

    // MARK: - Remote commands / Now Playing

    private func setupRemoteCommands() {
        let c = MPRemoteCommandCenter.shared()
        c.playCommand.addTarget { [weak self] _ in
            runOnMain { self?.play() }
            return .success
        }
        c.pauseCommand.addTarget { [weak self] _ in
            runOnMain { self?.pause() }
            return .success
        }
        c.togglePlayPauseCommand.addTarget { [weak self] _ in
            runOnMain { self?.toggle() }
            return .success
        }
        c.skipBackwardCommand.addTarget { [weak self] _ in
            runOnMain { self?.skipBackward() }
            return .success
        }
        c.skipForwardCommand.addTarget { [weak self] _ in
            runOnMain { self?.skipForward() }
            return .success
        }
        c.nextTrackCommand.addTarget { [weak self] _ in
            runOnMain { self?.nextChapter() }
            return .success
        }
        c.previousTrackCommand.addTarget { [weak self] _ in
            runOnMain { self?.previousChapter() }
            return .success
        }
        c.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let e = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            let t = e.positionTime
            runOnMain { self?.seekFromRemote(t) }
            return .success
        }
        c.changePlaybackRateCommand.supportedPlaybackRates = [0.75, 1.0, 1.25, 1.5, 1.75, 2.0].map { NSNumber(value: $0) }
        c.changePlaybackRateCommand.addTarget { [weak self] event in
            guard let e = event as? MPChangePlaybackRateCommandEvent else { return .commandFailed }
            let r = Double(e.playbackRate)
            runOnMain { self?.setRate(r) }
            return .success
        }
        c.seekForwardCommand.isEnabled = false
        c.seekBackwardCommand.isEnabled = false
        updateRemoteSkipIntervals()
    }

    func updateRemoteSkipIntervals() {
        let c = MPRemoteCommandCenter.shared()
        c.skipBackwardCommand.preferredIntervals = [NSNumber(value: Prefs.skipBackSeconds)]
        c.skipForwardCommand.preferredIntervals = [NSNumber(value: Prefs.skipForwardSeconds)]
    }

    private var nowPlayingByChapter: Bool { Prefs.chapterNowPlayingOn && hasChapters }

    private func seekFromRemote(_ t: Double) {
        if nowPlayingByChapter, let chapter = currentChapter {
            seek(to: chapter.start + t)
        } else {
            seek(to: t)
        }
    }

    func updateNowPlaying() {
        let center = MPNowPlayingInfoCenter.default()
        guard let book else {
            center.nowPlayingInfo = nil
            return
        }
        var info: [String: Any] = [:]
        if nowPlayingByChapter, let chapter = currentChapter {
            info[MPMediaItemPropertyTitle] = chapter.title
            info[MPMediaItemPropertyPlaybackDuration] = chapter.duration
            info[MPNowPlayingInfoPropertyElapsedPlaybackTime] = max(0, position - chapter.start)
            info[MPNowPlayingInfoPropertyChapterNumber] = currentChapterIndex
            info[MPNowPlayingInfoPropertyChapterCount] = book.chapters.count
        } else {
            info[MPMediaItemPropertyTitle] = book.title
            info[MPMediaItemPropertyPlaybackDuration] = book.duration
            info[MPNowPlayingInfoPropertyElapsedPlaybackTime] = position
        }
        info[MPMediaItemPropertyArtist] = book.displayAuthor
        info[MPMediaItemPropertyAlbumTitle] = book.title
        info[MPNowPlayingInfoPropertyPlaybackRate] = isPlaying ? rate : 0.0
        info[MPNowPlayingInfoPropertyDefaultPlaybackRate] = rate
        info[MPNowPlayingInfoPropertyMediaType] = MPNowPlayingInfoMediaType.audio.rawValue
        if let artwork { info[MPMediaItemPropertyArtwork] = artwork }
        center.nowPlayingInfo = info
        #if os(macOS)
        center.playbackState = isPlaying ? .playing : .paused
        #endif
    }

    private func loadArtwork(for book: Book) {
        artwork = nil
        let id = book.id
        let file = book.coverFile
        let dir = library.coversURL
        Task {
            // Нет картинки — на экран блокировки идёт дизайнерская обложка.
            let image = await CoverCache.shared.image(named: file, in: dir) ?? self.renderGeneratedCover(book)
            guard self.book?.id == id else { return }
            self.artwork = image.map(Player.makeArtwork)
            self.updateNowPlaying()
        }
    }

    private func renderGeneratedCover(_ book: Book) -> CGImage? {
        let renderer = ImageRenderer(content: GeneratedCover(
            title: book.title, author: book.author ?? book.collection, style: library.coverStyle(for: book)
        ).frame(width: 300, height: 300))
        renderer.scale = 2
        return renderer.cgImage
    }

    /// Обновляет картинку на экране блокировки после смены дизайна обложки.
    func refreshArtwork() {
        if let book { loadArtwork(for: book) }
    }

    /// Создаётся вне главного актора: MediaPlayer вызывает обработчик с любого потока.
    nonisolated private static func makeArtwork(_ cgImage: CGImage) -> MPMediaItemArtwork {
        #if os(iOS)
        let image = UIImage(cgImage: cgImage)
        #else
        let image = NSImage(cgImage: cgImage, size: NSSize(width: cgImage.width, height: cgImage.height))
        #endif
        return MPMediaItemArtwork(boundsSize: image.size) { _ in image }
    }
}
