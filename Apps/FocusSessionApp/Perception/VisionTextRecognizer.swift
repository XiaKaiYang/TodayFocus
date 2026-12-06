import Foundation
#if os(macOS)
import AppKit
import CoreGraphics
import Vision
import ScreenCaptureKit

/// 基于 Apple Vision 离线神经网络引擎的屏幕文字 OCR 识别器（Tier 3 兜底感知）
public final class VisionTextRecognizer: Sendable {

    /// 预检当前进程是否具备屏幕录制权限
    public static func isScreenCaptureTrusted() -> Bool {
        CGPreflightScreenCaptureAccess()
    }

    /// 引导用户打开屏幕录制系统设置授权
    public static func requestScreenCapturePermission() {
        _ = CGRequestScreenCaptureAccess()
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
            NSWorkspace.shared.open(url)
        }
    }

    /// 截取前台应用并执行 Apple 离线高精度 OCR
    public static func captureAndRecognizeActiveWindow(
        maxCharacters: Int = 3000
    ) async -> String {
        guard isScreenCaptureTrusted() else {
            return ""
        }

        // 1. 获取屏幕画面（利用已有的 ScreenCaptureKit 模块）
        let captureResult = await AIVisionScreenCapturer.captureOptimizedJPEG(
            maxDimension: 1200,
            excludedAppNames: []
        )

        guard case let .success(jpegData) = captureResult,
              let nsImage = NSImage(data: jpegData),
              let cgImage = nsImage.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            return ""
        }

        // 2. 调用 Apple Vision 框架执行离线本地文本识别
        return await recognizeText(from: cgImage, maxCharacters: maxCharacters)
    }

    /// 执行 Vision 文字识别
    public static func recognizeText(from cgImage: CGImage, maxCharacters: Int = 3000) async -> String {
        await withCheckedContinuation { continuation in
            let request = VNRecognizeTextRequest { request, error in
                guard error == nil, let observations = request.results as? [VNRecognizedTextObservation] else {
                    continuation.resume(returning: "")
                    return
                }

                var fullText = ""
                for observation in observations {
                    guard let topCandidate = observation.topCandidates(1).first else { continue }
                    let string = topCandidate.string.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !string.isEmpty else { continue }

                    if fullText.isEmpty {
                        fullText = string
                    } else {
                        fullText += "\n" + string
                    }

                    if fullText.count >= maxCharacters {
                        break
                    }
                }

                continuation.resume(returning: fullText)
            }

            request.recognitionLevel = .accurate
            request.recognitionLanguages = ["zh-Hans", "en-US"]
            request.usesLanguageCorrection = true

            let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
            do {
                try handler.perform([request])
            } catch {
                continuation.resume(returning: "")
            }
        }
    }

    // MARK: - 版面感知 OCR（带归一化坐标）

    /// OCR 识别出的一行文字及其在截图中的位置（归一化坐标，原点左下，0...1）
    public struct VisionRecognizedLine: Sendable, Equatable {
        public let text: String
        public let boundingBox: CGRect
        public let confidence: Float

        public init(text: String, boundingBox: CGRect, confidence: Float) {
            self.text = text
            self.boundingBox = boundingBox
            self.confidence = confidence
        }
    }

    /// 执行 Vision 文字识别，返回带版面位置的逐行结果，供需要区分窗口区域（如聊天面板 / 文章正文）的调用方使用。
    public static func recognizeLines(from cgImage: CGImage, maxLines: Int = 600) async -> [VisionRecognizedLine] {
        await withCheckedContinuation { continuation in
            let request = VNRecognizeTextRequest { request, error in
                guard error == nil, let observations = request.results as? [VNRecognizedTextObservation] else {
                    continuation.resume(returning: [])
                    return
                }

                var lines: [VisionRecognizedLine] = []
                for observation in observations {
                    if lines.count >= maxLines { break }
                    guard let candidate = observation.topCandidates(1).first else { continue }
                    let string = candidate.string.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !string.isEmpty else { continue }
                    lines.append(
                        VisionRecognizedLine(
                            text: string,
                            boundingBox: observation.boundingBox,
                            confidence: candidate.confidence
                        )
                    )
                }
                continuation.resume(returning: lines)
            }

            request.recognitionLevel = .accurate
            request.recognitionLanguages = ["zh-Hans", "en-US"]
            request.usesLanguageCorrection = true

            let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
            do {
                try handler.perform([request])
            } catch {
                continuation.resume(returning: [])
            }
        }
    }
}
#endif

