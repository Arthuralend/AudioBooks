import SwiftUI

// MARK: - Shelf

/// Книжная полка: ряды книг, стоящих на деревянной планке.
struct BookShelf: View {
    let books: [Book]
    let width: CGFloat
    var onDelete: (Book) -> Void

    private let spacing: CGFloat = 26

    var body: some View {
        let columns = max(2, Int((width + spacing) / (140 + spacing)))
        let slot = max(60, (width - spacing * CGFloat(columns - 1)) / CGFloat(columns))
        let height = slot / GeneratedCover.aspect
        let rows = stride(from: 0, to: books.count, by: columns).map { Array(books[$0..<min($0 + columns, books.count)]) }

        LazyVStack(alignment: .leading, spacing: 26) {
            ForEach(rows, id: \.first?.id) { row in
                ZStack(alignment: .top) {
                    ShelfPlank().padding(.horizontal, -10).padding(.top, height)
                    HStack(alignment: .top, spacing: spacing) {
                        ForEach(row) { book in
                            ShelfBook(book: book, coverHeight: height, onDelete: { onDelete(book) })
                                .frame(width: slot)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }
}

struct ShelfPlank: View {
    var body: some View {
        VStack(spacing: 0) {
            Theme.plankEdge.frame(height: 2)
            LinearGradient(colors: [Theme.plankTop, Theme.plankBottom], startPoint: .top, endPoint: .bottom)
                .frame(height: 9)
        }
        .clipShape(RoundedRectangle(cornerRadius: 1.5))
        .shadow(color: Theme.shadow, radius: 5, y: 4)
    }
}

struct ShelfBook: View {
    let book: Book
    let coverHeight: CGFloat
    var onDelete: () -> Void

    @Environment(Library.self) private var library
    @Environment(Player.self) private var player
    @State private var hovering = false

    var body: some View {
        let status = library.status(for: book)
        let isCurrent = player.book?.id == book.id
        Button { player.choose(book) } label: {
            VStack(spacing: 0) {
                CoverView(book: book, cornerRadius: 4)
                    .overlay(alignment: .topTrailing) {
                        if isCurrent {
                            NowPlayingBadge(isPlaying: player.isPlaying).padding(7)
                        } else if status == .listening {
                            // закладка-ляссе, как на иконке приложения
                            RibbonShape().fill(Theme.accent).frame(width: 13, height: 28).padding(.trailing, 11)
                        } else if status == .finished {
                            Image(systemName: "checkmark")
                                .font(.caption2.weight(.heavy))
                                .foregroundStyle(Theme.background)
                                .padding(6)
                                .background(Theme.text, in: Circle())
                                .padding(7)
                        }
                    }
                    .shadow(color: Theme.shadow, radius: hovering ? 9 : 4, x: 2, y: 1)
                    .frame(maxWidth: .infinity)
                    .frame(height: coverHeight, alignment: .bottom)
                    .offset(y: hovering ? -5 : 0)

                VStack(spacing: 3) {
                    Text(book.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.text)
                        .lineLimit(2)
                    Text(book.displayAuthor)
                        .font(.footnote)
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(1)
                    if status == .listening {
                        ProgressLine(value: library.fraction(for: book), height: 3)
                            .frame(maxWidth: 90)
                            .padding(.vertical, 3)
                    }
                    Text(subtitle(status))
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(1)
                }
                .multilineTextAlignment(.center)
                .padding(.top, 24)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { h in withAnimation(.snappy(duration: 0.2)) { hovering = h } }
        .contextMenu { BookContextMenu(book: book, onDelete: onDelete) }
    }

    private func subtitle(_ status: BookStatus) -> String {
        switch status {
        case .new: Fmt.long(book.duration)
        case .listening: "ещё \(Fmt.long(library.remaining(for: book)))"
        case .finished: "Прослушано"
        }
    }
}

nonisolated struct RibbonShape: Shape {
    func path(in r: CGRect) -> Path {
        Path { p in
            p.move(to: CGPoint(x: r.minX, y: r.minY))
            p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
            p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
            p.addLine(to: CGPoint(x: r.midX, y: r.maxY - r.width * 0.45))
            p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
            p.closeSubpath()
        }
    }
}

// MARK: - List row

struct BookListRow: View {
    let book: Book
    var onDelete: () -> Void

    @Environment(Library.self) private var library
    @Environment(Player.self) private var player

    var body: some View {
        let status = library.status(for: book)
        let isCurrent = player.book?.id == book.id
        Button {
            player.choose(book)
        } label: {
            HStack(spacing: 14) {
                CoverView(book: book, cornerRadius: 4)
                    .frame(width: 64, height: 64)
                    .shadow(color: Theme.shadow, radius: 4, y: 2)
                VStack(alignment: .leading, spacing: 4) {
                    Text(book.title)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Theme.text)
                        .lineLimit(1)
                    Text(book.displayAuthor)
                        .font(.subheadline)
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(1)
                    HStack(spacing: 8) {
                        if status == .listening {
                            ProgressLine(value: library.fraction(for: book), height: 3)
                                .frame(maxWidth: 120)
                        }
                        Text(status == .finished ? "Прослушано" : status == .new
                             ? "\(Fmt.long(book.duration)) · \(book.chapters.count) гл."
                             : "Осталось \(Fmt.long(library.remaining(for: book)))")
                            .font(.caption)
                            .foregroundStyle(Theme.textSecondary.opacity(0.85))
                    }
                }
                Spacer(minLength: 8)
                if isCurrent {
                    NowPlayingBadge(isPlaying: player.isPlaying)
                } else if status == .finished {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.text)
                }
            }
            .padding(10)
            .card(radius: 16)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu { BookContextMenu(book: book, onDelete: onDelete) }
    }
}

// MARK: - Context menu

struct BookContextMenu: View {
    let book: Book
    var onDelete: () -> Void
    @Environment(Library.self) private var library
    @Environment(Player.self) private var player

    var body: some View {
        let status = library.status(for: book)
        Button {
            player.choose(book)
        } label: {
            Label("Слушать", systemImage: "play.fill")
        }
        if status == .finished {
            Button {
                library.setFinished(book.id, false)
            } label: {
                Label("Отметить непрослушанной", systemImage: "arrow.uturn.backward")
            }
        } else {
            Button {
                if player.book?.id == book.id { player.pause() }
                library.setFinished(book.id, true)
            } label: {
                Label("Отметить прослушанной", systemImage: "checkmark.circle")
            }
        }
        if status != .new {
            Button {
                if player.book?.id == book.id { player.seek(to: 0) }
                library.resetProgress(book.id)
            } label: {
                Label("Начать сначала", systemImage: "backward.end")
            }
        }
        if book.coverFile == nil {
            Button {
                library.nextCoverStyle(for: book)
                if player.book?.id == book.id { player.refreshArtwork() }
            } label: {
                Label("Другая обложка", systemImage: "paintpalette")
            }
        }
        #if os(macOS)
        Button {
            library.revealInFinder(book)
        } label: {
            Label("Показать в Finder", systemImage: "folder")
        }
        #endif
        Divider()
        Button(role: .destructive, action: onDelete) {
            Label("Удалить", systemImage: "trash")
        }
    }
}

// MARK: - Continue listening

struct ContinueListeningCard: View {
    let book: Book
    @Environment(Library.self) private var library
    @Environment(Player.self) private var player

    var body: some View {
        let isCurrent = player.book?.id == book.id
        let fraction = isCurrent ? player.bookFraction : library.fraction(for: book)
        let position = isCurrent ? player.position : library.progress(for: book.id).position
        let chapter = book.chapter(at: position)

        HStack(spacing: 18) {
            CoverView(book: book, cornerRadius: 5)
                .frame(width: 96, height: 132)
                .shadow(color: Theme.shadow, radius: 10, y: 5)

            VStack(alignment: .leading, spacing: 6) {
                Text("Продолжить")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.accent)
                Text(book.title)
                    .font(Theme.serif(.title3, weight: .semibold))
                    .foregroundStyle(Theme.text)
                    .lineLimit(2)
                Text(book.displayAuthor)
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
                if let chapter, book.chapters.count > 1 {
                    Text(chapter.title)
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary.opacity(0.8))
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                HStack(spacing: 10) {
                    ProgressLine(value: fraction, height: 4)
                    Text("\(Int(fraction * 100))%")
                        .font(.caption.monospacedDigit().weight(.semibold))
                        .foregroundStyle(Theme.textSecondary)
                }
            }

            Button {
                if isCurrent { player.toggle() } else { player.choose(book) }
            } label: {
                Image(systemName: isCurrent && player.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(Theme.onAccent)
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: 56, height: 56)
                    .background(Theme.accent, in: Circle())
            }
            .buttonStyle(TransportButtonStyle())
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            ZStack {
                Theme.surface
                CoverBackdrop(book: book).opacity(0.25)
            }
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Theme.hairline))
        .contentShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .onTapGesture {
            player.open(book, autoplay: false)
        }
    }
}
