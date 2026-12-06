/// 诊断用：光栅化四边形计数（离线出图工具读取，App 不读）
nonisolated(unsafe) var pixelPolygonCount: Int = 0

/// 诊断用：光栅化本身累计耗时（纳秒）。
/// 用来把「光栅化」和「几何 + 光照」的成本拆开 ——
/// 否则看到一帧 7ms 根本分不清是谁花的。
nonisolated(unsafe) var pixelRasterNanos: UInt64 = 0

import CoreGraphics
import Foundation

struct PixelColor: Hashable, Sendable {
    var red: UInt8
    var green: UInt8
    var blue: UInt8
    var alpha: UInt8

    static let clear = PixelColor(red: 0, green: 0, blue: 0, alpha: 0)

    init(red: UInt8, green: UInt8, blue: UInt8, alpha: UInt8 = 255) {
        self.red = red
        self.green = green
        self.blue = blue
        self.alpha = alpha
    }

    init(hex: UInt32, alpha: UInt8 = 255) {
        self.init(
            red: UInt8((hex >> 16) & 0xFF),
            green: UInt8((hex >> 8) & 0xFF),
            blue: UInt8(hex & 0xFF),
            alpha: alpha
        )
    }

    func withAlpha(_ alpha: UInt8) -> PixelColor {
        PixelColor(red: red, green: green, blue: blue, alpha: alpha)
    }

    func mixed(with other: PixelColor, amount: Double) -> PixelColor {
        let t = min(max(amount, 0), 1)
        func blend(_ lhs: UInt8, _ rhs: UInt8) -> UInt8 {
            UInt8(clamping: Int((Double(lhs) * (1 - t) + Double(rhs) * t).rounded()))
        }
        return PixelColor(
            red: blend(red, other.red),
            green: blend(green, other.green),
            blue: blend(blue, other.blue),
            alpha: blend(alpha, other.alpha)
        )
    }
}

enum HomePalette {
    static let ink = PixelColor(hex: 0x2A211B)
    static let deepInk = PixelColor(hex: 0x17120F)
    static let shadow = PixelColor(hex: 0x17120F, alpha: 74)
    static let skin = PixelColor(hex: 0xE8B48F)
    static let skinShade = PixelColor(hex: 0xC98F6C)
    static let hair = PixelColor(hex: 0x4A3326)
    static let hairShade = PixelColor(hex: 0x2F2018)
    static let top = PixelColor(hex: 0xC96F5A)
    static let topShade = PixelColor(hex: 0xA35545)
    static let bottom = PixelColor(hex: 0x4B5D68)
    static let bottomShade = PixelColor(hex: 0x37464F)
    static let iris = PixelColor(hex: 0x5C7F7A)

    static let cream = PixelColor(hex: 0xFDF6EA)
    static let creamShade = PixelColor(hex: 0xEDE0C8)
    static let wall = PixelColor(hex: 0xF7EDE0)
    static let wallMid = PixelColor(hex: 0xEAD8BF)
    static let wallShade = PixelColor(hex: 0xD2BE9E)
    static let floorLight = PixelColor(hex: 0xD6A36E)
    static let floorMid = PixelColor(hex: 0xC28B52)
    static let floorShade = PixelColor(hex: 0x966336)
    static let wood = PixelColor(hex: 0xC08A57)
    static let woodMid = PixelColor(hex: 0x9A653B)
    static let woodDark = PixelColor(hex: 0x6B4327)
    static let moss = PixelColor(hex: 0x91A96B)
    static let mossDark = PixelColor(hex: 0x5E7A46)
    static let brass = PixelColor(hex: 0xF0C86B)
    static let brassMid = PixelColor(hex: 0xD9A441)
    static let brassDark = PixelColor(hex: 0xA97824)
    static let lamp = PixelColor(hex: 0xFFE2A0)
    static let sunsetGold = PixelColor(hex: 0xFFA742)
    static let sunsetAmber = PixelColor(hex: 0xFFC97A)
    static let voidSlate = PixelColor(hex: 0x414456)
    static let fire = PixelColor(hex: 0xF29A4A)
    static let fireDark = PixelColor(hex: 0xC7612E)
    static let sky = PixelColor(hex: 0xA9C9C6)
    static let skyDeep = PixelColor(hex: 0x7FA8A8)
    static let coral = PixelColor(hex: 0xE07D6E)
    static let coralDark = PixelColor(hex: 0xB85A4E)
    static let rug = PixelColor(hex: 0xD98B72)
    static let rugMid = PixelColor(hex: 0xC06A58)
    static let rugDark = PixelColor(hex: 0x9C4F45)
    static let highlight = PixelColor(hex: 0xFFF6E4)
    static let grass = PixelColor(hex: 0xA9BA7C)
    static let grassDark = PixelColor(hex: 0x748853)
    static let stone = PixelColor(hex: 0xCFC6B5)
    static let stoneMid = PixelColor(hex: 0xB1A793)
    static let stoneDark = PixelColor(hex: 0x8C8271)
    static let roof = PixelColor(hex: 0xC97B5B)
    static let roofMid = PixelColor(hex: 0xA55A43)
    static let roofDark = PixelColor(hex: 0x7E4032)
    static let petal = PixelColor(hex: 0xE8B4B8)

