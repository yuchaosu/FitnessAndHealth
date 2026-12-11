import AVFoundation
import CoreGraphics
import ImageIO
import Vision

struct BarPathVideoInfo {
    /// 正向显示时的像素尺寸（已应用 preferredTransform）
    var size: CGSize
    var fps: Double
    var duration: Double
}

enum BarPathError: LocalizedError {
    case noVideoTrack
    case readFailed(String)
    case noFrames

    var errorDescription: String? {
        switch self {
        case .noVideoTrack: "文件里没有视频画面"
        case .readFailed(let reason): "读取视频失败：\(reason)"
        case .noFrames: "没有读到任何视频帧"
        }
    }
}

/// 用 Vision 逐帧跟踪杠铃端（完全在本机运行）
enum BarPathTracker {
    /// 跟踪置信度低于该值时，下一帧改用最近一次可靠的位置重新起跟
    static let reacquireConfidence: Float = 0.15

    static func info(for url: URL) async throws -> BarPathVideoInfo {
        let asset = AVURLAsset(url: url)
        guard let track = try await asset.loadTracks(withMediaType: .video).first else { throw BarPathError.noVideoTrack }
        let (natural, transform, fps) = try await track.load(.naturalSize, .preferredTransform, .nominalFrameRate)
        let duration = try await asset.load(.duration).seconds
        let rect = CGRect(origin: .zero, size: natural).applying(transform)
        return BarPathVideoInfo(size: CGSize(width: abs(rect.width), height: abs(rect.height)),
                                fps: Double(fps), duration: duration)
    }

    /// 第一帧（已按拍摄方向旋转）
    static func firstFrame(of url: URL) async throws -> CGImage {
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        generator.appliesPreferredTrackTransform = true
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = CMTime(value: 1, timescale: 10)
        return try await generator.image(at: .zero).image
    }

    /// 由 preferredTransform 推出 Vision 需要的图像方向，使跟踪结果直接落在正向显示的画面坐标里
    static func orientation(of t: CGAffineTransform) -> CGImagePropertyOrientation {
        switch (t.a.rounded(), t.b.rounded(), t.c.rounded(), t.d.rounded()) {
        case (0, 1, -1, 0): .right     // 竖拍（Home 键在下）
        case (0, -1, 1, 0): .left
        case (-1, 0, 0, -1): .down
        default: .up
        }
    }

    /// 逐帧跟踪。
    /// - Parameters:
    ///   - initialBox: 第一帧中杠铃片的框，归一化显示坐标（左上为原点，y 向下）
    ///   - progress: 进度 0–1，在后台线程回调
    /// - Returns: 每帧一个点（框中心，归一化显示坐标）
    static func track(url: URL, initialBox: CGRect,
                      progress: @escaping @Sendable (Double) -> Void) async throws -> [BarPathPoint] {
        let asset = AVURLAsset(url: url)
        guard let track = try await asset.loadTracks(withMediaType: .video).first else { throw BarPathError.noVideoTrack }
        let transform = try await track.load(.preferredTransform)
        let duration = try await asset.load(.duration).seconds

        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange
        ])
        output.alwaysCopiesSampleData = false
        guard reader.canAdd(output) else { throw BarPathError.readFailed("无法解码视频") }
        reader.add(output)
        guard reader.startReading() else {
            throw BarPathError.readFailed(reader.error?.localizedDescription ?? "未知错误")
        }
        defer { if reader.status == .reading { reader.cancelReading() } }

        let orientation = orientation(of: transform)
        let unit = CGRect(x: 0, y: 0, width: 1, height: 1)
        // Vision 坐标原点在左下
        let startBox = CGRect(x: initialBox.minX, y: 1 - initialBox.maxY,
                              width: initialBox.width, height: initialBox.height).intersection(unit)
        var handler = VNSequenceRequestHandler()
        var observation = VNDetectedObjectObservation(boundingBox: startBox)
        var lastGood = startBox
        var points: [BarPathPoint] = []

        while let sample = output.copyNextSampleBuffer() {
            try Task.checkCancellation()
            guard let pixels = CMSampleBufferGetImageBuffer(sample) else { continue }
            let time = CMSampleBufferGetPresentationTimeStamp(sample).seconds
            autoreleasepool {
                let request = VNTrackObjectRequest(detectedObjectObservation: observation)
                request.trackingLevel = .accurate
                do {
                    try handler.perform([request], on: pixels, orientation: orientation)
                    guard let result = request.results?.first as? VNDetectedObjectObservation else { return }
                    let box = result.boundingBox
                    points.append(BarPathPoint(t: time, x: box.midX, y: 1 - box.midY, c: Double(result.confidence)))
                    if result.confidence >= reacquireConfidence {
                        observation = result
                        if Double(result.confidence) >= BarPathMetrics.minConfidence { lastGood = box }
                    } else {
                        // 跟丢了：从最近一次可靠的位置重新开始
                        handler = VNSequenceRequestHandler()
                        observation = VNDetectedObjectObservation(boundingBox: lastGood)
                    }
                } catch {
                    points.append(BarPathPoint(t: time, x: lastGood.midX, y: 1 - lastGood.midY, c: 0))
                    handler = VNSequenceRequestHandler()
                    observation = VNDetectedObjectObservation(boundingBox: lastGood)
                }
            }
            if points.count % 10 == 0, duration > 0 { progress(min(1, time / duration)) }
        }
        if reader.status == .failed {
            throw BarPathError.readFailed(reader.error?.localizedDescription ?? "未知错误")
        }
        guard !points.isEmpty else { throw BarPathError.noFrames }
        progress(1)
        return points
    }
}
