import AVFoundation
import Foundation

final class MediaFixture {
    let directory: URL
    init() throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("ScreenSylphMedia-\(UUID())")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }
    deinit { try? FileManager.default.removeItem(at: directory) }

    // 一秒 8 kHz 單聲道 PCM 方波，音訊測試也不依賴外部素材
    func audio() throws -> URL {
        let url = directory.appendingPathComponent("\(UUID()).wav")
        var data = Data()
        func text(_ value: String) { data.append(contentsOf: value.utf8) }
        func number<T: FixedWidthInteger>(_ value: T) {
            var little = value.littleEndian
            withUnsafeBytes(of: &little) { data.append(contentsOf: $0) }
        }
        text("RIFF"); number(UInt32(16036)); text("WAVEfmt ")
        number(UInt32(16)); number(UInt16(1)); number(UInt16(1))
        number(UInt32(8000)); number(UInt32(16000)); number(UInt16(2)); number(UInt16(16))
        text("data"); number(UInt32(16000))
        for sample in 0..<8000 { number(Int16(sample % 20 < 10 ? 1000 : -1000)) }
        try data.write(to: url)
        return url
    }

    func videoWithAudio() async throws -> URL {
        let composition = AVMutableComposition()
        for (url, type) in [(try await video(), AVMediaType.video), (try audio(), AVMediaType.audio)] {
            let asset = AVURLAsset(url: url)
            guard let source = try await asset.loadTracks(withMediaType: type).first,
                  let track = composition.addMutableTrack(withMediaType: type, preferredTrackID: kCMPersistentTrackID_Invalid)
            else { throw FixtureError.encoding }
            try track.insertTimeRange(CMTimeRange(start: .zero, duration: CMTime(seconds: 1, preferredTimescale: 600)), of: source, at: .zero)
        }
        let url = directory.appendingPathComponent("\(UUID()).mp4")
        guard let exporter = AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetHighestQuality)
        else { throw FixtureError.encoding }
        exporter.outputURL = url
        exporter.outputFileType = .mp4
        exporter.exportAsynchronously(completionHandler: {})
        defer { if exporter.status != .completed { exporter.cancelExport() } }
        let deadline = Date().addingTimeInterval(15)
        while exporter.status == .waiting || exporter.status == .exporting || exporter.status == .unknown {
            guard Date() < deadline else { throw FixtureError.timeout }
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        guard exporter.status == .completed else { throw exporter.error ?? FixtureError.encoding }
        return url
    }

    // 固定檔名只在本例的 UUID 目錄內，UI 以檔名核對可見結果
    func named(_ name: String, from url: URL) throws -> URL {
        let target = directory.appendingPathComponent(name)
        try FileManager.default.moveItem(at: url, to: target)
        return target
    }

    // color 給定時每格皆為該純色（R、G、B），供畫面測試以顏色分辨不同影片；未給定時維持灰階漸層
    func video(width: Int = 64, height: Int = 48, frameCount: Int = 15,
               color: (red: UInt8, green: UInt8, blue: UInt8)? = nil) async throws -> URL {
        let url = directory.appendingPathComponent("\(UUID()).mp4")
        let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: width, AVVideoHeightKey: height
        ])
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32ARGB,
            kCVPixelBufferWidthKey as String: width, kCVPixelBufferHeightKey as String: height
        ])
        writer.add(input)
        guard writer.startWriting() else { throw writer.error ?? FixtureError.encoding }
        defer { if writer.status == .writing { writer.cancelWriting() } }
        writer.startSession(atSourceTime: .zero)
        for frame in 0..<frameCount {
            let deadline = Date().addingTimeInterval(5)
            while !input.isReadyForMoreMediaData {
                guard Date() < deadline, writer.status == .writing else { throw FixtureError.timeout }
                try await Task.sleep(nanoseconds: 10_000_000)
            }
            guard let pool = adaptor.pixelBufferPool else { throw FixtureError.encoding }
            var pixel: CVPixelBuffer?
            guard CVPixelBufferPoolCreatePixelBuffer(nil, pool, &pixel) == kCVReturnSuccess,
                  let buffer = pixel else { throw FixtureError.encoding }
            CVPixelBufferLockBaseAddress(buffer, [])
            let pointer = CVPixelBufferGetBaseAddress(buffer)!
            if let color {
                let rowBytes = CVPixelBufferGetBytesPerRow(buffer)
                for row in 0..<height {
                    let line = pointer.advanced(by: row * rowBytes).assumingMemoryBound(to: UInt8.self)
                    for column in 0..<width {
                        line[column * 4] = 255
                        line[column * 4 + 1] = color.red
                        line[column * 4 + 2] = color.green
                        line[column * 4 + 3] = color.blue
                    }
                }
            } else {
                memset(pointer, Int32((frame % 15) * 16), CVPixelBufferGetDataSize(buffer))
            }
            CVPixelBufferUnlockBaseAddress(buffer, [])
            guard adaptor.append(buffer, withPresentationTime: CMTime(value: Int64(frame), timescale: 15)) else {
                throw writer.error ?? FixtureError.encoding
            }
        }
        input.markAsFinished()
        writer.finishWriting(completionHandler: {})
        let deadline = Date().addingTimeInterval(10)
        while writer.status == .writing {
            guard Date() < deadline else { throw FixtureError.timeout }
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        guard writer.status == .completed else { throw writer.error ?? FixtureError.encoding }
        return url
    }
    enum FixtureError: Error { case encoding, timeout }
}
