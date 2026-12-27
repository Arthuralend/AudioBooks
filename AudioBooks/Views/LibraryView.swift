import SwiftUI
import UniformTypeIdentifiers

enum LibrarySort: String, CaseIterable, Identifiable {
    case recent, title, author, added, progress
    var id: Self { self }
    var title: String {
        switch self {
        case .recent: "Недавние"
        case .title: "Название"
        case .author: "Автор"
        case .added: "Дата добавления"
        case .progress: "Прогресс"
        }
    }
}

enum LibraryFilter: String, CaseIterable, Identifiable {
    case all, listening, new, finished
    var id: Self { self }
    var title: String {
        switch self {
        case .all: "Все"
        case .listening: "Слушаю"
        case .new: "Новые"
        case .finished: "Прослушано"
        }
    }
    func matches(_ status: BookStatus) -> Bool {
        switch self {
        case .all: true
        case .listening: status == .listening
        case .new: status == .new
        case .finished: status == .finished
        }
    }
}

enum LibraryLayout: String {
    case grid, list
}

struct LibraryView: View {
    var isWide: Bool

    @Environment(Library.self) private var library
    @Environment(Player.self) private var player
    @AppStorage(Prefs.libraryLayout) private var layout: LibraryLayout = .grid
    @AppStorage(Prefs.librarySort) private var sort: LibrarySort = .recent
    @State private var filter: LibraryFilter = .all
    @State private var search = ""
    @State private var showSettings = false
    @State private var bookToDelete: Book?
    @State private var isDropTargeted = false
    @State private var width: CGFloat = 0

