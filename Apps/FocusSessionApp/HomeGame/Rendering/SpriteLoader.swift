import CoreGraphics
import Foundation
import ImageIO

/// 真实图片进入渲染管线的入口。
///
/// 在此之前，美术只有一条来源：`PixelSprite(rows:)` 的 ASCII 字符行。
/// 这条通路能画简单图形，但画不了高密度的室内道具，也没法和外部美术工具对接。
///
/// 这里把 PNG/JPEG 解码成 `PixelCanvas` 的预乘 alpha RGBA8 缓冲，
/// 之后就能直接走 `blit` / `blitNearest` 参与等距合成。
///
/// - Note: 不做缓存。渲染器按帧重绘，调用方应当在初始化时加载一次并持有结果，
///   不要在 `advance(deltaTime:)` 里反复调用。
enum SpriteLoader {

    enum LoadError: Error, Equatable {
        case unreadableFile
        case emptyImage
        case contextCreationFailed
    }

    /// 从文件 URL 加载。
    static func load(url: URL) throws -> PixelCanvas {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            throw LoadError.unreadableFile
        }
        return try canvas(from: image)
    }

    /// 从 App 资源目录加载，用于随包分发的道具图集。
    static func load(
        named name: String,
        withExtension fileExtension: String = "png",
        in bundle: Bundle = .main
    ) throws -> PixelCanvas {
        let url = bundle.url(forResource: name, withExtension: fileExtension)
            ?? Bundle.main.url(forResource: name, withExtension: fileExtension)
            ?? (Bundle.allBundles + Bundle.allFrameworks).compactMap { $0.url(forResource: name, withExtension: fileExtension) }.first
        guard let url else {
            throw LoadError.unreadableFile
        }
        return try load(url: url)
    }

    /// 从内存图片加载。
    static func canvas(from image: CGImage) throws -> PixelCanvas {
        let width = image.width
        let height = image.height
        guard width > 0, height > 0 else {
            throw LoadError.emptyImage
        }

        var buffer = [UInt8](repeating: 0, count: width * height * 4)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue

        let drawn: Bool = buffer.withUnsafeMutableBytes { raw -> Bool in
            guard let context = CGContext(
                data: raw.baseAddress,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: width * 4,
                space: colorSpace,
                bitmapInfo: bitmapInfo
            ) else {
                return false
            }
            // 不要再做翻转：CGContext 默认坐标系与 PixelCanvas 的行序一致，
            // 加了 translate/scale 反而会让整张图上下颠倒（已实测验证）。
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }

        guard drawn else {
            throw LoadError.contextCreationFailed
        }
        return PixelCanvas(width: width, height: height, pixels: buffer)
    }

    /// 写回 PNG。用于美术预览和装配脚本自检，不参与运行时渲染。
    @discardableResult
    static func write(_ canvas: PixelCanvas, to url: URL) -> Bool {
        guard let image = canvas.image(),
              let destination = CGImageDestinationCreateWithURL(
                  url as CFURL,
                  "public.png" as CFString,
                  1,
                  nil
              ) else {
            return false
        }
        CGImageDestinationAddImage(destination, image, nil)
        return CGImageDestinationFinalize(destination)
    }
}
