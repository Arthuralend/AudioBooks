import SwiftUI

enum PlayerSheet: String, Identifiable {
    case chapters, bookmarks, speed
    var id: String { rawValue }
}

/// Главный экран приложения: текущая книга.
struct PlayerView: View {
    var isWide: Bool

    @Environment(Player.self) private var player
    @Environment(Library.self) private var library
    @AppStorage(Prefs.skipBack) private var skipBack: Double = 15
    @AppStorage(Prefs.skipForward) private var skipForward: Double = 30
    @State private var sheet: PlayerSheet?
    @State private var scrubValue: Double?

    var body: some View {
        if let book = player.book {
            GeometryReader { geo in
                VStack(spacing: 0) {
                    header(book)
                    cover(book)
                        .frame(maxWidth: 420, maxHeight: geo.size.height * 0.46)
                        .padding(.vertical, 14)
                        .frame(maxHeight: .infinity)
                    titles(book)
                    scrubber(book)
                        .padding(.top, 16)
                    controls
                        .padding(.top, 10)
                    bottomBar(book)
                        .padding(.top, 14)
                    if !isWide {
                        LibraryHandle().padding(.top, 16)
                    }
                }
                .frame(maxWidth: 560)
                .padding(.horizontal, 24)
                .padding(.top, 10)
                .padding(.bottom, isWide ? 24 : 4)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .background { PlayerBackground(book: book) }
            .sheet(item: $sheet) { which in
                sheetContent(which)
                    .environment(player)
                    .environment(library)
                    #if os(macOS)
                    .frame(minWidth: 440, idealWidth: 480, minHeight: 520, idealHeight: 620)
                    #else
                    .presentationBackground(Theme.background)
                    .presentationDragIndicator(.visible)
                    #endif
            }
            .sensoryFeedback(.impact(weight: .medium), trigger: player.isPlaying)
        } else {
            ContentUnavailableView("Ничего не играет", systemImage: "headphones",
                                   description: Text("Выберите книгу в библиотеке"))
                .background(AppBackground())
        }
    }

    // MARK: - Parts

    /// Обложка. Двойное нажатие слева или справа — перемотка.
    private func cover(_ book: Book) -> some View {
        CoverView(book: book, cornerRadius: 7)
            .overlay {
                HStack(spacing: 0) {
                    Color.clear.contentShape(Rectangle()).onTapGesture(count: 2) { player.skipBackward() }
                    Color.clear.contentShape(Rectangle()).onTapGesture(count: 2) { player.skipForward() }
                }
                .accessibilityHidden(true)
            }
            .shadow(color: Theme.shadow, radius: 5, x: 1, y: 3)
            .shadow(color: Theme.shadow, radius: 26, y: 16)
            .overlay(alignment: .bottom) {
                if let origin = player.returnPosition {
                    Button { player.undoJump() } label: {
                        Label("Вернуться на \(Fmt.clock(origin))", systemImage: "arrow.uturn.backward")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.background)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                            .background(Theme.text, in: Capsule())
                            .fixedSize()
                    }
                    .buttonStyle(.plain)
                    .offset(y: 14)
                    .transition(.scale(scale: 0.9).combined(with: .opacity))
                }
            }
            .animation(.snappy, value: player.returnPosition)
    }