    // 家具与陈设专用色阶：木料六档、织物四档、暖光两档
    static let woodHi = PixelColor(hex: 0xF0C89B)
    static let woodLight = PixelColor(hex: 0xD9A876)
    static let woodBase = PixelColor(hex: 0xB27C49)
    static let woodMid2 = PixelColor(hex: 0x8A5B33)
    static let woodDeep = PixelColor(hex: 0x5F3B1F)
    static let woodOutline = PixelColor(hex: 0x3A2210)
    static let linenLight = PixelColor(hex: 0xFBF2E0)
    static let linenShade = PixelColor(hex: 0xE3CFAE)
    static let quiltWarm = PixelColor(hex: 0xD2745A)
    static let quiltWarmDark = PixelColor(hex: 0xA44E3A)
    static let candleGlow = PixelColor(hex: 0xFFD98A)

    static let colors: [Character: PixelColor] = [
        "K": deepInk,
        "k": ink,
        "x": shadow,
        "s": skin,
        "S": skinShade,
        "h": hair,
        "H": hairShade,
        "t": top,
        "T": topShade,
        "b": bottom,
        "B": bottomShade,
        "i": iris,
        "c": cream,
        "C": creamShade,
        "w": wall,
        "W": wallMid,
        "v": wallShade,
        "f": floorLight,
        "F": floorMid,
        "g": floorShade,
        "o": wood,
        "O": woodMid,
        "p": woodDark,
        "m": moss,
        "M": mossDark,
        "y": brass,
        "Y": brassMid,
        "u": brassDark,
        "l": lamp,
        "L": fire,
        "d": fireDark,
        "n": sky,
        "N": skyDeep,
        "a": coral,
        "A": coralDark,
        "r": rug,
        "R": rugMid,
        "q": rugDark,
        "z": highlight,
        "G": grass,
        "J": grassDark,
        "D": stone,
        "E": stoneMid,
        "Q": stoneDark,
        "V": roof,
        "X": roofMid,
        "Z": roofDark,
        "P": petal,
        "1": woodHi,
        "2": woodLight,
        "3": woodBase,
        "4": woodMid2,
        "5": woodDeep,
        "6": woodOutline,
        "7": linenLight,
        "8": linenShade,
        "9": quiltWarm,
        "0": quiltWarmDark,
        "~": candleGlow
    ]

    static let validKeys = Set(colors.keys)

    static func color(for key: Character, overrides: [Character: PixelColor] = [:]) -> PixelColor? {
        overrides[key] ?? colors[key]
    }
}

struct PixelPoint: Hashable, Sendable {
    var x: Int
    var y: Int

    init(x: Int, y: Int) {
        self.x = x
        self.y = y
    }

