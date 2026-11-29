import AVFoundation
import Foundation

final class MediaFixture {
    let directory: URL
    init() throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("ScreenSylphMedia-\(UUID())")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }
    deinit { try? FileManager.default.removeItem(at: directory) }

    func video(width: Int = 64, height: Int = 48) async throws -> URL {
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
        for frame in 0..<15 {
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
            memset(pointer, Int32(frame * 16), CVPixelBufferGetDataSize(buffer))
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