    var body: some View {
        @Bindable var library = library

        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                if library.books.isEmpty {
                    EmptyLibraryView()
                        .padding(.top, 40)
                } else {
                    if player.book == nil, search.isEmpty, filter == .all, let book = library.recentBook {
                        ContinueListeningCard(book: book)
                    }
                    FilterBar(filter: $filter)
                    if visibleBooks.isEmpty {
                        ContentUnavailableView.search(text: search)
                            .padding(.top, 30)
                    } else if layout == .grid {
                        ForEach(groups, id: \.title) { group in
                            if let title = group.title {
                                Text(title)
                                    .font(Theme.serif(.title3, weight: .semibold))
                                    .foregroundStyle(Theme.text)
                                    .padding(.top, 6)
                            }
                            if width > 0 {
                                BookShelf(books: group.books, width: width, onDelete: { bookToDelete = $0 })
                            }
                        }
                    } else {
                        LazyVStack(spacing: 10) {
                            ForEach(visibleBooks) { book in
                                BookListRow(book: book, onDelete: { bookToDelete = book })
                            }
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .padding(.horizontal, 22)
            .padding(.top, 8)
            .padding(.bottom, 24)
            .animation(.snappy, value: filter)
            .animation(.snappy, value: layout)
        }
        .scrollDismissesKeyboard(.immediately)
        .background(AppBackground())
        .navigationTitle("Аудиокниги")
        .searchable(text: $search, placement: Self.searchPlacement, prompt: "Название или автор")
        .toolbar { toolbarContent }
        .refreshable { await library.rescan() }
        .overlay(alignment: .bottom) { statusBanner }
        .overlay {
            if isDropTargeted {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .strokeBorder(Theme.accent, style: StrokeStyle(lineWidth: 3, dash: [10, 8]))
                    .background(Theme.accent.opacity(0.08), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                    .overlay {
                        Label("Отпустите, чтобы добавить", systemImage: "square.and.arrow.down")
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(Theme.text)
                    }
                    .padding(12)
                    .allowsHitTesting(false)
            }
        }
        .onDrop(of: [.fileURL, .folder, .audio] + OggOpus.contentTypes, isTargeted: $isDropTargeted) { providers in
            DropImporter.handle(providers, library: library)
            return true
        }
        .fileImporter(
            isPresented: $library.isImporterPresented,
            allowedContentTypes: [.folder, .audio] + OggOpus.contentTypes,
            allowsMultipleSelection: true
        ) { result in
            if case .success(let urls) = result { library.importItems(urls) }
        }
        .sheet(isPresented: $showSettings) {
            NavigationStack { SettingsView() }
                .environment(library)
                .environment(player)
                .presentationBackground(Theme.background)
        }
        .confirmationDialog(
            "Удалить «\(bookToDelete?.title ?? "")»?",
            isPresented: Binding(get: { bookToDelete != nil }, set: { if !$0 { bookToDelete = nil } }),
            titleVisibility: .visible
        ) {
            Button("Удалить файлы книги", role: .destructive) {
                if let book = bookToDelete {
                    if player.book?.id == book.id { player.close() }
                    library.delete(book)
                }
                bookToDelete = nil
            }
            Button("Отмена", role: .cancel) { bookToDelete = nil }
        } message: {
            Text("Файлы будут удалены с устройства вместе с прогрессом и закладками.")
        }
    }

    /// На iOS поиск вверху: внизу его закрывал бы мини-плеер.
    private static var searchPlacement: SearchFieldPlacement {
        #if os(iOS)
        .navigationBarDrawer(displayMode: .always)
        #else
        .automatic
        #endif
    }

    // MARK: - Data

    private var visibleBooks: [Book] {
        var list = library.books
        if !search.isEmpty {
            list = list.filter {
                $0.title.localizedCaseInsensitiveContains(search)
                    || $0.displayAuthor.localizedCaseInsensitiveContains(search)
            }
        }
        list = list.filter { filter.matches(library.status(for: $0)) }
        switch sort {
        case .recent:
            list.sort {
                (library.progress(for: $0.id).lastPlayed ?? $0.addedAt) > (library.progress(for: $1.id).lastPlayed ?? $1.addedAt)
            }
        case .title:
            list.sort { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        case .author:
            list.sort {
                let a = $0.displayAuthor.localizedStandardCompare($1.displayAuthor)
                return a == .orderedSame ? $0.title.localizedStandardCompare($1.title) == .orderedAscending : a == .orderedAscending
            }
        case .added:
            list.sort { $0.addedAt > $1.addedAt }
        case .progress:
            list.sort { library.fraction(for: $0) > library.fraction(for: $1) }
        }
        return list
    }

    /// При сортировке по автору — отдельная полка для каждого автора.
    private var groups: [(title: String?, books: [Book])] {
        let books = visibleBooks
        guard sort == .author else { return [(nil, books)] }
        var result: [(title: String?, books: [Book])] = []
        for book in books {
            if result.last?.title == book.displayAuthor {
                result[result.count - 1].books.append(book)
            } else {
                result.append((book.displayAuthor, [book]))
            }
        }
        return result
    }

    // MARK: - Toolbar

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        if !isWide, player.book != nil {
            ToolbarItem(placement: .cancellationAction) {
                Button { player.isLibraryOpen = false } label: {
                    Label("Свернуть", systemImage: "chevron.down")
                }
            }
        }
        ToolbarItemGroup(placement: .primaryAction) {
            Menu {
                Picker("Вид", selection: $layout) {
                    Label("Полки", systemImage: "books.vertical").tag(LibraryLayout.grid)
                    Label("Список", systemImage: "list.bullet").tag(LibraryLayout.list)
                }
                .pickerStyle(.inline)
                Picker("Сортировка", selection: $sort) {
                    ForEach(LibrarySort.allCases) { s in
                        Text(s.title).tag(s)
                    }
                }
                .pickerStyle(.inline)
                Divider()
                Button {
                    Task { await library.rescan() }
                } label: {
                    Label("Обновить библиотеку", systemImage: "arrow.clockwise")
                }
                #if os(macOS)
                Button {
                    library.revealInFinder()
                } label: {
                    Label("Показать папку в Finder", systemImage: "folder")
                }
                #endif
            } label: {
                Label("Вид", systemImage: "line.3.horizontal.decrease.circle")
            }

            Button {
                library.isImporterPresented = true
            } label: {
                Label("Добавить", systemImage: "plus")
            }
            .help("Импортировать папки или файлы")

            #if os(iOS)
            Button {
                showSettings = true
            } label: {
                Label("Настройки", systemImage: "gearshape")
            }
            #else
            SettingsLink {
                Label("Настройки", systemImage: "gearshape")
            }
            #endif
        }
    }

    @ViewBuilder
    private var statusBanner: some View {
        if let message = library.importMessage ?? (library.isScanning && library.books.isEmpty ? "Поиск книг…" : nil) {
            HStack(spacing: 10) {
                ProgressView().controlSize(.small).tint(Theme.text)
                Text(message).font(.subheadline.weight(.medium)).foregroundStyle(Theme.text)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(.ultraThinMaterial, in: Capsule())
            .padding(.bottom, 16)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }
}

// MARK: - Filter bar

struct FilterBar: View {
    @Binding var filter: LibraryFilter
    @Environment(Library.self) private var library
    @Namespace private var ns

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(LibraryFilter.allCases) { f in
                    let count = library.books.filter { f.matches(library.status(for: $0)) }.count
                    Button {
                        filter = f
                    } label: {
                        HStack(spacing: 6) {
                            Text(f.title)
                            Text("\(count)")
                                .font(.caption.weight(.bold))
                                .opacity(0.6)
                        }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(filter == f ? Theme.background : Theme.text)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background {
                            if filter == f {
                                Capsule().fill(Theme.text).matchedGeometryEffect(id: "chip", in: ns)
                            } else {
                                Capsule().fill(Theme.surfaceHigh)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .scrollClipDisabled()
    }
}

// MARK: - Empty state

struct EmptyLibraryView: View {
    @Environment(Library.self) private var library

    var body: some View {
        VStack(spacing: 18) {
            ZStack {
                Circle().fill(Theme.accent.opacity(0.12)).frame(width: 150, height: 150)
                Image(systemName: "headphones")
                    .font(.system(size: 64, weight: .light))
                    .foregroundStyle(Theme.text)
                WaveGlyph(bars: 5)
                    .fill(Theme.accent)
                    .frame(width: 44, height: 22)
                    .offset(y: 10)
            }
            Text("Добавьте первую книгу")
                .font(Theme.serif(.title, weight: .medium))
                .multilineTextAlignment(.center)
                .foregroundStyle(Theme.text)
            Text(instructions)
                .font(.callout)
                .multilineTextAlignment(.center)
                .foregroundStyle(Theme.textSecondary)
                .frame(maxWidth: 460)
            Button {
                library.isImporterPresented = true
            } label: {
                Label("Импортировать папки", systemImage: "folder.badge.plus")
                    .font(.headline)
                    .padding(.horizontal, 22)
                    .padding(.vertical, 12)
                    .background(Theme.accent, in: Capsule())
                    .foregroundStyle(Theme.onAccent)
            }
            .buttonStyle(.plain)
            #if os(macOS)
            Button("Открыть папку библиотеки в Finder") { library.revealInFinder() }
                .buttonStyle(.link)
                .foregroundStyle(Theme.textSecondary)
            #endif
        }
        .frame(maxWidth: .infinity)
        .padding(24)
    }

    private var instructions: String {
        #if os(iOS)
        "Каждая папка с аудиофайлами станет книгой, файлы — главами. Импортируйте папки кнопкой ниже, перетащите их сюда или скопируйте в «Файлы» › На iPhone › Audiobooks (или через Finder при подключении к Mac)."
        #else
        "Каждая папка с аудиофайлами станет книгой, файлы — главами. Перетащите папки в это окно, импортируйте их кнопкой ниже или скопируйте прямо в папку библиотеки."
        #endif
    }
}

// MARK: - Drag & drop

enum DropImporter {
    @MainActor
    static func handle(_ providers: [NSItemProvider], library: Library) {
        for provider in providers {
            if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                _ = provider.loadObject(ofClass: URL.self) { url, _ in
                    guard let url else { return }
                    runOnMain { library.importItems([url]) }
                }
            } else {
                // iPad: перетаскивание из «Файлов» — копируем во временную папку, пока файл доступен.
                let type = provider.hasItemConformingToTypeIdentifier(UTType.folder.identifier) ? UTType.folder
                    : (OggOpus.contentTypes.first { provider.hasItemConformingToTypeIdentifier($0.identifier) } ?? UTType.audio)
                provider.loadInPlaceFileRepresentation(forTypeIdentifier: type.identifier) { url, _, _ in
                    guard let url else { return }
                    let scoped = url.startAccessingSecurityScopedResource()
                    defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                    let tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
                    try? FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
                    let copy = tmpDir.appendingPathComponent(url.lastPathComponent)
                    guard (try? FileManager.default.copyItem(at: url, to: copy)) != nil else { return }
                    runOnMain { library.importItems([copy]) }
                }
            }
        }
    }
}
