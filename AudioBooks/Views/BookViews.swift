import SwiftUI

// MARK: - Grid cell

struct BookGridCell: View {
    let book: Book
    var onDelete: () -> Void

    @Environment(Library.self) private var library
    @Environment(Player.self) private var player
    @State private var hovering = false

    var body: some View {
        let status = library.status(for: book)
        let isCurrent = player.book?.id == book.id
        Button {
            player.open(book)
            player.isExpanded = true
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                CoverView(book: book, cornerRadius: 14)
                    .overlay(alignment: .bottom) {
                        if status == .listening {
                            ProgressLine(value: library.fraction(for: book), height: 4, track: .black.opacity(0.45))
                                .padding(.horizontal, 10)
                                .padding(.bottom, 10)
                        }
                    }
                    .overlay(alignment: .topTrailing) {
                        if isCurrent {
                            NowPlayingBadge(isPlaying: player.isPlaying).padding(8)
                        } else if status == .finished {
                            Image(systemName: "checkmark")
                                .font(.caption.weight(.heavy))
                                .foregroundStyle(Theme.background)
                                .padding(7)
                                .background(Theme.text, in: Circle())
                                .padding(8)
                        } else if status == .new {
                            Text("НОВАЯ")
                                .font(.system(size: 9, weight: .heavy))
                                .tracking(0.8)
                                .foregroundStyle(Theme.onAccent)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 4)
                                .background(Theme.accent, in: Capsule())
                                .padding(8)
                        }
                    }
                    .shadow(color: Theme.shadow, radius: hovering ? 14 : 8, y: hovering ? 8 : 4)
                    .scaleEffect(hovering ? 1.03 : 1)

                VStack(alignment: .leading, spacing: 3) {
                    Text(book.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.text)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    Text(book.displayAuthor)
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(1)
                    Text(subtitle(status))
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(status == .listening ? Theme.accent : Theme.textSecondary.opacity(0.8))
                        .lineLimit(1)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { h in withAnimation(.spring(response: 0.3)) { hovering = h } }
        .contextMenu { BookContextMenu(book: book, onDelete: onDelete) }
    }

    private func subtitle(_ status: BookStatus) -> String {
        switch status {
        case .new: Fmt.long(book.duration)
        case .listening: "Осталось \(Fmt.long(library.remaining(for: book)))"
        case .finished: "Прослушано"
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
            player.open(book)
            player.isExpanded = true
        } label: {
            HStack(spacing: 14) {
                CoverView(book: book, cornerRadius: 10)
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
            player.open(book)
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
            CoverView(book: book, cornerRadius: 14)
                .frame(width: 118, height: 118)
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
                if isCurrent { player.toggle() } else { player.open(book) }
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
                ArtworkImage(book: book)
                    .blur(radius: 50)
                    .opacity(0.18)
            }
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Theme.hairline))
        .contentShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .onTapGesture {
            if !isCurrent { player.open(book, autoplay: false) }
            player.isExpanded = true
        }
    }
}
