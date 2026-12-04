import SwiftUI

/// Компактный плеер внизу экрана (iPhone, узкое окно).
struct MiniPlayerBar: View {
    @Environment(Player.self) private var player
    @AppStorage(Prefs.skipBack) private var skipBack: Double = 15
    @AppStorage(Prefs.skipForward) private var skipForward: Double = 30

    var body: some View {
        if let book = player.book {
            HStack(spacing: 12) {
                CoverView(book: book, cornerRadius: 9)
                    .frame(width: 48, height: 48)
                    .shadow(color: .black.opacity(0.4), radius: 5, y: 2)

                VStack(alignment: .leading, spacing: 2) {
                    Text(book.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.cream)
                        .lineLimit(1)
                    Text(player.hasChapters ? (player.currentChapter?.title ?? "") : book.displayAuthor)
                        .font(.caption)
                        .foregroundStyle(Theme.creamDim)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)

                Button { player.skipBackward() } label: {
                    Image(systemName: "gobackward.\(Int(skipBack))")
                        .font(.system(size: 20, weight: .semibold))
                        .frame(width: 38, height: 38)
                }
                .buttonStyle(TransportButtonStyle())

                Button { player.toggle() } label: {
                    Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 18, weight: .bold))
                        .contentTransition(.symbolEffect(.replace))
                        .frame(width: 44, height: 44)
                        .background(Theme.redGradient, in: Circle())
                }
                .buttonStyle(TransportButtonStyle())

                Button { player.skipForward() } label: {
                    Image(systemName: "goforward.\(Int(skipForward))")
                        .font(.system(size: 20, weight: .semibold))
                        .frame(width: 38, height: 38)
                }
                .buttonStyle(TransportButtonStyle())
            }
            .padding(.leading, 8)
            .padding(.trailing, 10)
            .padding(.vertical, 8)
            .background {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(.ultraThinMaterial)
                    .overlay(
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .fill(Theme.surface.opacity(0.55))
                    )
            }
            .overlay(alignment: .bottom) {
                ProgressLine(value: player.bookFraction, height: 2.5, track: .clear)
                    .padding(.horizontal, 22)
                    .offset(y: -1)
            }
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Theme.hairline))
            .shadow(color: .black.opacity(0.45), radius: 18, y: 8)
            .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .onTapGesture { player.isExpanded = true }
            .gesture(
                DragGesture(minimumDistance: 20).onEnded { g in
                    if g.translation.height < -30 { player.isExpanded = true }
                }
            )
            .sensoryFeedback(.impact(weight: .light), trigger: player.isPlaying)
        }
    }
}
