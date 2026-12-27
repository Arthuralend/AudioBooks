import SwiftUI

struct SettingsView: View {
    @Environment(Library.self) private var library
    @Environment(Player.self) private var player
    @Environment(\.dismiss) private var dismiss

    @AppStorage(Prefs.skipBack) private var skipBack: Double = 15
    @AppStorage(Prefs.skipForward) private var skipForward: Double = 30
    @AppStorage(Prefs.smartRewind) private var smartRewind = true
    @AppStorage(Prefs.perBookSpeed) private var perBookSpeed = true
    @AppStorage(Prefs.chapterNowPlaying) private var chapterNowPlaying = true
    @AppStorage(Prefs.appearance) private var appearance: AppearanceMode = .system

    var body: some View {
        Form {
            Section {
                Picker("Тема", selection: $appearance) {
                    ForEach(AppearanceMode.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
            } header: {
                Label("Оформление", systemImage: "circle.lefthalf.filled")
            }

            Section {
                Picker("Назад", selection: $skipBack) {
                    ForEach(Prefs.skipOptions, id: \.self) { Text("\(Int($0)) сек").tag($0) }
                }
                Picker("Вперёд", selection: $skipForward) {
                    ForEach(Prefs.skipOptions, id: \.self) { Text("\(Int($0)) сек").tag($0) }
                }
            } header: {
                Label("Перемотка", systemImage: "gobackward")
            }

            Section {
                Toggle("Умная перемотка после паузы", isOn: $smartRewind)
                Toggle("Запоминать скорость для каждой книги", isOn: $perBookSpeed)
                Toggle("Глава на экране блокировки", isOn: $chapterNowPlaying)
            } header: {
                Label("Воспроизведение", systemImage: "play.circle")
            } footer: {
                Text("Умная перемотка откатывает на несколько секунд назад, если вы долго не слушали, — чтобы не потерять нить. На экране блокировки и в «Пункте управления» прогресс показывается по текущей главе.")
            }

            Section {
                LabeledContent("Книг", value: "\(library.books.count)")
                LabeledContent("Общая длительность", value: Fmt.long(library.books.reduce(0) { $0 + $1.duration }))
                Button {
                    dismiss()
                    Task { // ждём, пока закроются настройки
                        try? await Task.sleep(nanoseconds: 600_000_000)
                        library.isImporterPresented = true
                    }
                } label: {
                    Label("Импортировать папки или файлы", systemImage: "folder.badge.plus")
                }
                Button {
                    Task { await library.rescan() }
                } label: {
                    HStack {
                        Label("Обновить библиотеку", systemImage: "arrow.clockwise")
                        if library.isScanning {
                            Spacer()
                            ProgressView().controlSize(.small)
                        }
                    }
                }
                #if os(macOS)
                Button {
                    library.revealInFinder()
                } label: {
                    Label("Открыть папку библиотеки в Finder", systemImage: "folder")
                }
                #endif
            } header: {
                Label("Библиотека", systemImage: "books.vertical")
            } footer: {
                Text(libraryFooter)
            }

            Section {
                LabeledContent("Версия", value: appVersion)
                LabeledContent("Форматы", value: "MP3, M4B, M4A, AAC, FLAC, Opus, WAV, AIFF")
            } header: {
                Label("О программе", systemImage: "info.circle")
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .background(AppBackground())
        .navigationTitle("Настройки")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Готово") { dismiss() }
            }
        }
        #endif
        .onChange(of: skipBack) { _, _ in player.updateRemoteSkipIntervals() }
        .onChange(of: skipForward) { _, _ in player.updateRemoteSkipIntervals() }
        .onChange(of: chapterNowPlaying) { _, _ in player.updateNowPlaying() }
    }

    private var libraryFooter: String {
        #if os(iOS)
        "Папка библиотеки доступна в приложении «Файлы» › На iPhone › Audiobooks, а также в Finder на Mac при подключении iPhone (раздел «Файлы»). Каждая папка — книга, файлы внутри — главы."
        #else
        "Папки, скопированные в папку библиотеки, появляются автоматически. Каждая папка — книга, файлы внутри — главы."
        #endif
    }

    private var appVersion: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let b = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(v) (\(b))"
    }
}
