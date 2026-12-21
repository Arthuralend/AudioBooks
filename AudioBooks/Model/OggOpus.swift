import Foundation
import AudioToolbox
import UniformTypeIdentifiers

/// Поддержка Ogg Opus (.opus / .ogg / .oga).
///
/// AVFoundation не открывает контейнер Ogg, но умеет декодировать сам кодек Opus.
/// Поэтому пакеты Opus перекладываются из Ogg в контейнер CAF — без перекодирования
/// (быстро и без потери качества). Получившийся .caf играет обычный AVPlayer.
nonisolated enum OggOpus {
    static let extensions: Set<String> = ["opus", "ogg", "oga"]
    static let contentTypes: [UTType] = ["opus", "ogg", "oga"].compactMap { UTType(filenameExtension: $0) }

    nonisolated struct Tags: Sendable {
        var title: String?
        var artist: String?
        var album: String?
        var picture: Data?
    }

    nonisolated enum RemuxError: Error {
        case notOgg, notOpus, unsupportedChannels(Int), noAudio, audioFile(OSStatus)
    }

    // MARK: - Public

    /// Читает только заголовки (OpusHead/OpusTags) — быстро, без чтения всего файла.
    static func readTags(_ url: URL) -> Tags? {
        guard let data = try? Data(contentsOf: url, options: .alwaysMapped) else { return nil }
        var tags: Tags?
        var index = 0
        try? forEachPacket(in: data) { packet, _ in
            defer { index += 1 }
            if index == 0 {
                guard packet.starts(with: Array("OpusHead".utf8)) else { throw RemuxError.notOpus }
                return true
            }
            if packet.starts(with: Array("OpusTags".utf8)) { tags = parseTags(packet) }
            return false
        }
        return tags
    }

    /// Перекладывает Ogg Opus в CAF. Возвращает теги из файла.
    @discardableResult
    static func remux(_ source: URL, to destination: URL) throws -> Tags {
        let data = try Data(contentsOf: source, options: .alwaysMapped)

        // Проход 1: заголовок, теги, размеры пакетов, последний granule.
        var head: (channels: Int, preSkip: Int)?
        var tags = Tags()
        var frameCounts: [UInt32] = []
        var lastGranule: Int64 = -1
        var index = 0
        try forEachPacket(in: data) { packet, granule in
            defer { index += 1 }
            if granule >= 0 { lastGranule = granule }
            if index == 0 {
                head = try parseHead(packet)
            } else if index == 1, packet.starts(with: Array("OpusTags".utf8)) {
                tags = parseTags(packet)
            } else if !packet.isEmpty {
                frameCounts.append(samplesInPacket(packet))
            }
            return true
        }
        guard let head else { throw RemuxError.notOpus }
        guard !frameCounts.isEmpty else { throw RemuxError.noAudio }

        let totalFrames = frameCounts.reduce(Int64(0)) { $0 + Int64($1) }
        let fixed = Set(frameCounts).count == 1 ? frameCounts[0] : 0
        let validFrames = lastGranule > 0
            ? max(0, min(totalFrames - Int64(head.preSkip), lastGranule - Int64(head.preSkip)))
            : totalFrames - Int64(head.preSkip)

        // Создаём CAF
        var asbd = AudioStreamBasicDescription(
            mSampleRate: 48_000,
            mFormatID: kAudioFormatOpus,
            mFormatFlags: 0,
            mBytesPerPacket: 0,
            mFramesPerPacket: fixed,
            mBytesPerFrame: 0,
            mChannelsPerFrame: UInt32(head.channels),
            mBitsPerChannel: 0,
            mReserved: 0
        )
        try? FileManager.default.removeItem(at: destination)
        let tmp = destination.appendingPathExtension("part")
        var fileID: AudioFileID?
        var status = AudioFileCreateWithURL(tmp as CFURL, kAudioFileCAFType, &asbd, .eraseFile, &fileID)
        guard status == noErr, let file = fileID else { throw RemuxError.audioFile(status) }

        // Проход 2: пишем пакеты пачками.
        var buffer = Data()
        var descriptions: [AudioStreamPacketDescription] = []
        var packetIndex: Int64 = 0
        var audioIndex = 0
        var writeError: OSStatus = noErr

        func flush() {
            guard !descriptions.isEmpty, writeError == noErr else { return }
            var count = UInt32(descriptions.count)
            let s = buffer.withUnsafeBytes { raw in
                descriptions.withUnsafeBufferPointer { descs in
                    AudioFileWritePackets(file, false, UInt32(buffer.count), descs.baseAddress, packetIndex, &count, raw.baseAddress!)
                }
            }
            if s != noErr { writeError = s }
            packetIndex += Int64(count)
            buffer.removeAll(keepingCapacity: true)
            descriptions.removeAll(keepingCapacity: true)
        }

        index = 0
        try forEachPacket(in: data) { packet, _ in
            defer { index += 1 }
            guard index >= 2 || (index == 1 && !packet.starts(with: Array("OpusTags".utf8))),
                  index >= 1, !packet.isEmpty else { return true }
            let frames = frameCounts[audioIndex]
            audioIndex += 1
            descriptions.append(AudioStreamPacketDescription(
                mStartOffset: Int64(buffer.count),
                mVariableFramesInPacket: fixed == 0 ? frames : 0,
                mDataByteSize: UInt32(packet.count)
            ))
            buffer.append(packet)
            if descriptions.count >= 2048 { flush() }
            return true
        }
        flush()

        // Учитываем pre-skip и «хвост», чтобы длительность была точной.
        var table = AudioFilePacketTableInfo(
            mNumberValidFrames: validFrames,
            mPrimingFrames: Int32(head.preSkip),
            mRemainderFrames: Int32(max(0, totalFrames - Int64(head.preSkip) - validFrames))
        )
        AudioFileSetProperty(file, kAudioFilePropertyPacketTableInfo,
                             UInt32(MemoryLayout<AudioFilePacketTableInfo>.size), &table)
        status = AudioFileClose(file)
        guard writeError == noErr else { throw RemuxError.audioFile(writeError) }
        guard status == noErr else { throw RemuxError.audioFile(status) }

        try FileManager.default.moveItem(at: tmp, to: destination)
        return tags
    }

    // MARK: - Ogg

    /// Перебирает пакеты первого логического потока. `body` возвращает false, чтобы остановиться.
    static func forEachPacket(in data: Data, _ body: (Data, Int64) throws -> Bool) throws {
        try data.withUnsafeBytes { (raw: UnsafeRawBufferPointer) in
            let bytes = raw.bindMemory(to: UInt8.self)
            let n = bytes.count
            var pos = 0
            var serial: UInt32?
            var pending = Data()

            func u32(_ at: Int) -> UInt32 {
                UInt32(bytes[at]) | UInt32(bytes[at + 1]) << 8 | UInt32(bytes[at + 2]) << 16 | UInt32(bytes[at + 3]) << 24
            }

            guard n >= 4, bytes[0] == 0x4F, bytes[1] == 0x67, bytes[2] == 0x67, bytes[3] == 0x53 else {
                throw RemuxError.notOgg
            }

            while pos + 27 <= n {
                // Ищем "OggS"
                guard bytes[pos] == 0x4F, bytes[pos + 1] == 0x67, bytes[pos + 2] == 0x67, bytes[pos + 3] == 0x53 else {
                    pos += 1
                    continue
                }
                let granuleLow = UInt64(u32(pos + 6)), granuleHigh = UInt64(u32(pos + 10))
                let granule = Int64(bitPattern: granuleLow | granuleHigh << 32)
                let pageSerial = u32(pos + 14)
                let segments = Int(bytes[pos + 26])
                let lacingStart = pos + 27
                guard lacingStart + segments <= n else { break }
                var dataPos = lacingStart + segments
                var pageSize = 0
                for i in 0..<segments { pageSize += Int(bytes[lacingStart + i]) }
                guard dataPos + pageSize <= n else { break }

                if serial == nil { serial = pageSerial }
                if pageSerial == serial {
                    // Номер последнего завершённого в этой странице пакета получает granule.
                    var lastCompleteIndex = -1
                    for i in 0..<segments where bytes[lacingStart + i] < 255 { lastCompleteIndex = i }
                    for i in 0..<segments {
                        let len = Int(bytes[lacingStart + i])
                        if len > 0 {
                            pending.append(UnsafeBufferPointer(rebasing: bytes[dataPos..<(dataPos + len)]))
                        }
                        dataPos += len
                        if len < 255 {
                            let packet = pending
                            pending = Data()
                            if try !body(packet, i == lastCompleteIndex ? granule : -1) { return }
                        }
                    }
                }
                pos = lacingStart + segments + pageSize
            }
        }
    }

    // MARK: - Opus headers

    private static func parseHead(_ p: Data) throws -> (channels: Int, preSkip: Int) {
        let b = [UInt8](p)
        guard b.count >= 19, b.starts(with: Array("OpusHead".utf8)) else { throw RemuxError.notOpus }
        let channels = Int(b[9])
        let preSkip = Int(b[10]) | Int(b[11]) << 8
        let mapping = b[18]
        guard channels >= 1, channels <= 2, mapping == 0 else { throw RemuxError.unsupportedChannels(channels) }
        return (channels, preSkip)
    }

    private static func parseTags(_ p: Data) -> Tags {
        let b = [UInt8](p)
        var tags = Tags()
        var pos = 8
        func u32() -> Int? {
            guard pos + 4 <= b.count else { return nil }
            defer { pos += 4 }
            return Int(b[pos]) | Int(b[pos + 1]) << 8 | Int(b[pos + 2]) << 16 | Int(b[pos + 3]) << 24
        }
        guard let vendorLen = u32(), pos + vendorLen <= b.count else { return tags }
        pos += vendorLen
        guard let count = u32() else { return tags }
        for _ in 0..<min(count, 10_000) {
            guard let len = u32(), len >= 0, pos + len <= b.count else { break }
            let comment = String(decoding: b[pos..<(pos + len)], as: UTF8.self)
            pos += len
            guard let eq = comment.firstIndex(of: "=") else { continue }
            let key = comment[..<eq].uppercased()
            let value = String(comment[comment.index(after: eq)...]).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !value.isEmpty else { continue }
            switch key {
            case "TITLE": tags.title = tags.title ?? value
            case "ARTIST", "AUTHOR": tags.artist = tags.artist ?? value
            case "ALBUM": tags.album = tags.album ?? value
            case "METADATA_BLOCK_PICTURE":
                if tags.picture == nil { tags.picture = parsePicture(value) }
            default: break
            }
        }
        return tags
    }

    /// FLAC picture block в base64.
    private static func parsePicture(_ base64: String) -> Data? {
        guard let d = Data(base64Encoded: base64, options: .ignoreUnknownCharacters) else { return nil }
        let b = [UInt8](d)
        var pos = 0
        func u32() -> Int? {
            guard pos + 4 <= b.count else { return nil }
            defer { pos += 4 }
            return Int(b[pos]) << 24 | Int(b[pos + 1]) << 16 | Int(b[pos + 2]) << 8 | Int(b[pos + 3])
        }
        guard u32() != nil, let mimeLen = u32() else { return nil }
        pos += mimeLen
        guard let descLen = u32() else { return nil }
        pos += descLen + 16
        guard let dataLen = u32(), pos + dataLen <= b.count, dataLen > 0 else { return nil }
        return Data(b[pos..<(pos + dataLen)])
    }

    /// Число сэмплов (48 кГц) в пакете Opus по его TOC-байту (RFC 6716, 3.1).
    static func samplesInPacket(_ packet: Data) -> UInt32 {
        guard let toc = packet.first else { return 0 }
        let config = Int(toc >> 3)
        let frameSize: Int // в сэмплах при 48 кГц
        switch config {
        case 0...11: frameSize = [480, 960, 1920, 2880][config % 4]
        case 12...15: frameSize = [480, 960][config % 2]
        default: frameSize = [120, 240, 480, 960][config % 4]
        }
        let frames: Int
        switch toc & 0x03 {
        case 0: frames = 1
        case 1, 2: frames = 2
        default: frames = packet.count > 1 ? Int(packet[packet.startIndex + 1] & 0x3F) : 1
        }
        return UInt32(frameSize * frames)
    }
}