    init(_ point: CGPoint) {
        x = Int(point.x.rounded())
        y = Int(point.y.rounded())
    }
}

struct PixelCanvas: Sendable {
    let width: Int
    let height: Int
    private(set) var pixels: [UInt8]

    init(width: Int, height: Int, fill: PixelColor = .clear) {
        self.width = max(1, width)
        self.height = max(1, height)
        pixels = [UInt8](repeating: 0, count: self.width * self.height * 4)
        if fill != .clear {
            fillRect(x: 0, y: 0, width: self.width, height: self.height, color: fill)
        }
    }

    init(width: Int, height: Int, pixels: [UInt8]) {
        self.width = width
        self.height = height
        self.pixels = pixels
    }

    func contains(x: Int, y: Int) -> Bool {
        x >= 0 && y >= 0 && x < width && y < height
    }

    /// 直接访问 RGBA8 缓冲（预乘 alpha，行优先，每像素 4 字节）。
    ///
    /// 给**全图级别的后处理**用：调色、暗角、色调映射这类要遍历
    /// 25 万像素的操作，走 `colorAt` / `setPixel` 会有两笔冤枉开销 ——
    /// `colorAt` 要把预乘 alpha 反解成直色（一次浮点除法），
    /// `setPixel` 再乘回去。往返一趟每像素多算 6 次乘除，
    /// 25 万像素就是 150 万次，实测占掉 4ms。
    ///
    /// 注意：拿到的数据是**预乘 alpha** 的。如果后处理是线性的
    /// （饱和度、明度偏移、色调映射），可以直接在预乘空间算 ——
    /// `lum + (c - lum) * s` 两边同乘 alpha 后 alpha 会约掉，结果完全等价。
    /// 但如果后处理会改动 alpha（比如混合到一个不透明色），
    /// 就必须先反预乘，否则颜色会被 alpha 污染。
    mutating func withUnsafeMutablePixels<R>(
        _ body: (UnsafeMutableBufferPointer<UInt8>) throws -> R
    ) rethrows -> R {
        try pixels.withUnsafeMutableBufferPointer { try body($0) }
    }

    func colorAt(x: Int, y: Int) -> PixelColor {
        guard contains(x: x, y: y) else {
            return .clear
        }
        let index = (y * width + x) * 4
        let alpha = pixels[index + 3]
        guard alpha > 0 else {
            return .clear
        }
        let scale = 255.0 / Double(alpha)
        return PixelColor(
            red: UInt8(clamping: Int((Double(pixels[index]) * scale).rounded())),
            green: UInt8(clamping: Int((Double(pixels[index + 1]) * scale).rounded())),
            blue: UInt8(clamping: Int((Double(pixels[index + 2]) * scale).rounded())),
            alpha: alpha
        )
    }

    mutating func setPixel(x: Int, y: Int, color: PixelColor) {
        guard contains(x: x, y: y), color.alpha > 0 else {
            return
        }
        let index = (y * width + x) * 4
        let sourceAlpha = Int(color.alpha)
        let sourceRed = Int(color.red) * sourceAlpha / 255
        let sourceGreen = Int(color.green) * sourceAlpha / 255
        let sourceBlue = Int(color.blue) * sourceAlpha / 255

        if sourceAlpha == 255 {
            pixels[index] = UInt8(sourceRed)
            pixels[index + 1] = UInt8(sourceGreen)
            pixels[index + 2] = UInt8(sourceBlue)
            pixels[index + 3] = 255
            return
        }

        let inverse = 255 - sourceAlpha
        let destinationAlpha = Int(pixels[index + 3])
        let outAlpha = sourceAlpha + destinationAlpha * inverse / 255
        guard outAlpha > 0 else {
            return
        }

        pixels[index] = UInt8(clamping: sourceRed + Int(pixels[index]) * inverse / 255)
        pixels[index + 1] = UInt8(clamping: sourceGreen + Int(pixels[index + 1]) * inverse / 255)
        pixels[index + 2] = UInt8(clamping: sourceBlue + Int(pixels[index + 2]) * inverse / 255)
        pixels[index + 3] = UInt8(clamping: outAlpha)
    }

