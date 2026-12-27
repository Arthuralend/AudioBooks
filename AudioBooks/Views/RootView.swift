import SwiftUI
import UniformTypeIdentifiers

struct RootView: View {
    @Environment(Library.self) private var library
    @Environment(Player.self) private var player
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        GeometryReader { geo in
            let wide = geo.size.width >= 780
            HStack(spacing: 0) {
                if player.book == nil {
                    // Ничего не выбрано — библиотека и есть главный экран.
                    NavigationStack { LibraryView(isWide: wide) }
                } else {
                    if wide, player.isLibraryOpen {
                        NavigationStack { LibraryView(isWide: true) }
                            .frame(width: min(520, max(350, geo.size.width * 0.42)))
                            .transition(.move(edge: .leading))
                        Rectangle().fill(Theme.hairline).frame(width: 1).ignoresSafeArea()
                    }
                    PlayerView(isWide: wide)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .onDrop(of: [.fileURL, .folder, .audio] + OggOpus.contentTypes, isTargeted: nil) { providers in
                            DropImporter.handle(providers, library: library)
                            return true
                        }
                }
            }
            .animation(.snappy(duration: 0.35), value: player.isLibraryOpen)
            .animation(.snappy(duration: 0.35), value: player.book == nil)
            .onChange(of: wide, initial: true) { _, isWide in
                player.isWide = isWide
                player.isLibraryOpen = isWide
                #if DEBUG
                // Для снимков экрана в CI: -demoLibraryOpen YES
                if UserDefaults.standard.bool(forKey: "demoLibraryOpen") { player.isLibraryOpen = true }
                #endif
            }
            .sheet(isPresented: Binding(
                get: { player.isLibraryOpen && !wide && player.book != nil },
                set: { player.isLibraryOpen = $0 }
            )) {
                NavigationStack { LibraryView(isWide: false) }
                    .safeAreaInset(edge: .bottom, spacing: 0) {
                        MiniPlayerBar()
                            .padding(.horizontal, 10)
                            .padding(.bottom, 6)
                    }
                    .environment(library)
                    .environment(player)
                    .presentationDragIndicator(.visible)
                    .presentationBackground(Theme.background)
            }
        }
        .background(AppBackground())
        .overlay(alignment: .top) { ToastView() }
        #if os(macOS)
        .frame(minWidth: 800, minHeight: 600)
        #endif
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active:
                Task {
                    await library.rescan()
                    player.syncWithLibrary()
                }
            case .background, .inactive:
                player.saveProgress()
            @unknown default:
                break
            }
        }
        .alert("Ошибка", isPresented: Binding(
            get: { library.lastError != nil },
            set: { if !$0 { library.lastError = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(library.lastError ?? "")
        }
    }
}

struct ToastView: View {
    @Environment(Player.self) private var player

    var body: some View {
        Group {
            if let text = player.toast {
                Label(text, systemImage: "checkmark.circle.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.text)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(.ultraThinMaterial, in: Capsule())
                    .overlay(Capsule().strokeBorder(Theme.hairline))
                    .shadow(color: Theme.shadow, radius: 10, y: 4)
                    .padding(.top, 8)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: player.toast)
    }
}
