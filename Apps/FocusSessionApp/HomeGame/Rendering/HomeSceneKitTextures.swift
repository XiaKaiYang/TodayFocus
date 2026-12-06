import AppKit
import CoreGraphics
import Foundation

enum HomeSceneKitTextures {
    // MARK: - Wood Floor (Oak Planks with Seams and Subtle Grain)
    static func woodFloor(size: CGSize = CGSize(width: 512, height: 512)) -> NSImage {
        let image = NSImage(size: size)
        image.lockFocus()
        guard let ctx = NSGraphicsContext.current?.cgContext else {
            image.unlockFocus()
            return image
        }

        ctx.setFillColor(CGColor(srgbRed: 0.82, green: 0.67, blue: 0.49, alpha: 1.0))
        ctx.fill(CGRect(origin: .zero, size: size))

        let plankHeight: CGFloat = 32
        let plankRows = Int(size.height / plankHeight)

        for row in 0..<plankRows {
            let y = CGFloat(row) * plankHeight
            let seed = row * 19

            let stagger = CGFloat((seed * 73) % Int(size.width * 0.4))
            let plankWidth1 = (size.width * 0.48) + CGFloat(seed % 35) - stagger
            let clampedW1 = max(plankWidth1, 80)
            let clampedW2 = size.width - clampedW1

            let rects = [
                CGRect(x: 0, y: y, width: clampedW1, height: plankHeight),
                CGRect(x: clampedW1, y: y, width: clampedW2, height: plankHeight)
            ]

            for (idx, rect) in rects.enumerated() {
                let toneShift = CGFloat(((seed + idx * 37) % 17) - 8) / 220.0
                ctx.setFillColor(CGColor(
                    srgbRed: 0.82 + toneShift,
                    green: 0.67 + toneShift * 0.85,
                    blue: 0.49 + toneShift * 0.65,
                    alpha: 1.0
                ))
                ctx.fill(rect)

                // Fine wood grain lines
                ctx.setStrokeColor(CGColor(srgbRed: 0.70, green: 0.54, blue: 0.36, alpha: 0.30))
                ctx.setLineWidth(1.0)
                for grain in 1...3 {
                    let gy = y + CGFloat(grain) * (plankHeight / 4.0)
                    ctx.move(to: CGPoint(x: rect.minX, y: gy))
                    ctx.addLine(to: CGPoint(x: rect.maxX, y: gy))
                    ctx.strokePath()
                }

                // Plank edge groove
                ctx.setStrokeColor(CGColor(srgbRed: 0.44, green: 0.32, blue: 0.20, alpha: 0.60))
                ctx.setLineWidth(1.2)
                ctx.stroke(rect)
            }
        }

        image.unlockFocus()
        return image
    }

    // MARK: - Brick Fireplace
    static func brickFireplace(size: CGSize = CGSize(width: 256, height: 256)) -> NSImage {
        let image = NSImage(size: size)
        image.lockFocus()
        guard let ctx = NSGraphicsContext.current?.cgContext else {
            image.unlockFocus()
            return image
        }

        ctx.setFillColor(CGColor(srgbRed: 0.40, green: 0.38, blue: 0.36, alpha: 1.0))
        ctx.fill(CGRect(origin: .zero, size: size))

        let brickHeight: CGFloat = 18
        let brickWidth: CGFloat = 42
        let rows = Int(size.height / brickHeight) + 1

        for row in 0..<rows {
            let y = CGFloat(row) * brickHeight
            let offsetX = (row % 2 == 0) ? 0.0 : -(brickWidth / 2.0)
            let cols = Int(size.width / brickWidth) + 2

            for col in 0..<cols {
                let x = offsetX + CGFloat(col) * brickWidth
                let rect = CGRect(x: x + 1.5, y: y + 1.5, width: brickWidth - 3, height: brickHeight - 3)

                let varTone = CGFloat((((row * 13 + col * 29) % 20) - 10)) / 170.0
                ctx.setFillColor(CGColor(
                    srgbRed: 0.66 + varTone,
                    green: 0.40 + varTone * 0.8,
                    blue: 0.33 + varTone * 0.7,
                    alpha: 1.0
                ))
                ctx.fill(rect)

                ctx.setStrokeColor(CGColor(srgbRed: 0.78, green: 0.55, blue: 0.45, alpha: 0.35))
                ctx.setLineWidth(1.0)
                ctx.move(to: CGPoint(x: rect.minX + 1, y: rect.maxY - 1))
                ctx.addLine(to: CGPoint(x: rect.maxX - 1, y: rect.maxY - 1))
                ctx.strokePath()
            }
        }

        image.unlockFocus()
        return image
    }

    // MARK: - Round Rug (Concentric Ring Pattern)
    static func roundRug(size: CGSize = CGSize(width: 512, height: 512)) -> NSImage {
        let image = NSImage(size: size)
        image.lockFocus()
        guard let ctx = NSGraphicsContext.current?.cgContext else {
            image.unlockFocus()
            return image
        }

        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        let maxRadius = size.width / 2 - 8

        let rings: [(radiusRatio: CGFloat, color: (r: CGFloat, g: CGFloat, b: CGFloat))] = [
            (1.00, (0.42, 0.28, 0.24)),
            (0.92, (0.28, 0.46, 0.35)),
            (0.80, (0.88, 0.44, 0.32)),
            (0.68, (0.92, 0.78, 0.42)),
            (0.55, (0.34, 0.54, 0.42)),
            (0.42, (0.95, 0.92, 0.84))
        ]

        for ring in rings {
            let r = maxRadius * ring.radiusRatio
            ctx.setFillColor(CGColor(srgbRed: ring.color.r, green: ring.color.g, blue: ring.color.b, alpha: 1.0))
            ctx.fillEllipse(in: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2))
        }

        let stitchRadius = maxRadius * 0.86
        let stitchCount = 36
        ctx.setFillColor(CGColor(srgbRed: 0.98, green: 0.95, blue: 0.88, alpha: 0.9))
        for i in 0..<stitchCount {
            let angle = (CGFloat(i) / CGFloat(stitchCount)) * CGFloat.pi * 2
            let sx = center.x + cos(angle) * stitchRadius
            let sy = center.y + sin(angle) * stitchRadius
            ctx.fillEllipse(in: CGRect(x: sx - 3, y: sy - 3, width: 6, height: 6))
        }