    mutating func fillRect(x: Int, y: Int, width rectWidth: Int, height rectHeight: Int, color: PixelColor) {
        guard rectWidth > 0, rectHeight > 0, color.alpha > 0 else {
            return
        }
        let startX = max(0, x)
        let endX = min(width, x + rectWidth)
        let startY = max(0, y)
        let endY = min(height, y + rectHeight)
        guard startX < endX, startY < endY else {
            return
        }

        if color.alpha == 255 {
            let red = color.red
            let green = color.green
            let blue = color.blue
            for row in startY..<endY {
                var index = ((row * width) + startX) * 4
                for _ in startX..<endX {
                    pixels[index] = red
                    pixels[index + 1] = green
                    pixels[index + 2] = blue
                    pixels[index + 3] = 255
                    index += 4
                }
            }
            return
        }

        for row in startY..<endY {
            for column in startX..<endX {
                setPixel(x: column, y: row, color: color)
            }
        }
    }

    /// 扫描线填充凸/简单多边形。
    ///
    /// 这是全项目最热的代码（一帧 2000+ 次调用），所以刻意写得不像正常 Swift。
    /// 三个优化点，按收益排序：
    ///
    ///   1. **零堆分配**。原实现进函数先 `points.map(\.y)`（一次分配），
    ///      然后每行 `var intersections: [Double] = []` 再分配一次。
    ///      2170 次调用 × 平均几十行 = 几万次堆分配。
    ///      **这才是慢的主因，不是下标越界检查。**
    ///      现在 y 范围直接扫一遍求，交点放 `withUnsafeTemporaryAllocation`
    ///      的栈缓冲里。
    ///   2. **手写插入排序**替代 `sort()`。每行只有 2~4 个交点，
    ///      泛型 `sort()` 的分派开销比排序本身还大；而且交点近乎有序，
    ///      插入排序本来就是最优解。
    ///   3. **横向填充内联**，不回调 `fillRect`，省掉每行的参数检查和函数调用。
    ///      预乘 alpha 也提到循环外，一次算好。
    mutating func fillPolygon(_ points: [PixelPoint], color: PixelColor) {
        pixelPolygonCount &+= 1
        let tRaster = DispatchTime.now().uptimeNanoseconds
        defer { pixelRasterNanos &+= DispatchTime.now().uptimeNanoseconds - tRaster }
        let n = points.count
        guard n >= 3, color.alpha > 0 else {
            return
        }

        // 预乘提到最外层，内层循环不再重复算
        let srcA = Int(color.alpha)
        let invA = 255 - srcA
        let srcR = Int(color.red) * srcA / 255
        let srcG = Int(color.green) * srcA / 255
        let srcB = Int(color.blue) * srcA / 255
        let opaque = (srcA == 255)
        let red = color.red
        let green = color.green
        let blue = color.blue

        let w = width
        let h = height

        points.withUnsafeBufferPointer { pts in
            var loY = pts[0].y
            var hiY = loY
            for i in 1..<n {
                let y = pts[i].y
                if y < loY { loY = y }
                if y > hiY { hiY = y }
            }
            let minY = max(0, loY)
            let maxY = min(h - 1, hiY)
            guard minY <= maxY else {
                return
            }

            pixels.withUnsafeMutableBufferPointer { buf in
                // 栈上交点缓冲。每条边最多贡献 1 个交点，所以 n 个够用，多留 1 个防抖。
                withUnsafeTemporaryAllocation(of: Double.self, capacity: n + 1) { xs in
                    for row in minY...maxY {
                        let scanY = Double(row) + 0.5
                        var count = 0
                        for i in 0..<n {
                            let s = pts[i]
                            let e = pts[i == n - 1 ? 0 : i + 1]
                            let sy = Double(s.y)
                            let ey = Double(e.y)
                            if sy == ey {
                                continue
                            }
                            let crosses = (sy <= scanY && ey > scanY)
                                || (ey <= scanY && sy > scanY)
                            if !crosses {
                                continue
                            }
                            let t = (scanY - sy) / (ey - sy)
                            let xv = Double(s.x) + t * Double(e.x - s.x)
                            var j = count
                            while j > 0 && xs[j - 1] > xv {
                                xs[j] = xs[j - 1]
                                j -= 1
                            }
                            xs[j] = xv
                            count += 1
                        }

                        var k = 0
                        while k + 1 < count {
                            let x0 = max(0, Int(xs[k].rounded(.up)))
                            let x1 = min(w - 1, Int(xs[k + 1].rounded(.down)))
                            if x0 <= x1 {
                                var index = (row * w + x0) * 4
                                if opaque {
                                    for _ in x0...x1 {
                                        buf[index] = red
                                        buf[index + 1] = green
                                        buf[index + 2] = blue
                                        buf[index + 3] = 255
                                        index += 4
                                    }
                                } else {
                                    for _ in x0...x1 {
                                        buf[index] = UInt8(clamping: srcR + Int(buf[index]) * invA / 255)
                                        buf[index + 1] = UInt8(clamping: srcG + Int(buf[index + 1]) * invA / 255)
                                        buf[index + 2] = UInt8(clamping: srcB + Int(buf[index + 2]) * invA / 255)
                                        buf[index + 3] = UInt8(clamping: srcA + Int(buf[index + 3]) * invA / 255)
                                        index += 4
                                    }
                                }
                            }
                            k += 2
                        }
                    }
                }
            }
        }
    }