    private func header(_ book: Book) -> some View {
        HStack {
            Group {
                if isWide {
                    Button { player.isLibraryOpen.toggle() } label: {
                        Image(systemName: "sidebar.left")
                            .font(.system(size: 16, weight: .semibold))
                            .frame(width: 40, height: 40)
                            .background(Theme.surfaceHigh.opacity(0.7), in: Circle())
                    }
                    .buttonStyle(TransportButtonStyle())
                    .help(player.isLibraryOpen ? "Скрыть библиотеку" : "Показать библиотеку")
                    .accessibilityLabel(player.isLibraryOpen ? "Скрыть библиотеку" : "Показать библиотеку")
                } else {
                    airPlay
                }
            }
            .frame(width: 40, height: 40)
            Spacer()
            VStack(spacing: 2) {
                Text(player.isPlaying ? "Сейчас играет" : "На паузе")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.textSecondary)
                if let collection = book.collection, collection != book.displayAuthor {
                    Text(collection)
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary.opacity(0.8))
                        .lineLimit(1)
                }
            }
            Spacer()
            Menu {
                Button { player.addBookmark() } label: { Label("Добавить закладку", systemImage: "bookmark") }
                Button { sheet = .bookmarks } label: { Label("Закладки", systemImage: "bookmark.square") }
                Button { sheet = .chapters } label: { Label("Главы", systemImage: "list.bullet") }
                if book.coverFile == nil {
                    Button {
                        library.nextCoverStyle(for: book)
                        player.refreshArtwork()
                    } label: { Label("Другая обложка", systemImage: "paintpalette") }
                }
                Divider()
                Button {
                    library.setFinished(book.id, true)
                    player.pause()
                } label: { Label("Отметить прослушанной", systemImage: "checkmark.circle") }
                Button { player.jump(to: 0) } label: { Label("Начать сначала", systemImage: "backward.end") }
                #if os(macOS)
                Button { library.revealInFinder(book) } label: { Label("Показать в Finder", systemImage: "folder") }
                #endif
                Divider()
                Button(role: .destructive) { player.close() } label: { Label("Закрыть книгу", systemImage: "xmark") }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(Theme.text)
                    .frame(width: 40, height: 40)
                    .background(Theme.surfaceHigh.opacity(0.7), in: Circle())
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .fixedSize()
        }
    }

    private func titles(_ book: Book) -> some View {
        VStack(spacing: 6) {
            Text(book.title)
                .font(Theme.serif(.title2, weight: .semibold))
                .foregroundStyle(Theme.text)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
            Text(book.displayAuthor)
                .font(.subheadline)
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(1)
            if player.hasChapters, let chapter = player.currentChapter {
                Button { sheet = .chapters } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "list.bullet").font(.caption.weight(.bold))
                        Text(chapter.title).lineLimit(1)
                        Text("· \(player.currentChapterIndex + 1)/\(book.chapters.count)")
                            .foregroundStyle(Theme.textSecondary)
                    }
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.text)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Theme.surfaceHigh.opacity(0.75), in: Capsule())
                }
                .buttonStyle(.plain)
                .padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity)
    }

    /// Скраббер работает в пределах текущей главы (или всей книги, если глав нет).
    private func scrubber(_ book: Book) -> some View {
        let range = scrubRange(book)
        let length = max(0.001, range.upperBound - range.lowerBound)
        let fraction = (player.position - range.lowerBound) / length
        let shownTime = scrubValue.map { range.lowerBound + $0 * length } ?? player.position

        return VStack(spacing: 6) {
            WaveformScrubber(
                value: min(1, max(0, fraction)),
                seed: book.seed &+ player.currentChapterIndex,
                onChanging: { scrubValue = $0 },
                onCommit: { v in player.jump(to: range.lowerBound + v * length) }
            )
            HStack {
                Text(Fmt.clock(shownTime - range.lowerBound))
                Spacer()
                if scrubValue == nil {
                    Text(remainingSummary(book))
                        .foregroundStyle(Theme.textSecondary.opacity(0.9))
                } else {
                    Text(Fmt.clock(shownTime))
                        .foregroundStyle(Theme.accent)
                }
                Spacer()
                Text("-" + Fmt.clock(range.upperBound - shownTime))
            }
            .font(.caption.monospacedDigit().weight(.medium))
            .foregroundStyle(Theme.textSecondary)
        }
    }

    private func scrubRange(_ book: Book) -> ClosedRange<Double> {
        if player.hasChapters, let chapter = player.currentChapter {
            return chapter.start...max(chapter.start + 0.001, chapter.end)
        }
        return 0...max(0.001, book.duration)
    }

    private func remainingSummary(_ book: Book) -> String {
        let left = player.remainingInBook / max(0.1, player.rate)
        return "\(Int(player.bookFraction * 100))% · ещё \(Fmt.long(left))"
    }

    private var controls: some View {
        HStack(spacing: 0) {
            transport("backward.end.fill", size: 20, label: "Предыдущая глава") { player.previousChapter() }
            Spacer(minLength: 4)
            transport("gobackward.\(Int(skipBack))", size: 28, label: "Назад") { player.skipBackward() }
            Spacer(minLength: 4)
            Button { player.toggle() } label: {
                Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 32, weight: .bold))
                    .foregroundStyle(Theme.onAccent)
                    .contentTransition(.symbolEffect(.replace))
                    .offset(x: player.isPlaying ? 0 : 2)
                    .frame(width: 80, height: 80)
                    .background {
                        Circle()
                            .fill(Theme.accent)
                    }
            }
            .buttonStyle(TransportButtonStyle())
            .accessibilityLabel(player.isPlaying ? "Пауза" : "Воспроизвести")
            Spacer(minLength: 4)
            transport("goforward.\(Int(skipForward))", size: 28, label: "Вперёд") { player.skipForward() }
            Spacer(minLength: 4)
            transport("forward.end.fill", size: 20, label: "Следующая глава") { player.nextChapter() }
        }
        .frame(maxWidth: 420)
    }

    private func transport(_ symbol: String, size: CGFloat, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .semibold))
                .frame(width: 54, height: 54)
        }
        .buttonStyle(TransportButtonStyle())
        .accessibilityLabel(label)
    }

    private func bottomBar(_ book: Book) -> some View {
        HStack(spacing: 10) {
            Button { sheet = .speed } label: {
                Text(Fmt.rate(player.rate))
                    .monospacedDigit()
                    .frame(minWidth: 44)
            }
            .buttonStyle(PillButtonStyle(active: player.rate != 1))
            .help("Скорость воспроизведения")

            SleepTimerMenu()

            Spacer(minLength: 0)

            Button { player.addBookmark() } label: {
                Image(systemName: "bookmark")
            }
            .buttonStyle(PillButtonStyle())
            .help("Добавить закладку")
            .contextMenu {
                Button("Все закладки") { sheet = .bookmarks }
            }

            Button { sheet = .chapters } label: {
                Image(systemName: "list.bullet")
            }
            .buttonStyle(PillButtonStyle())
            .help("Главы и закладки")

            if isWide { airPlay }
        }
        .frame(maxWidth: 460)
    }

    private var airPlay: some View {
        #if os(iOS)
        RoutePicker().frame(width: 38, height: 38)
        #else
        RoutePicker(player: player.avPlayer).frame(width: 34, height: 34)
        #endif
    }

    @ViewBuilder
    private func sheetContent(_ which: PlayerSheet) -> some View {
        switch which {
        case .chapters: ChaptersBookmarksView(initialTab: .chapters)
        case .bookmarks: ChaptersBookmarksView(initialTab: .bookmarks)
        case .speed: SpeedSheet()
        }
    }
}

