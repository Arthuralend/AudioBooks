import SwiftUI
import AVKit

// MARK: - Covers

/// Картинка обложки (заполняет доступное место).
struct ArtworkImage: View {
    let book: Book
    @Environment(Library.self) private var library
    @State private var image: CGImage?

    var body: some View {
        ZStack {
            if let image {
                Image(decorative: image, scale: 1)
                    .resizable()
                    .scaledToFill()
            } else {
                PlaceholderArtwork(book: book)
            }
        }
        .task(id: book.coverFile) {
            image = await CoverCache.shared.image(named: book.coverFile, in: library.coversURL)
        }
    }
}

/// Квадратная обложка со скруглением.
struct CoverView: View {
    let book: Book
    var cornerRadius: CGFloat = 14

    var body: some View {
        Color.clear
            .aspectRatio(1, contentMode: .fit)
            .overlay { ArtworkImage(book: book) }
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.10), lineWidth: 0.75)
            }
    }
}

/// Обложка-заглушка: «книжный переплёт» с волной, как на иконке.
struct PlaceholderArtwork: View {
    let book: Book

    private static let palettes: [[Color]] = [
        [Color(red: 0.55, green: 0.09, blue: 0.07), Color(red: 0.20, green: 0.03, blue: 0.03)],
        [Color(red: 0.30, green: 0.24, blue: 0.18), Color(red: 0.10, green: 0.08, blue: 0.07)],
        [Color(red: 0.16, green: 0.20, blue: 0.27), Color(red: 0.06, green: 0.07, blue: 0.10)],
        [Color(red: 0.22, green: 0.26, blue: 0.19), Color(red: 0.07, green: 0.09, blue: 0.06)],
        [Color(red: 0.36, green: 0.16, blue: 0.24), Color(red: 0.11, green: 0.05, blue: 0.08)],
    ]

    var body: some View {
        let colors = Self.palettes[book.seed % Self.palettes.count]
        GeometryReader { geo in
            let w = geo.size.width
            ZStack(alignment: .topLeading) {
                LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
                // корешок
                Rectangle()
                    .fill(Color.black.opacity(0.25))
                    .frame(width: w * 0.06)
                Rectangle()
                    .fill(Theme.cream.opacity(0.18))
                    .frame(width: 1)
                    .offset(x: w * 0.06)
                VStack(alignment: .leading, spacing: w * 0.03) {
                    WaveGlyph(bars: 7)
                        .fill(Theme.cream.opacity(0.9))
                        .frame(width: w * 0.32, height: w * 0.16)
                    Spacer(minLength: 0)
                    Text(book.title)
                        .font(.system(size: max(9, w * 0.105), weight: .bold, design: .serif))
                        .foregroundStyle(Theme.cream)
                        .lineLimit(4)
                        .minimumScaleFactor(0.5)
                    Text(book.displayAuthor)
                        .font(.system(size: max(7, w * 0.065), weight: .medium))
                        .foregroundStyle(Theme.cream.opacity(0.65))
                        .lineLimit(1)
                }
                .padding(.leading, w * 0.14)
                .padding([.top, .bottom, .trailing], w * 0.09)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
    }
}

/// Пиктограмма звуковой волны (как на книге в иконке).
struct WaveGlyph: Shape {
    var bars: Int = 7
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let heights: [CGFloat] = [0.3, 0.6, 0.85, 1.0, 0.85, 0.6, 0.3, 0.5, 0.75]
        let count = max(1, bars)
        let slot = rect.width / CGFloat(count)
        let barW = slot * 0.55
        for i in 0..<count {
            let h = rect.height * heights[i % heights.count]
            let x = rect.minX + CGFloat(i) * slot + (slot - barW) / 2
            p.addRoundedRect(in: CGRect(x: x, y: rect.midY - h / 2, width: barW, height: h),
                             cornerSize: CGSize(width: barW / 2, height: barW / 2))
        }
        return p
    }
}

// MARK: - Progress

/// Тонкая полоска прогресса.
struct ProgressLine: View {
    var value: Double
    var height: CGFloat = 4
    var track: Color = Color.white.opacity(0.14)

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(track)
                Capsule()
                    .fill(Theme.redGradient)
                    .frame(width: max(value > 0 ? height : 0, geo.size.width * min(1, max(0, value))))
            }
        }
        .frame(height: height)
    }
}

