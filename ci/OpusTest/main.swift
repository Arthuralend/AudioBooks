// Проверка переупаковки Ogg Opus → CAF на реальном декодере Apple (запускается в CI).
// Использование: opustest <input.opus> <output.caf> <ожидаемая длительность, сек>
import AVFoundation

let args = CommandLine.arguments
let src = URL(fileURLWithPath: args[1])
let dst = URL(fileURLWithPath: args[2])
let expected = Double(args[3])!

func check(_ ok: Bool, _ message: String) {
    print((ok ? "✅ " : "❌ ") + message)
    if !ok { exit(1) }
}

let native = AVURLAsset(url: src)
print("ℹ️ AVFoundation открывает .opus напрямую: \((try? await native.load(.isPlayable)) ?? false)")

let start = Date()
let tags = try OggOpus.remux(src, to: dst)
print("ℹ️ переупаковка за \(String(format: "%.3f", Date().timeIntervalSince(start))) с; теги: \(tags.title ?? "-") / \(tags.artist ?? "-")")

let asset = AVURLAsset(url: dst)
let duration = try await asset.load(.duration).seconds
check(abs(duration - expected) < 0.1, "длительность \(duration) ≈ \(expected)")
check(try await asset.load(.isPlayable), "CAF воспроизводим")

let track = try await asset.loadTracks(withMediaType: .audio).first!
let reader = try AVAssetReader(asset: asset)
let output = AVAssetReaderTrackOutput(track: track, outputSettings: [AVFormatIDKey: kAudioFormatLinearPCM])
reader.add(output)
reader.startReading()
var frames = 0
while let buffer = output.copyNextSampleBuffer() { frames += CMSampleBufferGetNumSamples(buffer) }
check(reader.status == .completed, "декодирование завершено (status \(reader.status.rawValue), \(reader.error?.localizedDescription ?? "ok"))")
let rate = try await track.load(.formatDescriptions).first.flatMap { CMAudioFormatDescriptionGetStreamBasicDescription($0)?.pointee.mSampleRate } ?? 48000
check(abs(Double(frames) / rate - expected) < 0.1, "декодировано \(frames) сэмплов ≈ \(expected) с")

let item = AVPlayerItem(asset: asset)
let player = AVPlayer(playerItem: item)
for _ in 0..<100 where item.status == .unknown { try await Task.sleep(nanoseconds: 100_000_000) }
check(item.status == .readyToPlay, "AVPlayerItem готов к воспроизведению (\(item.error?.localizedDescription ?? "ok"))")
_ = player
