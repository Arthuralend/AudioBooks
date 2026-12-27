import SwiftUI

@main
struct AudiobooksApp: App {
    @State private var library: Library
    @State private var player: Player
    @AppStorage(Prefs.appearance) private var appearance: AppearanceMode = .system

    init() {
        NavigationAppearance.apply()
        let library = Library()
        _library = State(initialValue: library)
        let player = Player(library: library)
        player.restoreLastSession() // сразу показываем книгу, на которой остановились
        _player = State(initialValue: player)
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(library)
                .environment(player)
                .preferredColorScheme(appearance.colorScheme)
                .tint(Theme.accent)
                .onOpenURL { url in library.importItems([url]) }
                .task {
                    await library.rescan()
                    player.syncWithLibrary()
                    player.restoreLastSession()
                }
        }
        #if os(macOS)
        .defaultSize(width: 1200, height: 780)
        .windowToolbarStyle(.unified)
        #endif
        .commands {
            AppCommands(library: library, player: player)
        }

        #if os(macOS)
        Settings {
            SettingsView()
                .environment(library)
                .environment(player)
                .preferredColorScheme(appearance.colorScheme)
                .tint(Theme.accent)
                .frame(width: 520, height: 560)
        }
        #endif
    }
}

/// Меню и горячие клавиши (macOS и iPad с клавиатурой).
struct AppCommands: Commands {
    let library: Library
    let player: Player

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("Импортировать аудиокниги…") {
                player.isLibraryOpen = true // окно выбора открывается из библиотеки
                Task {
                    try? await Task.sleep(nanoseconds: 500_000_000)
                    library.isImporterPresented = true
                }
            }
                .keyboardShortcut("o")
            #if os(macOS)
            Button("Показать папку библиотеки") { library.revealInFinder() }
                .keyboardShortcut("o", modifiers: [.command, .shift])
            #endif
            Button("Обновить библиотеку") { Task { await library.rescan() } }
                .keyboardShortcut("r")
        }

        CommandGroup(before: .toolbar) {
            Button(player.isLibraryOpen ? "Скрыть библиотеку" : "Показать библиотеку") {
                withAnimation(.snappy) { player.isLibraryOpen.toggle() }
            }
            .keyboardShortcut("l")
            .disabled(player.book == nil)
        }

        CommandMenu("Воспроизведение") {
            let noBook = player.book == nil
            Button(player.isPlaying ? "Пауза" : "Воспроизвести") { player.toggle() }
                .keyboardShortcut("p")
                .disabled(noBook)
            Divider()
            Button("Назад") { player.skipBackward() }
                .keyboardShortcut(.leftArrow)
                .disabled(noBook)
            Button("Вперёд") { player.skipForward() }
                .keyboardShortcut(.rightArrow)
                .disabled(noBook)
            Button("Предыдущая глава") { player.previousChapter() }
                .keyboardShortcut(.leftArrow, modifiers: [.command, .shift])
                .disabled(noBook)
            Button("Следующая глава") { player.nextChapter() }
                .keyboardShortcut(.rightArrow, modifiers: [.command, .shift])
                .disabled(noBook)
            Divider()
            Button("Быстрее") { player.setRate(player.rate + 0.05) }
                .keyboardShortcut("]")
                .disabled(noBook)
            Button("Медленнее") { player.setRate(player.rate - 0.05) }
                .keyboardShortcut("[")
                .disabled(noBook)
            Button("Обычная скорость") { player.setRate(1) }
                .keyboardShortcut("0")
                .disabled(noBook)
            Divider()
            Button("Добавить закладку") { player.addBookmark() }
                .keyboardShortcut("b")
                .disabled(noBook)
            Menu("Таймер сна") {
                ForEach([5, 15, 30, 45, 60], id: \.self) { m in
                    Button("\(m) мин") { player.setSleepTimer(minutes: m) }
                }
                Button("До конца главы") { player.setSleepAtChapterEnd() }
                Divider()
                Button("Выключить") { player.cancelSleepTimer() }
            }
            .disabled(noBook)
        }
    }
}
