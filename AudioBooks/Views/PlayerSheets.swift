import SwiftUI

// MARK: - Chapters & bookmarks

struct ChaptersBookmarksView: View {
    enum Tab: Hashable { case chapters, bookmarks }

    @Environment(Player.self) private var player
    @Environment(Library.self) private var library
    @Environment(\.dismiss) private var dismiss
    @State private var tab: Tab
    @State private var editing: Bookmark?
    @State private var noteText = ""

    init(initialTab: Tab) {
        _tab = State(initialValue: initialTab)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("", selection: $tab) {
                    Text("Главы").tag(Tab.chapters)
                    Text("Закладки").tag(Tab.bookmarks)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .padding(.horizontal, 20)
                .padding(.vertical, 10)

                if let book = player.book {
                    switch tab {
                    case .chapters: chapters(book)
                    case .bookmarks: bookmarks(book)
                    }
                }
            }
            .background(AppBackground())
            .navigationTitle(player.book?.title ?? "")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Готово") { dismiss() }
                }
                if tab == .bookmarks {
                    ToolbarItem(placement: .primaryAction) {
                        Button { player.addBookmark() } label: { Label("Добавить", systemImage: "plus") }
                    }
                }
            }
            .alert("Заметка к закладке", isPresented: Binding(get: { editing != nil }, set: { if !$0 { editing = nil } })) {
                TextField("Текст заметки", text: $noteText)
                Button("Сохранить") {
                    if var bm = editing, let book = player.book {
                        bm.note = noteText
                        library.updateBookmark(book.id, bookmark: bm)
                    }
                    editing = nil
                }
                Button("Отмена", role: .cancel) { editing = nil }
            }
        }
    }

    private func chapters(_ book: Book) -> some View {
        ScrollViewReader { proxy in
            List {
                ForEach(book.chapters) { chapter in
                    let current = chapter.id == player.currentChapterIndex
                    let done = player.position >= chapter.end - 0.5
                    Button {
                        player.play(chapter: chapter)
                        dismiss()
                    } label: {
                        HStack(spacing: 14) {
                            ZStack {
                                if current {
                                    Image(systemName: "waveform")
                                        .font(.footnote.weight(.bold))
                                        .foregroundStyle(Theme.accent)
                                        .symbolEffect(.variableColor.iterative, isActive: player.isPlaying)
                                } else {
                                    Text("\(chapter.id + 1)")
                                        .font(.footnote.monospacedDigit().weight(.semibold))
                                        .foregroundStyle(done ? Theme.textSecondary.opacity(0.5) : Theme.textSecondary)
                                }
                            }
                            .frame(width: 30)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(chapter.title)
                                    .font(.body.weight(current ? .semibold : .regular))
                                    .foregroundStyle(current ? Theme.text : (done ? Theme.textSecondary.opacity(0.6) : Theme.text))
                                    .lineLimit(2)
                                if current {
                                    ProgressLine(value: (player.position - chapter.start) / max(1, chapter.duration), height: 3)
                                }
                            }
                            Spacer()
                            Text(Fmt.clock(chapter.duration))
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(Theme.textSecondary)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .listRowBackground(current ? Theme.accent.opacity(0.14) : Color.clear)
                    .id(chapter.id)
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .onAppear { proxy.scrollTo(player.currentChapterIndex, anchor: .center) }
        }
    }

    @ViewBuilder
    private func bookmarks(_ book: Book) -> some View {
        let items = library.progress(for: book.id).bookmarks
        if items.isEmpty {
            ContentUnavailableView {
                Label("Нет закладок", systemImage: "bookmark")
            } description: {
                Text("Нажмите «＋» или кнопку закладки в плеере, чтобы отметить момент.")
            } actions: {
                Button("Добавить закладку здесь") { player.addBookmark() }
                    .buttonStyle(PillButtonStyle(active: true))
            }
            .frame(maxHeight: .infinity)
        } else {
            List {
                ForEach(items) { bm in
                    Button {
                        player.seek(to: bm.time)
                        if !player.isPlaying { player.play() }
                        dismiss()
                    } label: {
                        HStack(spacing: 14) {
                            Image(systemName: "bookmark.fill")
                                .foregroundStyle(Theme.accent)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(bm.note.isEmpty ? (book.chapter(at: bm.time)?.title ?? "Закладка") : bm.note)
                                    .foregroundStyle(Theme.text)
                                    .lineLimit(2)
                                Text("\(Fmt.clock(bm.time)) · \(bm.created.formatted(date: .abbreviated, time: .shortened))")
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(Theme.textSecondary)
                            }
                            Spacer()
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .listRowBackground(Color.clear)
                    .contextMenu {
                        Button { startEditing(bm) } label: { Label("Изменить заметку", systemImage: "pencil") }
                        Button(role: .destructive) { library.deleteBookmark(book.id, bookmarkID: bm.id) } label: {
                            Label("Удалить", systemImage: "trash")
                        }
                    }
                    .swipeActions(edge: .trailing) {
                        Button(role: .destructive) { library.deleteBookmark(book.id, bookmarkID: bm.id) } label: {
                            Label("Удалить", systemImage: "trash")
                        }
                        Button { startEditing(bm) } label: { Label("Заметка", systemImage: "pencil") }
                            .tint(Theme.steel)
                    }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
        }
    }

    private func startEditing(_ bm: Bookmark) {
        noteText = bm.note
        editing = bm
    }
}

// MARK: - Speed

struct SpeedSheet: View {
    @Environment(Player.self) private var player
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 22) {
            HStack {
                Text("Скорость").font(.headline).foregroundStyle(Theme.text)
                Spacer()
                Button("Готово") { dismiss() }
                    .font(.headline)
                    .foregroundStyle(Theme.accent)
                    .buttonStyle(.plain)
            }

            Text(Fmt.rate(player.rate))
                .font(.system(size: 52, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(Theme.text)
                .contentTransition(.numericText(value: player.rate))
                .animation(.snappy, value: player.rate)

            HStack(spacing: 14) {
                stepButton("minus") { player.setRate(player.rate - 0.05) }
                Slider(
                    value: Binding(get: { player.rate }, set: { player.setRate($0) }),
                    in: 0.5...3.0,
                    step: 0.05
                )
                .tint(Theme.accent)
                stepButton("plus") { player.setRate(player.rate + 0.05) }
            }

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 5), spacing: 10) {
                ForEach(Prefs.speedPresets, id: \.self) { r in
                    Button { player.setRate(r) } label: {
                        Text(Fmt.rate(r)).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(PillButtonStyle(active: abs(player.rate - r) < 0.001))
                }
            }

            if let book = player.book {
                let left = max(0, book.duration - player.position) / max(0.1, player.rate)
                Text("При этой скорости книга закончится через \(Fmt.long(left))")
                    .font(.footnote)
                    .foregroundStyle(Theme.textSecondary)
                    .multilineTextAlignment(.center)
            }
            Spacer(minLength: 0)
        }
        .padding(24)
        .background(AppBackground())
        #if os(iOS)
        .presentationDetents([.height(440), .large])
        #endif
    }

    private func stepButton(_ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .bold))
                .frame(width: 40, height: 40)
                .background(Theme.surfaceHigh, in: Circle())
        }
        .buttonStyle(TransportButtonStyle())
    }
}
