import CoreGraphics
import Foundation

struct IsoBoxColors: Sendable {
    var top: PixelColor
    var left: PixelColor
    var right: PixelColor
    var outline: PixelColor

    init(
        top: PixelColor,
        left: PixelColor,
        right: PixelColor,
        outline: PixelColor = HomePalette.deepInk
    ) {
        self.top = top
        self.left = left
        self.right = right
        self.outline = outline
    }
}

enum IsoPrimitives {
    static func pixel(_ world: WorldPoint, z: Double = 0, camera: HomeCamera) -> PixelPoint {
        PixelPoint(IsoMath.project(world, z: z, camera: camera))
    }

    static func polygon(
        _ corners: [WorldPoint],
        z: Double,
        camera: HomeCamera
    ) -> [PixelPoint] {
        corners.map { pixel($0, z: z, camera: camera) }
    }

    static func drawDiamond(
        canvas: inout PixelCanvas,
        center: WorldPoint,
        width: Double,
        depth: Double,
        z: Double = 0,
        color: PixelColor,
        camera: HomeCamera
    ) {
        let points = polygon(
            [
                WorldPoint(x: center.x - width / 2, y: center.y - depth / 2),
                WorldPoint(x: center.x + width / 2, y: center.y - depth / 2),
                WorldPoint(x: center.x + width / 2, y: center.y + depth / 2),
                WorldPoint(x: center.x - width / 2, y: center.y + depth / 2)
            ],
            z: z,
            camera: camera
        )
        canvas.fillPolygon(points, color: color)
    }

    static func outlineDiamond(
        canvas: inout PixelCanvas,
        center: WorldPoint,
        width: Double,
        depth: Double,
        z: Double = 0,
        color: PixelColor,
        camera: HomeCamera
    ) {
        let points = polygon(
            [
                WorldPoint(x: center.x - width / 2, y: center.y - depth / 2),
                WorldPoint(x: center.x + width / 2, y: center.y - depth / 2),
                WorldPoint(x: center.x + width / 2, y: center.y + depth / 2),
                WorldPoint(x: center.x - width / 2, y: center.y + depth / 2)
            ],
            z: z,
            camera: camera
        )
        canvas.strokePolygon(points, color: color)
    }

    static func drawIsoBox(
        canvas: inout PixelCanvas,
        x: Double,
        y: Double,
        width: Double,
        depth: Double,
        zBase: Double,
        height: Double,
        colors: IsoBoxColors,
        camera: HomeCamera,
        outlineVisibleEdges: Bool = true
    ) {
        let a = pixel(WorldPoint(x: x, y: y), z: zBase, camera: camera)
        let b = pixel(WorldPoint(x: x + width, y: y), z: zBase, camera: camera)
        let c = pixel(WorldPoint(x: x + width, y: y + depth), z: zBase, camera: camera)
        let d = pixel(WorldPoint(x: x, y: y + depth), z: zBase, camera: camera)
        let aTop = pixel(WorldPoint(x: x, y: y), z: zBase + height, camera: camera)
        let bTop = pixel(WorldPoint(x: x + width, y: y), z: zBase + height, camera: camera)
        let cTop = pixel(WorldPoint(x: x + width, y: y + depth), z: zBase + height, camera: camera)
        let dTop = pixel(WorldPoint(x: x, y: y + depth), z: zBase + height, camera: camera)

        canvas.fillPolygon([d, c, cTop, dTop], color: colors.left)
        canvas.fillPolygon([b, c, cTop, bTop], color: colors.right)
        canvas.fillPolygon([aTop, bTop, cTop, dTop], color: colors.top)

        if outlineVisibleEdges {
            canvas.line(from: d, to: c, color: colors.outline)
            canvas.line(from: c, to: b, color: colors.outline)
            canvas.line(from: c, to: cTop, color: colors.outline)
            canvas.line(from: aTop, to: bTop, color: colors.outline)
            canvas.line(from: bTop, to: cTop, color: colors.outline)
            canvas.line(from: cTop, to: dTop, color: colors.outline)
            canvas.line(from: dTop, to: aTop, color: colors.outline)
        }
    }

    static func wallQuad(
        axis: HomeWallPlacement.Axis,
        alongStart: Double,
        alongEnd: Double,
        zStart: Double,
        zEnd: Double,
        camera: HomeCamera
    ) -> [PixelPoint] {
        switch axis {
        case .leftWall:
            let points = [
                WorldPoint(x: 0, y: alongStart),
                WorldPoint(x: 0, y: alongEnd)
            ]
            return [
                pixel(points[0], z: zStart, camera: camera),
                pixel(points[1], z: zStart, camera: camera),
                pixel(points[1], z: zEnd, camera: camera),
                pixel(points[0], z: zEnd, camera: camera)
            ]
        case .rightWall:
            let points = [
                WorldPoint(x: alongStart, y: 0),
                WorldPoint(x: alongEnd, y: 0)
            ]
            return [
                pixel(points[0], z: zStart, camera: camera),
                pixel(points[1], z: zStart, camera: camera),
                pixel(points[1], z: zEnd, camera: camera),
                pixel(points[0], z: zEnd, camera: camera)
            ]
        }
    }

    static func fillWallRect(
        canvas: inout PixelCanvas,
        axis: HomeWallPlacement.Axis,
        alongStart: Double,
        alongEnd: Double,
        zStart: Double,
        zEnd: Double,
        color: PixelColor,
        camera: HomeCamera
    ) {
        canvas.fillPolygon(
            wallQuad(
                axis: axis,
                alongStart: alongStart,
                alongEnd: alongEnd,
                zStart: zStart,
                zEnd: zEnd,
                camera: camera
            ),
            color: color
        )
    }

