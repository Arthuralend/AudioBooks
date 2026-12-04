import SwiftUI

enum PlayerSheet: String, Identifiable {
    case chapters, bookmarks, speed
    var id: String { rawValue }
}

struct PlayerView: View {
    enum Style { case full, sidebar }
    let style: Style

    @Environment(Player.self) private var player
    @Environment(Library.self) private var library
    @Environment(\.dismiss) private var dismiss
    @AppStorage(Prefs.skipBack) private var skipBack: Double = 15
    @AppStorage(Prefs.skipForward) private var skipForward: Double = 30
    @State private var sheet: PlayerSheet?
    @State private var scrubValue: Double?

    var body: some View {
        if let book = player.book {
            GeometryReader { geo in
                let coverSize = min(geo.size.width - 64, geo.size.height * (style == .full ? 0.42 : 0.36), 400)
                VStack(spacing: 0) {
                    header(book)
                    Spacer(minLength: 8)
                    CoverView(book: book, cornerRadius: 22)
                        .frame(width: max(120, coverSize), height: max(120, coverSize))
                        .shadow(color: .black.opacity(0.6), radius: 30, y: 18)
                        .scaleEffect(player.isPlaying ? 1 : 0.92)
                        .animation(.spring(response: 0.5, dampingFraction: 0.7), value: player.isPlaying)
                    Spacer(minLength: 12)
                    titles(book)
                    scrubber(book)
                        .padding(.top, 18)
                    controls
                        .padding(.top, 14)
                    Spacer(minLength: 10)
                    bottomBar(book)
                }
                .padding(.horizontal, 24)
                .padding(.top, style == .full ? 10 : 18)
                .padding(.bottom, 18)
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
                    .presentationBackground(Theme.ink)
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

    private func header(_ book: Book) -> some View {
        HStack {
            if style == .full {
                Button { dismiss() } label: {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 17, weight: .bold))
                        .frame(width: 40, height: 40)
                        .background(Theme.surfaceHigh.opacity(0.7), in: Circle())
                }
                .buttonStyle(TransportButtonStyle())
                .keyboardShortcut(.cancelAction)
            }
            Spacer()
            VStack(spacing: 2) {
                Text("СЕЙЧАС ИГРАЕТ")
                    .font(.caption2.weight(.heavy))
                    .tracking(1.2)
                    .foregroundStyle(Theme.creamDim)
                if let collection = book.collection {
                    Text(collection)
                        .font(.caption)
                        .foregroundStyle(Theme.creamDim.opacity(0.8))
                        .lineLimit(1)
                }
            }
            Spacer()
            Menu {
                Button { player.addBookmark() } label: { Label("Добавить закладку", systemImage: "bookmark") }
                Button { sheet = .bookmarks } label: { Label("Закладки", systemImage: "bookmark.square") }
                Button { sheet = .chapters } label: { Label("Главы", systemImage: "list.bullet") }
                Divider()
                Button {
                    library.setFinished(book.id, true)
                    player.pause()
                } label: { Label("Отметить прослушанной", systemImage: "checkmark.circle") }
                Button { player.seek(to: 0) } label: { Label("Начать сначала", systemImage: "backward.end") }
                #if os(macOS)
                Button { library.revealInFinder(book) } label: { Label("Показать в Finder", systemImage: "folder") }
                #endif
                Divider()
                Button(role: .destructive) { player.close() } label: { Label("Закрыть книгу", systemImage: "xmark") }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(Theme.cream)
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
                .font(.system(.title2, design: .serif).weight(.bold))
                .foregroundStyle(Theme.cream)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
            Text(book.displayAuthor)
                .font(.subheadline)
                .foregroundStyle(Theme.creamDim)
                .lineLimit(1)
            if player.hasChapters, let chapter = player.currentChapter {
                Button { sheet = .chapters } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "list.bullet").font(.caption.weight(.bold))
                        Text(chapter.title).lineLimit(1)
                        Text("· \(player.currentChapterIndex + 1)/\(book.chapters.count)")
                            .foregroundStyle(Theme.creamDim)
                    }
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.cream)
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
                onCommit: { v in player.seek(to: range.lowerBound + v * length) }
            )
            HStack {
                Text(Fmt.clock(shownTime - range.lowerBound))
                Spacer()
                if scrubValue == nil {
                    Text(remainingSummary(book))
                        .foregroundStyle(Theme.creamDim.opacity(0.9))
                } else {
                    Text(Fmt.clock(shownTime))
                        .foregroundStyle(Theme.redBright)
                }
                Spacer()
                Text("-" + Fmt.clock(range.upperBound - shownTime))
            }
            .font(.caption.monospacedDigit().weight(.medium))
            .foregroundStyle(Theme.creamDim)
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
                    .foregroundStyle(Theme.cream)
                    .contentTransition(.symbolEffect(.replace))
                    .offset(x: player.isPlaying ? 0 : 2)
                    .frame(width: 80, height: 80)
                    .background {
                        Circle()
                            .fill(Theme.redGradient)
                            .overlay(Circle().strokeBorder(Theme.cream.opacity(0.25), lineWidth: 1))
                            .shadow(color: Theme.red.opacity(0.55), radius: 18, y: 6)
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

            #if os(iOS)
            RoutePicker()
                .frame(width: 38, height: 38)
            #else
            RoutePicker(player: player.avPlayer)
                .frame(width: 34, height: 34)
            #endif
        }
        .frame(maxWidth: 460)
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
            Theme.ink
            ArtworkImage(book: book)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .blur(radius: 80)
                .opacity(0.55)
                .clipped()
            LinearGradient(
                colors: [Theme.ink.opacity(0.25), Theme.ink.opacity(0.75), Theme.ink.opacity(0.97)],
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
            .foregroundStyle(player.isSleepTimerActive ? Theme.ink : Theme.cream)
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(
                Capsule().fill(player.isSleepTimerActive ? AnyShapeStyle(Theme.creamGradient) : AnyShapeStyle(Theme.surfaceHigh))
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
