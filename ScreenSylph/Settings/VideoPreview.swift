import SwiftUI
import AVFoundation

@MainActor
struct VideoPreview: View {
    let path: String?
    let fit: Bool
    let aspectRatio: CGFloat
    @State private var image: CGImage?
    @State private var failed = false

    var body: some View {
        ZStack {
            Color.black
            if let image {
                GeometryReader { geometry in
                    Image(decorative: fit ? image : Self.cropped(image, toAspectRatio: aspectRatio), scale: 1)
                        .resizable()
                        .aspectRatio(fit ? nil : aspectRatio, contentMode: .fit)
                        .frame(width: geometry.size.width, height: geometry.size.height)
                        .clipped()
                }
            } else if path == nil {
                Label("選擇影片後顯示預覽", systemImage: "film")
                    .foregroundStyle(.white)
            } else if failed {
                Label("無法產生預覽，請重新選擇影片", systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.white)
            } else {
                ProgressView("正在載入預覽…").tint(.white).foregroundStyle(.white)
            }
        }
        .aspectRatio(aspectRatio, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(path == nil ? "尚未設定影片預覽" : failed ? "影片預覽無法載入" : "影片靜態預覽")
        .task(id: path) {
            image = nil
            failed = false
            guard let path else { return }
            do {
                let result = try await Self.thumbnail(url: URL(fileURLWithPath: path))
                try Task.checkCancellation()
                image = result
            } catch {
                if !Task.isCancelled { failed = true }
            }
        }
    }

    // 填滿時先裁成容器比例，並以容器比例顯示以吸收取整誤差；以 .fill 溢出再 clipped 會讓輔助使用範圍被撐到溢出後的大小
    static func cropped(_ image: CGImage, toAspectRatio ratio: CGFloat) -> CGImage {
        let width = CGFloat(image.width), height = CGFloat(image.height)
        let size = width / height > ratio ? CGSize(width: height * ratio, height: height)
                                          : CGSize(width: width, height: width / ratio)
        let rect = CGRect(x: (width - size.width) / 2, y: (height - size.height) / 2,
                          width: size.width, height: size.height).integral
        return image.cropping(to: rect) ?? image
    }

    // 測試觀察真實影格處理與生成結束後的弱參照，正式呼叫不注入
    static func thumbnail(url: URL, composition: AVVideoComposition? = nil,
                          onGeneratorFinished: (AVAssetImageGenerator) -> Void = { _ in }) async throws -> CGImage {
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        generator.videoComposition = composition
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 960, height: 540)
        defer {
            generator.cancelAllCGImageGeneration()
            onGeneratorFinished(generator)
        }
        let result = try await generator.image(at: .zero)
        try Task.checkCancellation()
        return result.image
    }
}