/// Размытая обложка на фоне плеера.
struct PlayerBackground: View {
    let book: Book
    var body: some View {
        ZStack {
            Theme.background
            CoverBackdrop(book: book).opacity(0.38)
            LinearGradient(
                colors: [Theme.background.opacity(0.1), Theme.background.opacity(0.8), Theme.background],
                startPoint: .top, endPoint: .bottom
            )
        }
        .ignoresSafeArea()
    }
}

// MARK: - Sleep timer

struct SleepTimerMenu: View {
    @Environment(Player.self) private var player

    var body: some View {
        Menu {
            if player.isSleepTimerActive {
                Button { player.cancelSleepTimer() } label: { Label("Выключить таймер", systemImage: "moon.zzz") }
                if player.sleepRemaining != nil {
                    Button { player.extendSleepTimer() } label: { Label("Ещё 5 минут", systemImage: "plus") }
                }
                Divider()
            }
            ForEach([5, 10, 15, 30, 45, 60, 90], id: \.self) { m in
                Button("\(m) мин") { player.setSleepTimer(minutes: m) }
            }
            Button { player.setSleepAtChapterEnd() } label: {
                Label("До конца главы", systemImage: "text.badge.checkmark")
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: player.isSleepTimerActive ? "moon.zzz.fill" : "moon.zzz")
                if let remaining = player.sleepRemaining {
                    Text(Fmt.clock(remaining)).monospacedDigit()
                } else if player.sleepAtChapterEnd {
                    Text("Глава")
                }
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(player.isSleepTimerActive ? Theme.background : Theme.text)
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(
                Capsule().fill(player.isSleepTimerActive ? AnyShapeStyle(Theme.text) : AnyShapeStyle(Theme.surfaceHigh))
            )
            .overlay(Capsule().strokeBorder(Theme.hairline))
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Таймер сна")
    }
}

// MARK: - Library handle

/// Свёрнутая библиотека внизу плеера: нажмите или потяните вверх.
struct LibraryHandle: View {
    @Environment(Player.self) private var player
    @Environment(Library.self) private var library

    var body: some View {
        let others = library.books.filter { $0.id != player.book?.id }
            .sorted { recency($0) > recency($1) }
            .prefix(3)
        Button { player.isLibraryOpen = true } label: {
            HStack(spacing: 12) {
                if !others.isEmpty {
                    HStack(alignment: .bottom, spacing: 4) {
                        ForEach(Array(others)) { book in
                            CoverView(book: book, cornerRadius: 2.5).frame(width: 27, height: 36, alignment: .bottom)
                        }
                    }
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text("Библиотека").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text)
                    Text("Книг: \(library.books.count)").font(.caption).foregroundStyle(Theme.textSecondary)
                }
                Spacer()
                Image(systemName: "chevron.up")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(Theme.textSecondary)
            }
            .padding(.horizontal, 14)
            .frame(height: 56)
            .card(radius: 18)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .simultaneousGesture(DragGesture(minimumDistance: 15).onEnded { g in
            if g.translation.height < -25 { player.isLibraryOpen = true }
        })
        .accessibilityHint("Открывает список книг")
    }

    private func recency(_ book: Book) -> Date {
        library.progress(for: book.id).lastPlayed ?? book.addedAt
    }
}