    mutating func line(from start: PixelPoint, to end: PixelPoint, color: PixelColor, thickness: Int = 1) {
        guard color.alpha > 0 else {
            return
        }
        var x0 = start.x
        var y0 = start.y
        let x1 = end.x
        let y1 = end.y
        let dx = abs(x1 - x0)
        let dy = -abs(y1 - y0)
        let sx = x0 < x1 ? 1 : -1
        let sy = y0 < y1 ? 1 : -1
        var error = dx + dy
        let offset = max(0, thickness / 2)

        while true {
            for offsetX in -offset...offset {
                for offsetY in -offset...offset {
                    setPixel(x: x0 + offsetX, y: y0 + offsetY, color: color)
                }
            }
            if x0 == x1 && y0 == y1 {
                break
            }
            let doubled = error * 2
            if doubled >= dy {
                error += dy
                x0 += sx
            }
            if doubled <= dx {
                error += dx
                y0 += sy
            }
        }
    }

    mutating func strokePolygon(_ points: [PixelPoint], color: PixelColor, thickness: Int = 1) {
        guard points.count >= 2 else {
            return
        }
        for index in points.indices {
            line(
                from: points[index],
                to: points[(index + 1) % points.count],
                color: color,
                thickness: thickness
            )
        }
    }

    mutating func ellipse(cx: Int, cy: Int, rx: Int, ry: Int, color: PixelColor) {
        guard rx > 0, ry > 0, color.alpha > 0 else {
            return
        }
        for row in (cy - ry)...(cy + ry) {
            let normalizedY = Double(row - cy) / Double(ry)
            let span = 1 - normalizedY * normalizedY
            guard span > 0 else {
                continue
            }
            let halfWidth = Int((Double(rx) * span.squareRoot()).rounded())
            fillRect(x: cx - halfWidth, y: row, width: halfWidth * 2 + 1, height: 1, color: color)
        }
    }

    mutating func blit(_ other: PixelCanvas, x: Int, y: Int) {
        for row in 0..<other.height {
            for column in 0..<other.width {
                let color = other.colorAt(x: column, y: row)
                guard color.alpha > 0 else {
                    continue
                }
                setPixel(x: x + column, y: y + row, color: color)
            }
        }
    }