    static func strokeWallRect(
        canvas: inout PixelCanvas,
        axis: HomeWallPlacement.Axis,
        alongStart: Double,
        alongEnd: Double,
        zStart: Double,
        zEnd: Double,
        color: PixelColor,
        camera: HomeCamera,
        thickness: Int = 1
    ) {
        canvas.strokePolygon(
            wallQuad(
                axis: axis,
                alongStart: alongStart,
                alongEnd: alongEnd,
                zStart: zStart,
                zEnd: zEnd,
                camera: camera
            ),
            color: color,
            thickness: thickness
        )
    }

    static func drawShadow(
        canvas: inout PixelCanvas,
        world: WorldPoint,
        radiusX: Double,
        radiusY: Double,
        camera: HomeCamera,
        alpha: UInt8 = 46
    ) {
        let center = pixel(world, z: 0, camera: camera)
        let rx = max(2, Int((radiusX * camera.scale).rounded()))
        let ry = max(1, Int((radiusY * camera.scale).rounded()))
        canvas.ellipse(
            cx: center.x,
            cy: center.y,
            rx: rx,
            ry: ry,
            color: HomePalette.shadow.withAlpha(alpha)
        )
    }

    static func pointInside(_ point: PixelPoint, _ polygon: [PixelPoint]) -> Bool {
        guard polygon.count >= 3 else {
            return false
        }
        var inside = false
        var previous = polygon[polygon.count - 1]
        for current in polygon {
            let intersects = (current.y > point.y) != (previous.y > point.y)
            if intersects {
                let t = Double(point.y - current.y) / Double(previous.y - current.y)
                let x = Double(current.x) + t * Double(previous.x - current.x)
                if Double(point.x) < x {
                    inside.toggle()
                }
            }
            previous = current
        }
        return inside
    }

    static func speckle(
        canvas: inout PixelCanvas,
        polygon: [PixelPoint],
        colors: [PixelColor],
        spacing: Int,
        seed: UInt32
    ) {
        guard !colors.isEmpty else {
            return
        }
        let xs = polygon.map(\.x)
        let ys = polygon.map(\.y)
        guard let minX = xs.min(), let maxX = xs.max(), let minY = ys.min(), let maxY = ys.max() else {
            return
        }
        let step = max(1, spacing)
        for y in stride(from: minY, through: maxY, by: step) {
            for x in stride(from: minX, through: maxX, by: step) {
                let hash = hash(x: x, y: y, seed: seed)
                guard hash % 5 == 0 else {
                    continue
                }
                let point = PixelPoint(x: x, y: y)
                guard pointInside(point, polygon) else {
                    continue
                }
                let color = colors[Int(hash % UInt32(colors.count))]
                canvas.setPixel(x: x, y: y, color: color)
            }
        }
    }

    static func hash(x: Int, y: Int, seed: UInt32) -> UInt32 {
        var value = UInt32(bitPattern: Int32(truncatingIfNeeded: x &* 374_761_393))
        value &+= UInt32(bitPattern: Int32(truncatingIfNeeded: y &* 668_265_263))
        value &+= seed &* 2_246_822_519
        value ^= value >> 13
        value &*= 1_274_126_177
        value ^= value >> 16
        return value
    }

    static func drawCylinder(
        canvas: inout PixelCanvas,
        center: WorldPoint,
        radius: Double,
        zBase: Double,
        height: Double,
        topColor: PixelColor,
        sideColor: PixelColor,
        shadeColor: PixelColor,
        camera: HomeCamera
    ) {
        let base = pixel(center, z: zBase, camera: camera)
        let top = pixel(center, z: zBase + height, camera: camera)
        let rx = max(2, Int((radius * 32 * camera.scale).rounded()))
        let ry = max(1, Int((radius * 16 * camera.scale).rounded()))
        canvas.fillRect(
            x: base.x - rx,
            y: top.y,
            width: rx * 2 + 1,
            height: max(1, base.y - top.y),
            color: sideColor
        )
        canvas.ellipse(cx: base.x, cy: base.y, rx: rx, ry: ry, color: shadeColor)
        canvas.ellipse(cx: top.x, cy: top.y, rx: rx, ry: ry, color: topColor)
        canvas.line(
            from: PixelPoint(x: base.x - rx, y: base.y),
            to: PixelPoint(x: top.x - rx, y: top.y),
            color: HomePalette.deepInk
        )
        canvas.line(
            from: PixelPoint(x: base.x + rx, y: base.y),
            to: PixelPoint(x: top.x + rx, y: top.y),
            color: HomePalette.deepInk
        )
    }

    static func drawWoodGrain(
        canvas: inout PixelCanvas,
        polygon: [PixelPoint],
        color: PixelColor,
        seed: UInt32,
        spacing: Int = 6
    ) {
        let xs = polygon.map(\.x)
        let ys = polygon.map(\.y)
        guard
            let minX = xs.min(),
            let maxX = xs.max(),
            let minY = ys.min(),
            let maxY = ys.max()
        else {
            return
        }
        for y in stride(from: minY, through: maxY, by: spacing) {
            let start = PixelPoint(x: minX, y: y)
            let end = PixelPoint(x: maxX, y: y)
            guard pointInside(start, polygon), pointInside(end, polygon) else {
                continue
            }
            canvas.line(from: start, to: end, color: color)
        }
        for y in stride(from: minY + 2, through: maxY, by: spacing * 2) {
            let wobble = Int(hash(x: 0, y: y, seed: seed) % 5)
            let start = PixelPoint(x: minX + wobble, y: y)
            let end = PixelPoint(x: maxX - 2, y: y)
            if pointInside(start, polygon) && pointInside(end, polygon) {
                canvas.line(from: start, to: end, color: color.withAlpha(110))
            }
        }
    }
}