/// Скраббер в виде звуковой волны: прослушанная часть — красная.
struct WaveformScrubber: View {
    let value: Double
    let seed: Int
    var onChanging: (Double?) -> Void = { _ in }
    var onCommit: (Double) -> Void

    @State private var dragValue: Double?

    var body: some View {
        GeometryReader { geo in
            let shown = dragValue ?? value
            Canvas { ctx, size in
                let barW: CGFloat = 3
                let gap: CGFloat = 2.5
                let count = max(1, Int((size.width + gap) / (barW + gap)))
                let total = CGFloat(count) * (barW + gap) - gap
                let startX = (size.width - total) / 2
                for i in 0..<count {
                    let x = startX + CGFloat(i) * (barW + gap)
                    let h = max(4, size.height * amplitude(i, count: count))
                    let rect = CGRect(x: x, y: (size.height - h) / 2, width: barW, height: h)
                    let played = Double((x + barW / 2) / size.width) <= shown
                    let color = played ? Theme.red : Theme.cream.opacity(0.22)
                    ctx.fill(Path(roundedRect: rect, cornerRadius: barW / 2), with: .color(color))
                }
                // бегунок
                let px = CGFloat(shown) * size.width
                let knob = CGRect(x: px - 1.5, y: 0, width: 3, height: size.height)
                ctx.fill(Path(roundedRect: knob, cornerRadius: 1.5), with: .color(Theme.cream))
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { g in
                        let v = min(1, max(0, Double(g.location.x / max(1, geo.size.width))))
                        dragValue = v
                        onChanging(v)
                    }
                    .onEnded { g in
                        let v = min(1, max(0, Double(g.location.x / max(1, geo.size.width))))
                        dragValue = nil
                        onChanging(nil)
                        onCommit(v)
                    }
            )
            .scaleEffect(y: dragValue == nil ? 1 : 1.15)
            .animation(.spring(response: 0.3, dampingFraction: 0.7), value: dragValue == nil)
        }
        .frame(height: 46)
        .accessibilityElement()
        .accessibilityLabel("Позиция воспроизведения")
        .accessibilityValue("\(Int(value * 100)) процентов")
    }

    /// Детерминированная «волна» для конкретной книги.
    private func amplitude(_ i: Int, count: Int) -> CGFloat {
        var x = UInt64(truncatingIfNeeded: seed &* 31 &+ i &* 7919)
        x ^= x << 13; x ^= x >> 7; x ^= x << 17
        let noise = CGFloat(x % 1000) / 1000
        let t = CGFloat(i) / CGFloat(max(1, count))
        let envelope = 0.55 + 0.45 * sin(t * .pi * 3 + CGFloat(seed % 7))
        return min(1, 0.22 + 0.78 * (0.5 * noise + 0.5 * envelope * noise + 0.15))
    }
}

/// Маленький анимированный индикатор «сейчас играет».
struct NowPlayingBadge: View {
    var isPlaying: Bool
    var body: some View {
        Image(systemName: "waveform")
            .font(.caption.weight(.bold))
            .foregroundStyle(Theme.cream)
            .symbolEffect(.variableColor.iterative, isActive: isPlaying)
            .padding(7)
            .background(Theme.red, in: Circle())
            .shadow(color: .black.opacity(0.4), radius: 4, y: 2)
    }
}

// MARK: - AirPlay

#if os(iOS)
struct RoutePicker: UIViewRepresentable {
    func makeUIView(context: Context) -> AVRoutePickerView {
        let view = AVRoutePickerView()
        view.tintColor = UIColor(Theme.cream)
        view.activeTintColor = UIColor(Theme.red)
        view.prioritizesVideoDevices = false
        return view
    }
    func updateUIView(_ uiView: AVRoutePickerView, context: Context) {}
}
#else
struct RoutePicker: NSViewRepresentable {
    var player: AVPlayer?
    func makeNSView(context: Context) -> AVRoutePickerView {
        let view = AVRoutePickerView()
        view.isRoutePickerButtonBordered = false
        view.setRoutePickerButtonColor(NSColor(Theme.cream), for: .normal)
        view.setRoutePickerButtonColor(NSColor(Theme.red), for: .active)
        view.player = player
        return view
    }
    func updateNSView(_ nsView: AVRoutePickerView, context: Context) {
        nsView.player = player
    }
}
#endif