    /// 最近邻缩放贴图，用于把 1:1 的精灵放进缩小比例的缩略图里。
    mutating func blitNearest(_ other: PixelCanvas, x: Int, y: Int, scale: Double) {
        guard scale > 0 else {
            return
        }
        let destWidth = max(1, Int((Double(other.width) * scale).rounded()))
        let destHeight = max(1, Int((Double(other.height) * scale).rounded()))
        for row in 0..<destHeight {
            let sourceRow = min(other.height - 1, Int(Double(row) / scale))
            for column in 0..<destWidth {
                let sourceColumn = min(other.width - 1, Int(Double(column) / scale))
                let color = other.colorAt(x: sourceColumn, y: sourceRow)
                guard color.alpha > 0 else {
                    continue
                }
                setPixel(x: x + column, y: y + row, color: color)
            }
        }
    }

    mutating func mirrorHorizontally() {
        for row in 0..<height {
            for column in 0..<(width / 2) {
                let opposite = width - 1 - column
                let leftIndex = (row * width + column) * 4
                let rightIndex = (row * width + opposite) * 4
                for offset in 0..<4 {
                    let temporary = pixels[leftIndex + offset]
                    pixels[leftIndex + offset] = pixels[rightIndex + offset]
                    pixels[rightIndex + offset] = temporary
                }
            }
        }
    }

    mutating func tint(toward tint: PixelColor, amount: Double) {
        guard amount > 0 else {
            return
        }
        let clampedAmount = min(1, amount)
        let mix = Int((clampedAmount * 255).rounded())
        let inverse = 255 - mix
        let targetRed = Int(tint.red)
        let targetGreen = Int(tint.green)
        let targetBlue = Int(tint.blue)

        var redTable = [UInt8](repeating: 0, count: 256)
        var greenTable = [UInt8](repeating: 0, count: 256)
        var blueTable = [UInt8](repeating: 0, count: 256)
        for value in 0...255 {
            redTable[value] = UInt8(clamping: (value * inverse + targetRed * mix + 127) / 255)
            greenTable[value] = UInt8(clamping: (value * inverse + targetGreen * mix + 127) / 255)
            blueTable[value] = UInt8(clamping: (value * inverse + targetBlue * mix + 127) / 255)
        }

        pixels.withUnsafeMutableBufferPointer { buffer in
            var index = 0
            let count = buffer.count
            while index < count {
                let alpha = buffer[index + 3]
                if alpha == 255 {
                    buffer[index] = redTable[Int(buffer[index])]
                    buffer[index + 1] = greenTable[Int(buffer[index + 1])]
                    buffer[index + 2] = blueTable[Int(buffer[index + 2])]
                } else if alpha > 0 {
                    let scale = 255.0 / Double(alpha)
                    let red = Double(buffer[index]) * scale
                    let green = Double(buffer[index + 1]) * scale
                    let blue = Double(buffer[index + 2]) * scale
                    let mixedRed = (red * (1 - clampedAmount) + Double(tint.red) * clampedAmount) * Double(alpha) / 255
                    let mixedGreen = (green * (1 - clampedAmount) + Double(tint.green) * clampedAmount) * Double(alpha) / 255
                    let mixedBlue = (blue * (1 - clampedAmount) + Double(tint.blue) * clampedAmount) * Double(alpha) / 255
                    buffer[index] = UInt8(clamping: Int(mixedRed.rounded()))
                    buffer[index + 1] = UInt8(clamping: Int(mixedGreen.rounded()))
                    buffer[index + 2] = UInt8(clamping: Int(mixedBlue.rounded()))
                }
                index += 4
            }
        }
    }

    mutating func dimEdges(strength: Double) {
        guard strength > 0 else {
            return
        }
        for row in 0..<height {
            for column in 0..<width {
                let nx = Double(column) / Double(width) * 2 - 1
                let ny = Double(row) / Double(height) * 2 - 1
                let distance = (nx * nx + ny * ny).squareRoot()
                let amount = min(1, max(0, (distance - 0.55) / 0.75)) * strength
                guard amount > 0 else {
                    continue
                }
                let index = (row * width + column) * 4
                guard pixels[index + 3] > 0 else {
                    continue
                }
                let factor = 1 - amount
                pixels[index] = UInt8(clamping: Int(Double(pixels[index]) * factor))
                pixels[index + 1] = UInt8(clamping: Int(Double(pixels[index + 1]) * factor))
                pixels[index + 2] = UInt8(clamping: Int(Double(pixels[index + 2]) * factor))
            }
        }
    }