        image.unlockFocus()
        return image
    }

    // MARK: - Bed Quilt (Checkered Pattern)
    static func bedQuilt(size: CGSize = CGSize(width: 256, height: 256), isBlue: Bool = true) -> NSImage {
        let image = NSImage(size: size)
        image.lockFocus()
        guard let ctx = NSGraphicsContext.current?.cgContext else {
            image.unlockFocus()
            return image
        }

        let gridSize: CGFloat = 32
        let cols = Int(size.width / gridSize)
        let rows = Int(size.height / gridSize)

        for r in 0..<rows {
            for c in 0..<cols {
                let rect = CGRect(x: CGFloat(c) * gridSize, y: CGFloat(r) * gridSize, width: gridSize, height: gridSize)
                let isLight = (r + c) % 2 == 0

                if isBlue {
                    if isLight {
                        ctx.setFillColor(CGColor(srgbRed: 0.76, green: 0.86, blue: 0.92, alpha: 1.0))
                    } else {
                        ctx.setFillColor(CGColor(srgbRed: 0.52, green: 0.68, blue: 0.78, alpha: 1.0))
                    }
                } else {
                    if isLight {
                        ctx.setFillColor(CGColor(srgbRed: 0.88, green: 0.58, blue: 0.50, alpha: 1.0))
                    } else {
                        ctx.setFillColor(CGColor(srgbRed: 0.42, green: 0.62, blue: 0.52, alpha: 1.0))
                    }
                }
                ctx.fill(rect)

                ctx.setStrokeColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.3))
                ctx.setLineWidth(1.0)
                ctx.stroke(rect.insetBy(dx: 1, dy: 1))
            }
        }

        image.unlockFocus()
        return image
    }

    // MARK: - Panoramic Window Scenery (Anime countryside fields / Starry night)
    static func windowScenery(size: CGSize = CGSize(width: 512, height: 384), isNight: Bool) -> NSImage {
        let image = NSImage(size: size)
        image.lockFocus()
        guard let ctx = NSGraphicsContext.current?.cgContext else {
            image.unlockFocus()
            return image
        }

        let colorSpace = CGColorSpaceCreateDeviceRGB()

        if isNight {
            let skyColors = [
                CGColor(srgbRed: 0.05, green: 0.07, blue: 0.16, alpha: 1.0),
                CGColor(srgbRed: 0.10, green: 0.14, blue: 0.30, alpha: 1.0),
                CGColor(srgbRed: 0.18, green: 0.16, blue: 0.34, alpha: 1.0)
            ] as CFArray

            if let grad = CGGradient(colorsSpace: colorSpace, colors: skyColors, locations: [0.0, 0.65, 1.0]) {
                ctx.drawLinearGradient(grad, start: CGPoint(x: 0, y: size.height), end: CGPoint(x: 0, y: 0), options: [])
            }

            ctx.setFillColor(CGColor(srgbRed: 0.08, green: 0.10, blue: 0.20, alpha: 1.0))
            let path = CGMutablePath()
            path.move(to: CGPoint(x: 0, y: 0))
            path.addLine(to: CGPoint(x: 0, y: 90))
            path.addLine(to: CGPoint(x: 120, y: 155))
            path.addLine(to: CGPoint(x: 230, y: 110))
            path.addLine(to: CGPoint(x: 340, y: 170))
            path.addLine(to: CGPoint(x: 430, y: 125))
            path.addLine(to: CGPoint(x: 512, y: 160))
            path.addLine(to: CGPoint(x: 512, y: 0))
            path.closeSubpath()
            ctx.addPath(path)
            ctx.fillPath()

            ctx.setFillColor(CGColor(srgbRed: 1.0, green: 0.96, blue: 0.82, alpha: 0.98))
            let moonRect = CGRect(x: size.width * 0.72, y: size.height * 0.68, width: 44, height: 44)
            ctx.fillEllipse(in: moonRect)
            ctx.setFillColor(CGColor(srgbRed: 0.06, green: 0.09, blue: 0.20, alpha: 1.0))
            ctx.fillEllipse(in: moonRect.offsetBy(dx: -11, dy: 5))

            ctx.setFillColor(CGColor(srgbRed: 1.0, green: 0.95, blue: 0.80, alpha: 0.14))
            ctx.fillEllipse(in: moonRect.insetBy(dx: -18, dy: -18))

            let stars: [(CGFloat, CGFloat, CGFloat)] = [
                (0.12, 0.85, 2.5), (0.24, 0.78, 1.8), (0.38, 0.89, 3.0),
                (0.50, 0.80, 2.0), (0.60, 0.92, 1.8), (0.86, 0.84, 2.4),
                (0.18, 0.65, 1.5), (0.32, 0.60, 2.2), (0.44, 0.70, 1.8),
                (0.78, 0.58, 2.0), (0.92, 0.72, 1.6)
            ]
            for (sx, sy, sr) in stars {
                ctx.setFillColor(CGColor(srgbRed: 1.0, green: 1.0, blue: 0.92, alpha: 0.9))
                ctx.fillEllipse(in: CGRect(x: size.width * sx, y: size.height * sy, width: sr, height: sr))
            }

            for i in 0..<28 {
                let lx = CGFloat(i * 18 + 7)
                let ly = CGFloat(25 + (i * 13) % 45)
                let tone = (i % 3 == 0) ? (r: 1.0, g: 0.82, b: 0.42) : (r: 0.98, g: 0.60, b: 0.35)
                ctx.setFillColor(CGColor(srgbRed: tone.r, green: tone.g, blue: tone.b, alpha: 0.75))
                ctx.fillEllipse(in: CGRect(x: lx, y: ly, width: 3, height: 3))
            }
        } else {
            let dayColors = [
                CGColor(srgbRed: 0.28, green: 0.58, blue: 0.90, alpha: 1.0),
                CGColor(srgbRed: 0.62, green: 0.82, blue: 0.98, alpha: 1.0),
                CGColor(srgbRed: 0.90, green: 0.96, blue: 1.00, alpha: 1.0)
            ] as CFArray

            if let grad = CGGradient(colorsSpace: colorSpace, colors: dayColors, locations: [0.0, 0.6, 1.0]) {
                ctx.drawLinearGradient(grad, start: CGPoint(x: 0, y: size.height), end: CGPoint(x: 0, y: 0), options: [])
            }

            // Radiant warm sun in the upper left
            let sunCenter = CGPoint(x: size.width * 0.22, y: size.height * 0.82)
            let sunGlow = CGColor(srgbRed: 1.0, green: 0.95, blue: 0.70, alpha: 0.25)
            ctx.setFillColor(sunGlow)
            ctx.fillEllipse(in: CGRect(x: sunCenter.x - 70, y: sunCenter.y - 70, width: 140, height: 140))
            let sunCore = CGColor(srgbRed: 1.0, green: 0.98, blue: 0.90, alpha: 0.95)
            ctx.setFillColor(sunCore)
            ctx.fillEllipse(in: CGRect(x: sunCenter.x - 28, y: sunCenter.y - 28, width: 56, height: 56))

            let cloudMat = CGColor(srgbRed: 0.92, green: 0.94, blue: 0.98, alpha: 0.65)
            let cloudWhite = CGColor(srgbRed: 1.0, green: 1.0, blue: 1.0, alpha: 0.95)

            ctx.setFillColor(cloudMat)
            ctx.fillEllipse(in: CGRect(x: 35, y: 155, width: 180, height: 95))
            ctx.fillEllipse(in: CGRect(x: 230, y: 175, width: 220, height: 110))

            ctx.setFillColor(cloudWhite)
            ctx.fillEllipse(in: CGRect(x: 55, y: 170, width: 140, height: 85))
            ctx.fillEllipse(in: CGRect(x: 95, y: 195, width: 85, height: 75))
            ctx.fillEllipse(in: CGRect(x: 250, y: 190, width: 175, height: 95))
            ctx.fillEllipse(in: CGRect(x: 310, y: 220, width: 105, height: 80))

            ctx.setFillColor(CGColor(srgbRed: 0.48, green: 0.62, blue: 0.78, alpha: 0.85))
            let mtnPath = CGMutablePath()
            mtnPath.move(to: CGPoint(x: 0, y: 0))
            mtnPath.addLine(to: CGPoint(x: 0, y: 95))
            mtnPath.addLine(to: CGPoint(x: 130, y: 170))
            mtnPath.addLine(to: CGPoint(x: 260, y: 120))
            mtnPath.addLine(to: CGPoint(x: 380, y: 185))
            mtnPath.addLine(to: CGPoint(x: 512, y: 130))
            mtnPath.addLine(to: CGPoint(x: 512, y: 0))
            mtnPath.closeSubpath()
            ctx.addPath(mtnPath)
            ctx.fillPath()

            ctx.setFillColor(CGColor(srgbRed: 0.40, green: 0.68, blue: 0.32, alpha: 1.0))
            ctx.fillEllipse(in: CGRect(x: -40, y: -45, width: size.width * 0.75, height: 145))

            ctx.setFillColor(CGColor(srgbRed: 0.32, green: 0.58, blue: 0.24, alpha: 1.0))
            ctx.fillEllipse(in: CGRect(x: size.width * 0.30, y: -55, width: size.width * 0.85, height: 155))

            ctx.setFillColor(CGColor(srgbRed: 0.22, green: 0.44, blue: 0.18, alpha: 1.0))
            for i in 0..<12 {
                let tx = CGFloat(40 + i * 40)
                let ty = CGFloat(60 + (i * 17) % 25)
                ctx.fillEllipse(in: CGRect(x: tx, y: ty, width: 14, height: 22))
            }
        }

        image.unlockFocus()
        return image
    }

    // MARK: - Student Corkboard (Timetable, Sticky Notes, Photos)
    static func corkboard(size: CGSize = CGSize(width: 320, height: 220)) -> NSImage {
        let image = NSImage(size: size)
        image.lockFocus()
        guard let ctx = NSGraphicsContext.current?.cgContext else {
            image.unlockFocus()
            return image
        }

        ctx.setFillColor(CGColor(srgbRed: 0.78, green: 0.62, blue: 0.44, alpha: 1.0))
        ctx.fill(CGRect(origin: .zero, size: size))

        ctx.setFillColor(CGColor(srgbRed: 0.65, green: 0.50, blue: 0.35, alpha: 0.45))
        for i in 0..<80 {
            let fx = CGFloat((i * 47) % Int(size.width))
            let fy = CGFloat((i * 31) % Int(size.height))
            ctx.fill(CGRect(x: fx, y: fy, width: 3, height: 2))
        }

        ctx.setStrokeColor(CGColor(srgbRed: 0.42, green: 0.28, blue: 0.16, alpha: 1.0))
        ctx.setLineWidth(8.0)
        ctx.stroke(CGRect(origin: .zero, size: size))

        let scheduleRect = CGRect(x: 20, y: 35, width: 120, height: 145)
        ctx.setFillColor(CGColor(srgbRed: 0.98, green: 0.98, blue: 0.95, alpha: 1.0))
        ctx.fill(scheduleRect)

        ctx.setStrokeColor(CGColor(srgbRed: 0.75, green: 0.80, blue: 0.85, alpha: 0.8))
        ctx.setLineWidth(1.0)
        for row in 1...6 {
            let gy = scheduleRect.minY + CGFloat(row) * 20
            ctx.move(to: CGPoint(x: scheduleRect.minX + 4, y: gy))
            ctx.addLine(to: CGPoint(x: scheduleRect.maxX - 4, y: gy))
            ctx.strokePath()
        }

        ctx.setFillColor(CGColor(srgbRed: 0.92, green: 0.25, blue: 0.25, alpha: 1.0))
        ctx.fillEllipse(in: CGRect(x: scheduleRect.midX - 4, y: scheduleRect.maxY - 7, width: 8, height: 8))

        let sticky1 = CGRect(x: 160, y: 110, width: 65, height: 65)
        ctx.setFillColor(CGColor(srgbRed: 1.0, green: 0.95, blue: 0.55, alpha: 1.0))
        ctx.fill(sticky1)
        ctx.setFillColor(CGColor(srgbRed: 0.25, green: 0.55, blue: 0.90, alpha: 1.0))
        ctx.fillEllipse(in: CGRect(x: sticky1.midX - 3, y: sticky1.maxY - 5, width: 6, height: 6))

        let sticky2 = CGRect(x: 235, y: 95, width: 65, height: 65)
        ctx.setFillColor(CGColor(srgbRed: 1.0, green: 0.75, blue: 0.82, alpha: 1.0))
        ctx.fill(sticky2)
        ctx.setFillColor(CGColor(srgbRed: 0.35, green: 0.75, blue: 0.35, alpha: 1.0))
        ctx.fillEllipse(in: CGRect(x: sticky2.midX - 3, y: sticky2.maxY - 5, width: 6, height: 6))

        let polaroid = CGRect(x: 175, y: 22, width: 80, height: 75)
        ctx.setFillColor(CGColor(srgbRed: 0.98, green: 0.98, blue: 0.98, alpha: 1.0))
        ctx.fill(polaroid)

        let photoArea = CGRect(x: polaroid.minX + 6, y: polaroid.minY + 16, width: polaroid.width - 12, height: polaroid.height - 22)
        ctx.setFillColor(CGColor(srgbRed: 0.42, green: 0.65, blue: 0.82, alpha: 1.0))
        ctx.fill(photoArea)

        ctx.setFillColor(CGColor(srgbRed: 0.92, green: 0.75, blue: 0.25, alpha: 1.0))
        ctx.fillEllipse(in: CGRect(x: polaroid.midX - 3, y: polaroid.maxY - 5, width: 6, height: 6))

        image.unlockFocus()
        return image
    }

    // MARK: - Delivery Cardboard Box Texture
    static func cardboardBox(size: CGSize = CGSize(width: 256, height: 256)) -> NSImage {
        let image = NSImage(size: size)
        image.lockFocus()
        guard let ctx = NSGraphicsContext.current?.cgContext else {
            image.unlockFocus()
            return image
        }

        ctx.setFillColor(CGColor(srgbRed: 0.75, green: 0.58, blue: 0.40, alpha: 1.0))
        ctx.fill(CGRect(origin: .zero, size: size))

        ctx.setFillColor(CGColor(srgbRed: 0.62, green: 0.46, blue: 0.30, alpha: 0.85))
        ctx.fill(CGRect(x: 0, y: size.height / 2 - 16, width: size.width, height: 32))

        let labelRect = CGRect(x: 35, y: 35, width: 85, height: 60)
        ctx.setFillColor(CGColor(srgbRed: 0.96, green: 0.96, blue: 0.95, alpha: 1.0))
        ctx.fill(labelRect)

        ctx.setFillColor(CGColor(srgbRed: 0.15, green: 0.15, blue: 0.15, alpha: 1.0))
        for b in 0..<12 {
            let bx = labelRect.minX + 8 + CGFloat(b * 6)
            let bw: CGFloat = (b % 3 == 0) ? 3.0 : 1.5
            ctx.fill(CGRect(x: bx, y: labelRect.minY + 8, width: bw, height: 22))
        }

        ctx.setStrokeColor(CGColor(srgbRed: 0.45, green: 0.32, blue: 0.20, alpha: 0.9))
        ctx.setLineWidth(2.0)
        ctx.move(to: CGPoint(x: size.width - 55, y: 70))
        ctx.addLine(to: CGPoint(x: size.width - 55, y: 40))
        ctx.move(to: CGPoint(x: size.width - 62, y: 58))
        ctx.addLine(to: CGPoint(x: size.width - 55, y: 70))
        ctx.addLine(to: CGPoint(x: size.width - 48, y: 58))
        ctx.strokePath()

        image.unlockFocus()
        return image
    }

    // MARK: - Laptop Screen (Active IDE / Code & Task Window)
    static func laptopScreen(size: CGSize = CGSize(width: 256, height: 160)) -> NSImage {
        let image = NSImage(size: size)
        image.lockFocus()
        guard let ctx = NSGraphicsContext.current?.cgContext else {
            image.unlockFocus()
            return image
        }

        ctx.setFillColor(CGColor(srgbRed: 0.12, green: 0.14, blue: 0.18, alpha: 1.0))
        ctx.fill(CGRect(origin: .zero, size: size))

        ctx.setFillColor(CGColor(srgbRed: 0.18, green: 0.20, blue: 0.26, alpha: 1.0))
        ctx.fill(CGRect(x: 0, y: size.height - 18, width: size.width, height: 18))

        ctx.setFillColor(CGColor(srgbRed: 0.95, green: 0.35, blue: 0.35, alpha: 1.0))
        ctx.fillEllipse(in: CGRect(x: 8, y: size.height - 13, width: 8, height: 8))
        ctx.setFillColor(CGColor(srgbRed: 0.95, green: 0.75, blue: 0.25, alpha: 1.0))
        ctx.fillEllipse(in: CGRect(x: 22, y: size.height - 13, width: 8, height: 8))
        ctx.setFillColor(CGColor(srgbRed: 0.35, green: 0.85, blue: 0.45, alpha: 1.0))
        ctx.fillEllipse(in: CGRect(x: 36, y: size.height - 13, width: 8, height: 8))

        let lineColors: [CGColor] = [
            CGColor(srgbRed: 0.88, green: 0.45, blue: 0.78, alpha: 0.9),
            CGColor(srgbRed: 0.42, green: 0.75, blue: 0.95, alpha: 0.9),
            CGColor(srgbRed: 0.95, green: 0.82, blue: 0.45, alpha: 0.9),
            CGColor(srgbRed: 0.52, green: 0.85, blue: 0.55, alpha: 0.9),
            CGColor(srgbRed: 0.92, green: 0.92, blue: 0.92, alpha: 0.8)
        ]

        for i in 0..<8 {
            let ly = size.height - 35 - CGFloat(i * 14)
            let indent = CGFloat((i % 3) * 16) + 12
            let lw = CGFloat(60 + (i * 37) % 110)
            ctx.setFillColor(lineColors[i % lineColors.count])
            ctx.fill(CGRect(x: indent, y: ly, width: lw, height: 6))
        }

        ctx.setFillColor(CGColor(srgbRed: 0.42, green: 0.75, blue: 0.95, alpha: 1.0))
        ctx.fill(CGRect(x: 125, y: size.height - 35 - CGFloat(7 * 14), width: 3, height: 8))

        image.unlockFocus()
        return image
    }

    // MARK: - Wall Anime Poster / Landscape Art
    static func wallPoster(size: CGSize = CGSize(width: 200, height: 280)) -> NSImage {
        let image = NSImage(size: size)
        image.lockFocus()
        guard let ctx = NSGraphicsContext.current?.cgContext else {
            image.unlockFocus()
            return image
        }

        ctx.setFillColor(CGColor(srgbRed: 0.98, green: 0.98, blue: 0.98, alpha: 1.0))
        ctx.fill(CGRect(origin: .zero, size: size))

        let innerRect = CGRect(x: 8, y: 8, width: size.width - 16, height: size.height - 16)

        let colors = [
            CGColor(srgbRed: 0.15, green: 0.10, blue: 0.32, alpha: 1.0),
            CGColor(srgbRed: 0.75, green: 0.25, blue: 0.55, alpha: 1.0),
            CGColor(srgbRed: 0.98, green: 0.65, blue: 0.32, alpha: 1.0)
        ] as CFArray
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        if let grad = CGGradient(colorsSpace: colorSpace, colors: colors, locations: [0.0, 0.6, 1.0]) {
            ctx.drawLinearGradient(grad, start: CGPoint(x: 0, y: innerRect.maxY), end: CGPoint(x: 0, y: innerRect.minY), options: [])
        }

        ctx.setFillColor(CGColor(srgbRed: 1.0, green: 0.95, blue: 0.65, alpha: 0.95))
        ctx.fillEllipse(in: CGRect(x: innerRect.midX - 35, y: innerRect.midY - 20, width: 70, height: 70))

        image.unlockFocus()
        return image
    }

    // MARK: - Volumetric Sunbeam Light Shaft Texture
    static func sunbeamGradient(isNight: Bool, size: CGSize = CGSize(width: 256, height: 512)) -> NSImage {
        let image = NSImage(size: size)
        image.lockFocus()
        guard let ctx = NSGraphicsContext.current?.cgContext else {
            image.unlockFocus()
            return image
        }
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let colors = isNight ? [
            CGColor(srgbRed: 0.65, green: 0.82, blue: 1.0, alpha: 0.22),
            CGColor(srgbRed: 0.50, green: 0.70, blue: 0.95, alpha: 0.08),
            CGColor(srgbRed: 0.40, green: 0.60, blue: 0.90, alpha: 0.0)
        ] as CFArray : [
            CGColor(srgbRed: 1.0, green: 0.97, blue: 0.85, alpha: 0.32),
            CGColor(srgbRed: 1.0, green: 0.92, blue: 0.72, alpha: 0.12),
            CGColor(srgbRed: 1.0, green: 0.88, blue: 0.60, alpha: 0.0)
        ] as CFArray

        if let grad = CGGradient(colorsSpace: colorSpace, colors: colors, locations: [0.0, 0.50, 1.0]) {
            ctx.drawLinearGradient(grad, start: CGPoint(x: 0, y: size.height), end: CGPoint(x: 0, y: 0), options: [])
        }

        image.unlockFocus()
        return image
    }

    // MARK: - Sunlight Floor Splash Pool
    static func sunbeamFloorSplash(isNight: Bool, size: CGSize = CGSize(width: 512, height: 384)) -> NSImage {
        let image = NSImage(size: size)
        image.lockFocus()
        guard let ctx = NSGraphicsContext.current?.cgContext else {
            image.unlockFocus()
            return image
        }
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let colors = isNight ? [
            CGColor(srgbRed: 0.55, green: 0.75, blue: 1.0, alpha: 0.26),
            CGColor(srgbRed: 0.45, green: 0.65, blue: 0.95, alpha: 0.12),
            CGColor(srgbRed: 0.40, green: 0.60, blue: 0.90, alpha: 0.0)
        ] as CFArray : [
            CGColor(srgbRed: 1.0, green: 0.97, blue: 0.82, alpha: 0.52),
            CGColor(srgbRed: 1.0, green: 0.92, blue: 0.70, alpha: 0.28),
            CGColor(srgbRed: 1.0, green: 0.85, blue: 0.55, alpha: 0.0)
        ] as CFArray

        if let grad = CGGradient(colorsSpace: colorSpace, colors: colors, locations: [0.0, 0.52, 1.0]) {
            ctx.drawRadialGradient(
                grad,
                startCenter: CGPoint(x: size.width * 0.5, y: size.height * 0.5),
                startRadius: 0,
                endCenter: CGPoint(x: size.width * 0.5, y: size.height * 0.5),
                endRadius: size.width * 0.5,
                options: []
            )
        }

        image.unlockFocus()
        return image
    }

    // MARK: - Dorm Mini-Fridge Door (Sage-gray finish with colorful memo magnets & stickers)
    static func miniFridgeDoor(size: CGSize = CGSize(width: 256, height: 320)) -> NSImage {
        let image = NSImage(size: size)
        image.lockFocus()
        guard let ctx = NSGraphicsContext.current?.cgContext else {
            image.unlockFocus()
            return image
        }

        // Appliance body: sleek matte sage-gray metal
        ctx.setFillColor(CGColor(srgbRed: 0.85, green: 0.88, blue: 0.87, alpha: 1.0))
        ctx.fill(CGRect(origin: .zero, size: size))

        // Freezer divider seam line
        ctx.setStrokeColor(CGColor(srgbRed: 0.65, green: 0.68, blue: 0.67, alpha: 0.8))
        ctx.setLineWidth(2.5)
        ctx.move(to: CGPoint(x: 10, y: size.height * 0.72))
        ctx.addLine(to: CGPoint(x: size.width - 10, y: size.height * 0.72))
        ctx.strokePath()

        // Pocket door handles
        ctx.setFillColor(CGColor(srgbRed: 0.35, green: 0.37, blue: 0.36, alpha: 1.0))
        ctx.fill(CGRect(x: size.width - 32, y: size.height * 0.76, width: 14, height: 38))
        ctx.fill(CGRect(x: size.width - 32, y: size.height * 0.45, width: 14, height: 50))

        // Cute colorful memo magnets
        let magnets: [(CGRect, (CGFloat, CGFloat, CGFloat))] = [
            (CGRect(x: 35, y: size.height * 0.52, width: 36, height: 42), (0.98, 0.82, 0.35)), // Yellow sticky note
            (CGRect(x: 85, y: size.height * 0.55, width: 42, height: 36), (0.95, 0.45, 0.52)), // Coral memo
            (CGRect(x: 140, y: size.height * 0.48, width: 32, height: 32), (0.35, 0.72, 0.88)), // Blue circle magnet
            (CGRect(x: 50, y: size.height * 0.78, width: 28, height: 28), (0.45, 0.78, 0.42))  // Green clover sticker
        ]

        for (rect, color) in magnets {
            ctx.setFillColor(CGColor(srgbRed: color.0, green: color.1, blue: color.2, alpha: 0.95))
            ctx.fill(rect)
        }

        image.unlockFocus()
        return image
    }

    // MARK: - My Dream Setup: Left Display (Dark Pro Code IDE)
    static func leftMonitorScreen(theme: DreamSetupTheme = .cyberpunk, size: CGSize = CGSize(width: 384, height: 216)) -> NSImage {
        let image = NSImage(size: size)
        image.lockFocus()
        guard let ctx = NSGraphicsContext.current?.cgContext else {
            image.unlockFocus()
            return image
        }

        let pColor = theme.primaryColor
        let sColor = theme.secondaryColor

        // 1. Base editor dark background
        ctx.setFillColor(CGColor(srgbRed: 0.08, green: 0.09, blue: 0.12, alpha: 1.0))
        ctx.fill(CGRect(origin: .zero, size: size))

        // 2. Activity bar on far left
        ctx.setFillColor(CGColor(srgbRed: 0.05, green: 0.06, blue: 0.08, alpha: 1.0))
        ctx.fill(CGRect(x: 0, y: 0, width: 22, height: size.height))
        // Activity icons
        ctx.setFillColor(pColor.withAlphaComponent(0.8).cgColor)
        ctx.fill(CGRect(x: 5, y: size.height - 24, width: 12, height: 12))
        ctx.setFillColor(CGColor(srgbRed: 0.40, green: 0.44, blue: 0.52, alpha: 1.0))
        ctx.fill(CGRect(x: 5, y: size.height - 44, width: 12, height: 12))
        ctx.fill(CGRect(x: 5, y: size.height - 64, width: 12, height: 12))

        // 3. Explorer sidebar
        ctx.setFillColor(CGColor(srgbRed: 0.09, green: 0.10, blue: 0.14, alpha: 1.0))
        ctx.fill(CGRect(x: 22, y: 0, width: 68, height: size.height))
        // Folder / File lines
        for f in 0..<8 {
            let fy = size.height - 30 - CGFloat(f) * 14
            ctx.setFillColor(f == 2 ? pColor.cgColor : CGColor(srgbRed: 0.45, green: 0.50, blue: 0.60, alpha: 0.8))
            ctx.fill(CGRect(x: 28 + CGFloat((f % 3) * 6), y: fy, width: CGFloat(30 + ((f * 13) % 20)), height: 5))
        }

        // 4. Editor Tab bar
        ctx.setFillColor(CGColor(srgbRed: 0.12, green: 0.13, blue: 0.18, alpha: 1.0))
        ctx.fill(CGRect(x: 90, y: size.height - 24, width: size.width - 90, height: 24))
        // Active tab
        ctx.setFillColor(CGColor(srgbRed: 0.15, green: 0.17, blue: 0.23, alpha: 1.0))
        ctx.fill(CGRect(x: 90, y: size.height - 24, width: 85, height: 24))
        // Active tab indicator line
        ctx.setFillColor(pColor.cgColor)
        ctx.fill(CGRect(x: 90, y: size.height - 2, width: 85, height: 2))

        // 5. Line numbers column
        ctx.setFillColor(CGColor(srgbRed: 0.10, green: 0.11, blue: 0.15, alpha: 1.0))
        ctx.fill(CGRect(x: 90, y: 22, width: 24, height: size.height - 46))

        // 6. Syntax highlighted code lines
        let codeColors: [CGColor] = [
            sColor.cgColor, // Keywords (Magenta/Purple)
            pColor.cgColor, // Functions/Variables (Cyan/Green)
            CGColor(srgbRed: 0.98, green: 0.82, blue: 0.40, alpha: 1.0), // Types
            CGColor(srgbRed: 0.45, green: 0.88, blue: 0.55, alpha: 1.0), // Strings
            CGColor(srgbRed: 0.45, green: 0.50, blue: 0.62, alpha: 0.85)  // Comments
        ]

        for line in 0..<11 {
            let ly = size.height - 42 - CGFloat(line) * 13
            let indent = CGFloat(((line * 37) % 4) * 14)
            let lineW = CGFloat(45 + ((line * 67) % 95))

            let c = codeColors[line % codeColors.count]
            ctx.setFillColor(c)
            ctx.fill(CGRect(x: 120 + indent, y: ly, width: lineW, height: 6))

            if line % 3 == 0 {
                ctx.setFillColor(codeColors[(line + 2) % codeColors.count])
                ctx.fill(CGRect(x: 120 + indent + lineW + 6, y: ly, width: 32, height: 6))
            }
        }

        // 7. Integrated Terminal pane at bottom
        ctx.setFillColor(CGColor(srgbRed: 0.06, green: 0.07, blue: 0.10, alpha: 1.0))
        ctx.fill(CGRect(x: 90, y: 0, width: size.width - 90, height: 22))
        ctx.setFillColor(pColor.cgColor)
        ctx.fill(CGRect(x: 96, y: 8, width: 6, height: 6)) // Terminal prompt icon
        ctx.setFillColor(CGColor(srgbRed: 0.65, green: 0.70, blue: 0.80, alpha: 0.9))
        ctx.fill(CGRect(x: 108, y: 8, width: 85, height: 6)) // Terminal output text

        image.unlockFocus()
        return image
    }

    // MARK: - My Dream Setup: Right Display (Cyber Synthwave Wallpaper & HW Telemetry)
    static func rightMonitorScreen(theme: DreamSetupTheme = .cyberpunk, size: CGSize = CGSize(width: 384, height: 216)) -> NSImage {
        let image = NSImage(size: size)
        image.lockFocus()
        guard let ctx = NSGraphicsContext.current?.cgContext else {
            image.unlockFocus()
            return image
        }

        let pColor = theme.primaryColor
        let sColor = theme.secondaryColor

        // 1. Dark synthwave backdrop
        ctx.setFillColor(CGColor(srgbRed: 0.05, green: 0.05, blue: 0.09, alpha: 1.0))
        ctx.fill(CGRect(origin: .zero, size: size))

        // 2. Neon horizon gradient
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bgColors = [
            sColor.withAlphaComponent(0.40).cgColor,
            pColor.withAlphaComponent(0.20).cgColor,
            CGColor(srgbRed: 0.04, green: 0.05, blue: 0.08, alpha: 1.0)
        ] as CFArray
        if let grad = CGGradient(colorsSpace: colorSpace, colors: bgColors, locations: [0.0, 0.45, 1.0]) {
            ctx.drawLinearGradient(grad, start: CGPoint(x: 0, y: size.height), end: CGPoint(x: 0, y: 0), options: [])
        }

        // 3. Glowing Synthwave Sun with horizontal stripes
        let sunCenter = CGPoint(x: size.width * 0.42, y: size.height * 0.52)
        let sunR: CGFloat = 36.0
        ctx.setFillColor(sColor.cgColor)
        ctx.fillEllipse(in: CGRect(x: sunCenter.x - sunR, y: sunCenter.y - sunR, width: sunR * 2, height: sunR * 2))
        // Striped cutouts
        ctx.setFillColor(CGColor(srgbRed: 0.05, green: 0.05, blue: 0.09, alpha: 1.0))
        for s in 0..<4 {
            let sy = sunCenter.y - sunR + 10 + CGFloat(s) * 8
            ctx.fill(CGRect(x: sunCenter.x - sunR - 2, y: sy, width: sunR * 2 + 4, height: 2.5 + CGFloat(s) * 0.6))
        }

        // 4. Perspective Cyber Grid Lines (Landscape floor)
        ctx.setStrokeColor(pColor.withAlphaComponent(0.40).cgColor)
        ctx.setLineWidth(1.2)
        let horizonY: CGFloat = size.height * 0.32
        for g in 0..<6 {
            let gy = CGFloat(g) * (horizonY / 5.0)
            ctx.move(to: CGPoint(x: 0, y: gy))
            ctx.addLine(to: CGPoint(x: size.width, y: gy))
            ctx.strokePath()
        }
        // Vanishing perspective rays
        for r in 0..<9 {
            let rx = CGFloat(r) * (size.width / 8.0)
            ctx.move(to: CGPoint(x: rx, y: 0))
            ctx.addLine(to: CGPoint(x: sunCenter.x + (rx - size.width * 0.5) * 0.25, y: horizonY))
            ctx.strokePath()
        }

        // 5. Hardware Telemetry Gauges HUD (Top Right)
        let gaugeBaseX = size.width - 95
        let gaugeBaseY = size.height - 35
        for i in 0..<3 {
            let gx = gaugeBaseX + CGFloat(i) * 28
            // Outer ring
            ctx.setStrokeColor(CGColor(srgbRed: 0.25, green: 0.28, blue: 0.35, alpha: 0.6))
            ctx.setLineWidth(2.5)
            ctx.strokeEllipse(in: CGRect(x: gx - 10, y: gaugeBaseY - 10, width: 20, height: 20))

            // Value arc
            ctx.setStrokeColor((i == 0 ? pColor : (i == 1 ? sColor : pColor)).cgColor)
            ctx.setLineWidth(2.5)
            let arcPath = CGMutablePath()
            let sweep = CGFloat.pi * (1.1 + CGFloat(i) * 0.3)
            arcPath.addArc(center: CGPoint(x: gx, y: gaugeBaseY), radius: 10, startAngle: 0, endAngle: sweep, clockwise: false)
            ctx.addPath(arcPath)
            ctx.strokePath()
        }

        // 6. Audio Waveform Bars along right side
        for b in 0..<12 {
            let bx = size.width - 120 + CGFloat(b) * 9
            let bh = CGFloat(8 + ((b * 19 + 7) % 22))
            ctx.setFillColor(b % 2 == 0 ? pColor.cgColor : sColor.cgColor)
            ctx.fill(CGRect(x: bx, y: 15, width: 5, height: bh))
        }

        image.unlockFocus()
        return image
    }

    // MARK: - My Dream Setup: Dual Curved Gaming Displays (Code IDE + Cyber Synthwave Wallpaper)
    static func dualMonitorScreen(theme: DreamSetupTheme = .cyberpunk, size: CGSize = CGSize(width: 512, height: 256)) -> NSImage {
        let image = NSImage(size: size)
        image.lockFocus()
        guard let ctx = NSGraphicsContext.current?.cgContext else {
            image.unlockFocus()
            return image
        }

        let pColor = theme.primaryColor
        let sColor = theme.secondaryColor

        // 1. Overall Dark Display Glass
        ctx.setFillColor(CGColor(srgbRed: 0.06, green: 0.07, blue: 0.10, alpha: 1.0))
        ctx.fill(CGRect(origin: .zero, size: size))

        // Center Bezel Splitter (between left and right monitor)
        let halfW = size.width / 2
        let gap: CGFloat = 4.0

        let leftRect = CGRect(x: 4, y: 4, width: halfW - 6, height: size.height - 8)
        let rightRect = CGRect(x: halfW + 2, y: 4, width: halfW - 6, height: size.height - 8)

        // --- LEFT MONITOR: Dark Theme Pro IDE (VS Code / Xcode) ---
        ctx.setFillColor(CGColor(srgbRed: 0.11, green: 0.12, blue: 0.16, alpha: 1.0))
        ctx.fill(leftRect)

        // Title bar & Tab row
        ctx.setFillColor(CGColor(srgbRed: 0.16, green: 0.18, blue: 0.24, alpha: 1.0))
        ctx.fill(CGRect(x: leftRect.minX, y: leftRect.maxY - 20, width: leftRect.width, height: 20))
        // Window dots
        ctx.setFillColor(CGColor(srgbRed: 0.95, green: 0.35, blue: 0.35, alpha: 1.0))
        ctx.fillEllipse(in: CGRect(x: leftRect.minX + 8, y: leftRect.maxY - 14, width: 8, height: 8))
        ctx.setFillColor(CGColor(srgbRed: 0.95, green: 0.75, blue: 0.25, alpha: 1.0))
        ctx.fillEllipse(in: CGRect(x: leftRect.minX + 20, y: leftRect.maxY - 14, width: 8, height: 8))
        ctx.setFillColor(CGColor(srgbRed: 0.35, green: 0.85, blue: 0.45, alpha: 1.0))
        ctx.fillEllipse(in: CGRect(x: leftRect.minX + 32, y: leftRect.maxY - 14, width: 8, height: 8))

        // Line numbers column
        ctx.setFillColor(CGColor(srgbRed: 0.14, green: 0.15, blue: 0.20, alpha: 1.0))
        ctx.fill(CGRect(x: leftRect.minX, y: leftRect.minY + 16, width: 28, height: leftRect.height - 36))

        // Syntax highlighted code lines
        let codeColors: [CGColor] = [
            sColor.cgColor, // Keywords (Magenta/Purple)
            pColor.cgColor, // Functions/Variables (Cyan/Green)
            CGColor(srgbRed: 0.98, green: 0.82, blue: 0.40, alpha: 1.0), // Types (Yellow)
            CGColor(srgbRed: 0.45, green: 0.88, blue: 0.55, alpha: 1.0), // Strings (Emerald)
            CGColor(srgbRed: 0.50, green: 0.55, blue: 0.65, alpha: 0.85)  // Comments (Gray)
        ]

        for line in 0..<14 {
            let ly = leftRect.maxY - 34 - CGFloat(line) * 14
            let indent = CGFloat(((line * 37) % 4) * 16)
            let lineW = CGFloat(50 + ((line * 67) % 110))

            let c = codeColors[line % codeColors.count]
            ctx.setFillColor(c)
            ctx.fill(CGRect(x: leftRect.minX + 36 + indent, y: ly, width: lineW, height: 6))

            if line % 3 == 0 {
                // Secondary identifier on same line
                ctx.setFillColor(codeColors[(line + 2) % codeColors.count])
                ctx.fill(CGRect(x: leftRect.minX + 36 + indent + lineW + 6, y: ly, width: 35, height: 6))
            }
        }

        // IDE Status bar
        ctx.setFillColor(pColor.withAlphaComponent(0.85).cgColor)
        ctx.fill(CGRect(x: leftRect.minX, y: leftRect.minY, width: leftRect.width, height: 14))

        // --- RIGHT MONITOR: Cyberpunk Wallpaper + Hardware Monitor HUD ---
        ctx.setFillColor(CGColor(srgbRed: 0.08, green: 0.08, blue: 0.14, alpha: 1.0))
        ctx.fill(rightRect)

        // Neon horizon gradient
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bgColors = [
            sColor.withAlphaComponent(0.45).cgColor,
            pColor.withAlphaComponent(0.20).cgColor,
            CGColor(srgbRed: 0.04, green: 0.05, blue: 0.08, alpha: 1.0)
        ] as CFArray
        if let grad = CGGradient(colorsSpace: colorSpace, colors: bgColors, locations: [0.0, 0.45, 1.0]) {
            ctx.drawLinearGradient(grad, start: CGPoint(x: 0, y: rightRect.maxY), end: CGPoint(x: 0, y: rightRect.minY), options: [])
        }

        // Cyber Grid Lines on right monitor bottom
        ctx.setStrokeColor(pColor.withAlphaComponent(0.35).cgColor)
        ctx.setLineWidth(1.0)
        for g in 0..<5 {
            let gy = rightRect.minY + CGFloat(g) * 12
            ctx.move(to: CGPoint(x: rightRect.minX, y: gy))
            ctx.addLine(to: CGPoint(x: rightRect.maxX, y: gy))
            ctx.strokePath()
        }

        // Hardware Gauges (CPU, GPU, RAM) in top right
        let gaugeBaseX = rightRect.maxX - 70
        let gaugeBaseY = rightRect.maxY - 35
        for i in 0..<3 {
            let gx = gaugeBaseX + CGFloat(i) * 22
            ctx.setFillColor(CGColor(srgbRed: 0.18, green: 0.20, blue: 0.28, alpha: 0.8))
            ctx.fillEllipse(in: CGRect(x: gx - 8, y: gaugeBaseY - 8, width: 16, height: 16))
            ctx.setFillColor(i == 0 ? pColor.cgColor : sColor.cgColor)
            ctx.fillEllipse(in: CGRect(x: gx - 6, y: gaugeBaseY - 6, width: 12, height: 12))
        }

        image.unlockFocus()
        return image
    }

    // MARK: - My Dream Setup: Water-Cooled PC "Sea-View" Panoramic Glass Side Panel
    static func pcSideWindow(theme: DreamSetupTheme = .cyberpunk, size: CGSize = CGSize(width: 256, height: 320)) -> NSImage {
        let image = NSImage(size: size)
        image.lockFocus()
        guard let ctx = NSGraphicsContext.current?.cgContext else {
            image.unlockFocus()
            return image
        }

        let pColor = theme.primaryColor
        let sColor = theme.secondaryColor

        // Dark anodized chassis interior
        ctx.setFillColor(CGColor(srgbRed: 0.05, green: 0.06, blue: 0.09, alpha: 1.0))
        ctx.fill(CGRect(origin: .zero, size: size))

        // Motherboard subtle trace lines
        ctx.setStrokeColor(CGColor(srgbRed: 0.12, green: 0.15, blue: 0.22, alpha: 0.8))
        ctx.setLineWidth(1.5)
        for i in 0..<8 {
            let y = CGFloat(30 + i * 35)
            ctx.move(to: CGPoint(x: 20, y: y))
            ctx.addLine(to: CGPoint(x: size.width - 20, y: y + 10))
            ctx.strokePath()
        }

        // 1. Triple-Fan High-End GPU with RGB Logo
        let gpuRect = CGRect(x: 25, y: 70, width: size.width - 50, height: 55)
        ctx.setFillColor(CGColor(srgbRed: 0.12, green: 0.13, blue: 0.18, alpha: 1.0))
        ctx.fill(gpuRect)
        // RGB logo bar along GPU edge
        ctx.setFillColor(sColor.cgColor)
        ctx.fill(CGRect(x: 35, y: 115, width: 85, height: 6))
        // 3 GPU fan rings
        ctx.setStrokeColor(pColor.withAlphaComponent(0.6).cgColor)
        ctx.setLineWidth(2.0)
        for f in 0..<3 {
            let fx = CGFloat(48 + f * 55)
            ctx.strokeEllipse(in: CGRect(x: fx, y: 76, width: 42, height: 42))
        }

        // 2. Dual DDR5 RGB RAM Lightbars
        ctx.setFillColor(pColor.cgColor)
        ctx.fill(CGRect(x: 135, y: 160, width: 8, height: 65))
        ctx.fill(CGRect(x: 148, y: 160, width: 8, height: 65))

        // 3. AIO Liquid Cooler: CPU Round Pump Block with LCD Temp Display
        let pumpCenter = CGPoint(x: 85, y: 195)
        ctx.setFillColor(CGColor(srgbRed: 0.14, green: 0.15, blue: 0.20, alpha: 1.0))
        ctx.fillEllipse(in: CGRect(x: pumpCenter.x - 28, y: pumpCenter.y - 28, width: 56, height: 56))
        // Glowing LCD ring
        ctx.setStrokeColor(sColor.cgColor)
        ctx.setLineWidth(3.5)
        ctx.strokeEllipse(in: CGRect(x: pumpCenter.x - 24, y: pumpCenter.y - 24, width: 48, height: 48))
        // Temperature text center glow
        ctx.setFillColor(pColor.cgColor)
        ctx.fillEllipse(in: CGRect(x: pumpCenter.x - 10, y: pumpCenter.y - 10, width: 20, height: 20))

        // 4. Curved Liquid Coolant Tubes
        ctx.setStrokeColor(pColor.withAlphaComponent(0.85).cgColor)
        ctx.setLineWidth(6.0)
        let tubePath = CGMutablePath()
        tubePath.move(to: CGPoint(x: pumpCenter.x + 18, y: pumpCenter.y + 12))
        tubePath.addQuadCurve(to: CGPoint(x: 185, y: 285), control: CGPoint(x: 140, y: 250))
        ctx.addPath(tubePath)
        ctx.strokePath()

        // 5. Front Dual Intake RGB Fans
        for fanIdx in 0..<2 {
            let fy = CGFloat(165 + fanIdx * 85)
            ctx.setStrokeColor(pColor.cgColor)
            ctx.setLineWidth(4.0)
            ctx.strokeEllipse(in: CGRect(x: size.width - 55, y: fy - 35, width: 45, height: 70))
        }

        image.unlockFocus()
        return image
    }

    // MARK: - My Dream Setup: Smart Nanoleaf / Hexagon RGB Light Panels
    static func nanoleafPanels(theme: DreamSetupTheme = .cyberpunk, size: CGSize = CGSize(width: 256, height: 180)) -> NSImage {
        let image = NSImage(size: size)
        image.lockFocus()
        guard let ctx = NSGraphicsContext.current?.cgContext else {
            image.unlockFocus()
            return image
        }

        let pColor = theme.primaryColor
        let sColor = theme.secondaryColor

        // Draw cluster of 5 interlocking glowing geometric hexagon panels
        let centers: [(CGFloat, CGFloat, Bool)] = [
            (50, 90, true),
            (95, 125, false),
            (95, 55, true),
            (140, 90, false),
            (185, 125, true)
        ]

        for (cx, cy, isPrimary) in centers {
            let r: CGFloat = 32.0
            let color = isPrimary ? pColor : sColor

            // Outer dark beveled bezel
            ctx.setFillColor(CGColor(srgbRed: 0.12, green: 0.12, blue: 0.15, alpha: 1.0))
            let outerPath = CGMutablePath()
            for a in 0..<6 {
                let angle = CGFloat(a) * CGFloat.pi / 3.0
                let x = cx + (r + 4) * cos(angle)
                let y = cy + (r + 4) * sin(angle)
                if a == 0 { outerPath.move(to: CGPoint(x: x, y: y)) } else { outerPath.addLine(to: CGPoint(x: x, y: y)) }
            }
            outerPath.closeSubpath()
            ctx.addPath(outerPath)
            ctx.fillPath()

            // Glowing light surface
            ctx.setFillColor(color.cgColor)
            let innerPath = CGMutablePath()
            for a in 0..<6 {
                let angle = CGFloat(a) * CGFloat.pi / 3.0
                let x = cx + r * cos(angle)
                let y = cy + r * sin(angle)
                if a == 0 { innerPath.move(to: CGPoint(x: x, y: y)) } else { innerPath.addLine(to: CGPoint(x: x, y: y)) }
            }
            innerPath.closeSubpath()
            ctx.addPath(innerPath)
            ctx.fillPath()
        }

        image.unlockFocus()
        return image
    }

    // MARK: - My Dream Setup: Extended RGB Desk Mat & Mechanical Keyboard
    static func mechanicalKeyboardPad(theme: DreamSetupTheme = .cyberpunk, size: CGSize = CGSize(width: 512, height: 256)) -> NSImage {
        let image = NSImage(size: size)
        image.lockFocus()
        guard let ctx = NSGraphicsContext.current?.cgContext else {
            image.unlockFocus()
            return image
        }

        let pColor = theme.primaryColor
        let sColor = theme.secondaryColor

        // 1. XL Desk Mat (Matte woven charcoal textured fabric)
        ctx.setFillColor(CGColor(srgbRed: 0.14, green: 0.15, blue: 0.18, alpha: 1.0))
        let matRect = CGRect(x: 10, y: 10, width: size.width - 20, height: size.height - 20)
        ctx.fill(matRect)

        // RGB Fiber-Optic Edge Stitching around the mat
        ctx.setStrokeColor(pColor.cgColor)
        ctx.setLineWidth(4.0)
        ctx.stroke(matRect)

        // 2. Custom 75% Mechanical Keyboard Case
        let kbRect = CGRect(x: 45, y: 40, width: 280, height: 165)
        ctx.setFillColor(CGColor(srgbRed: 0.20, green: 0.21, blue: 0.25, alpha: 1.0))
        ctx.fill(kbRect)

        // Keyboard Underglow Rim
        ctx.setStrokeColor(sColor.cgColor)
        ctx.setLineWidth(3.0)
        ctx.stroke(kbRect)

        // Keycap Grid (5 rows)
        let keyRowColors = [
            CGColor(srgbRed: 0.32, green: 0.34, blue: 0.38, alpha: 1.0),
            CGColor(srgbRed: 0.36, green: 0.38, blue: 0.42, alpha: 1.0),
            CGColor(srgbRed: 0.36, green: 0.38, blue: 0.42, alpha: 1.0),
            CGColor(srgbRed: 0.36, green: 0.38, blue: 0.42, alpha: 1.0),
            CGColor(srgbRed: 0.30, green: 0.32, blue: 0.36, alpha: 1.0)
        ]

        for r in 0..<5 {
            let ky = kbRect.minY + 12 + CGFloat(r) * 28
            for c in 0..<13 {
                let kx = kbRect.minX + 10 + CGFloat(c) * 20
                let kw: CGFloat = (r == 0 && c == 4) ? 80 : 16 // Spacebar
                if r == 0 && (c > 4 && c < 9) { continue }

                // WASD Keys highlighted in theme primary color
                let isWASD = (r == 2 && c == 2) || (r == 1 && (c >= 1 && c <= 3))
                ctx.setFillColor(isWASD ? pColor.cgColor : keyRowColors[r])
                ctx.fill(CGRect(x: kx, y: ky, width: kw, height: 22))
            }
        }

        // 3. Ergonomic Wireless Gaming Mouse
        let mouseX = CGFloat(385)
        let mouseY = CGFloat(90)
        ctx.setFillColor(CGColor(srgbRed: 0.18, green: 0.19, blue: 0.23, alpha: 1.0))
        ctx.fillEllipse(in: CGRect(x: mouseX - 25, y: mouseY - 45, width: 50, height: 90))
        // Mouse Wheel & RGB Accent
        ctx.setFillColor(pColor.cgColor)
        ctx.fill(CGRect(x: mouseX - 3, y: mouseY + 15, width: 6, height: 20))
        ctx.fillEllipse(in: CGRect(x: mouseX - 8, y: mouseY - 25, width: 16, height: 16))

        image.unlockFocus()
        return image
    }
}
