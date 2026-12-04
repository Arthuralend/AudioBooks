import SwiftUI

struct RootView: View {
    @Environment(Library.self) private var library
    @Environment(Player.self) private var player
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        GeometryReader { geo in
            let wide = geo.size.width >= 900
            HStack(spacing: 0) {
                NavigationStack {
                    LibraryView(isWide: wide)
                }
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    if !wide, player.book != nil {
                        MiniPlayerBar()
                            .padding(.horizontal, 10)
                            .padding(.bottom, 6)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }

                if wide, player.book != nil {
                    Rectangle().fill(Theme.hairline).frame(width: 1).ignoresSafeArea()
                    PlayerView(style: .sidebar)
                        .frame(width: min(440, max(360, geo.size.width * 0.34)))
                        .transition(.move(edge: .trailing))
                }
            }
            .animation(.spring(response: 0.45, dampingFraction: 0.85), value: player.book?.id)
            .onChange(of: wide) { _, _ in player.isExpanded = false }
            .sheet(isPresented: Binding(
                get: { player.isExpanded && !wide },
                set: { player.isExpanded = $0 }
            )) {
                PlayerView(style: .full)
                    .environment(library)
                    .environment(player)
                    #if os(macOS)
                    .frame(minWidth: 440, idealWidth: 480, minHeight: 680, idealHeight: 760)
                    #else
                    .presentationDragIndicator(.visible)
                    .presentationBackground(Theme.ink)
                    #endif
            }
        }
        .background(AppBackground())
        .overlay(alignment: .top) { ToastView() }
        #if os(macOS)
        .frame(minWidth: 720, minHeight: 540)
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
                    .foregroundStyle(Theme.cream)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(.ultraThinMaterial, in: Capsule())
                    .overlay(Capsule().strokeBorder(Theme.hairline))
                    .shadow(color: .black.opacity(0.35), radius: 12, y: 6)
                    .padding(.top, 8)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: player.toast)
    }
}