    func image() -> CGImage? {
        let data = Data(pixels)
        guard let provider = CGDataProvider(data: data as CFData) else {
            return nil
        }
        return CGImage(
            width: width,
            height: height,
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
            provider: provider,
            decode: nil,
            shouldInterpolate: false,
            intent: .defaultIntent
        )
    }
}

enum PixelSpriteError: Error, Equatable {
    case empty
    case inconsistentRowWidth
    case unknownCharacter(Character)
}

struct PixelSprite: Sendable {
    let id: String
    let width: Int
    let height: Int
    let rows: [String]

    init(id: String, rows: [String]) throws {
        guard let first = rows.first, !first.isEmpty else {
            throw PixelSpriteError.empty
        }
        let expectedWidth = first.count
        for row in rows where row.count != expectedWidth {
            throw PixelSpriteError.inconsistentRowWidth
        }
        for row in rows {
            for character in row where character != "." && HomePalette.colors[character] == nil {
                throw PixelSpriteError.unknownCharacter(character)
            }
        }
        self.id = id
        self.width = expectedWidth
        self.height = rows.count
        self.rows = rows
    }

    func draw(
        into canvas: inout PixelCanvas,
        at origin: PixelPoint,
        overrides: [Character: PixelColor] = [:]
    ) {
        for (rowIndex, row) in rows.enumerated() {
            for (columnIndex, character) in row.enumerated() {
                guard character != ".", let color = HomePalette.color(for: character, overrides: overrides) else {
                    continue
                }
                canvas.setPixel(x: origin.x + columnIndex, y: origin.y + rowIndex, color: color)
            }
        }
    }

    func image(overrides: [Character: PixelColor] = [:]) -> CGImage? {
        var canvas = PixelCanvas(width: width, height: height)
        draw(into: &canvas, at: PixelPoint(x: 0, y: 0), overrides: overrides)
        return canvas.image()
    }
}

/// 一件家具的逐像素精灵，附带它在世界里的占地与顶面高度。
///
/// 网格的 (0, 0) 对应「占地最小角 + 顶面高度」的等距投影点，
/// 因此绘制时只要知道锚点就能精确落位，不依赖相机缩放。
struct HomeFurnitureSprite: Sendable {
    let id: String
    let width: Double
    let depth: Double
    let topZ: Double
    let sprite: PixelSprite?

    init(id: String, width: Double, depth: Double, topZ: Double, rows: [String]) {
        self.id = id
        self.width = width
        self.depth = depth
        self.topZ = topZ
        sprite = try? PixelSprite(id: id, rows: rows)
    }

    var isValid: Bool {
        sprite != nil
    }

    func draw(
        into canvas: inout PixelCanvas,
        anchor: WorldPoint,
        camera: HomeCamera,
        overrides: [Character: PixelColor] = [:]
    ) {
        guard let sprite else {
            return
        }
        let x0 = anchor.x - width / 2
        let y0 = anchor.y - depth / 2
        // 网格 (0, 0) 落在「占地菱形的左角 + 顶面高度」：
        // 横坐标取左角（x0, y0+depth），纵坐标取上角（x0, y0）。
        let leftCorner = IsoPrimitives.pixel(
            WorldPoint(x: x0, y: y0 + depth),
            z: topZ,
            camera: camera
        )
        let topCorner = IsoPrimitives.pixel(
            WorldPoint(x: x0, y: y0),
            z: topZ,
            camera: camera
        )
        sprite.draw(
            into: &canvas,
            at: PixelPoint(x: leftCorner.x, y: topCorner.y),
            overrides: overrides
        )
    }
}
