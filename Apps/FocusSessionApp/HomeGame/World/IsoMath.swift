import CoreGraphics
import Foundation

struct WorldPoint: Hashable, Sendable {
    var x: Double
    var y: Double

    static let zero = WorldPoint(x: 0, y: 0)

    init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }
}

struct WorldRect: Equatable, Sendable {
    var x: Double
    var y: Double
    var width: Double
    var height: Double

    var minX: Double { x }
    var minY: Double { y }
    var maxX: Double { x + width }
    var maxY: Double { y + height }
    var midX: Double { x + width / 2 }
    var midY: Double { y + height / 2 }

    init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    init(center: WorldPoint, width: Double, height: Double) {
        self.init(x: center.x - width / 2, y: center.y - height / 2, width: width, height: height)
    }

    func expanded(by amount: Double) -> WorldRect {
        WorldRect(
            x: x - amount,
            y: y - amount,
            width: width + amount * 2,
            height: height + amount * 2
        )
    }

    func contains(_ point: WorldPoint) -> Bool {
        point.x >= minX && point.x <= maxX && point.y >= minY && point.y <= maxY
    }

    /// 两个矩形是否有交叠（贴边不算）。
    func intersects(_ other: WorldRect) -> Bool {
        minX < other.maxX && maxX > other.minX && minY < other.maxY && maxY > other.minY
    }

    func distance(to point: WorldPoint) -> Double {
        let clampedX = min(max(point.x, minX), maxX)
        let clampedY = min(max(point.y, minY), maxY)
        let dx = point.x - clampedX
        let dy = point.y - clampedY
        return (dx * dx + dy * dy).squareRoot()
    }
}

enum CharacterFacing: String, CaseIterable, Sendable {
    case front
    case back
    case left
    case right
}

struct HomeCamera: Equatable, Sendable {
    var originX: Double
    var originY: Double
    var scale: Double

    init(originX: Double, originY: Double, scale: Double = 1) {
        self.originX = originX
        self.originY = originY
        self.scale = scale
    }
}

enum IsoMath {
    static let tileWidth: Double = 64
    static let tileHeight: Double = 32
    static let zHeight: Double = 32
    static let halfTileWidth: Double = tileWidth / 2

    static func project(_ point: WorldPoint, z: Double = 0, camera: HomeCamera) -> CGPoint {
        let screenX = (point.x - point.y) * halfTileWidth
        let screenY = (point.x + point.y) * (tileHeight / 2) - z * zHeight
        return CGPoint(
            x: screenX * camera.scale + camera.originX,
            y: screenY * camera.scale + camera.originY
        )
    }

    static func unproject(_ screen: CGPoint, camera: HomeCamera) -> WorldPoint {
        let screenX = (screen.x - camera.originX) / camera.scale
        let screenY = (screen.y - camera.originY) / camera.scale
        return WorldPoint(
            x: screenX / tileWidth + screenY / tileHeight,
            y: screenY / tileHeight - screenX / tileWidth
        )
    }

    static func screenDelta(for worldVector: WorldPoint) -> CGPoint {
        CGPoint(
            x: (worldVector.x - worldVector.y) * halfTileWidth,
            y: (worldVector.x + worldVector.y) * (tileHeight / 2)
        )
    }

    static func worldVector(forScreenDelta delta: CGPoint) -> WorldPoint {
        WorldPoint(
            x: delta.x / tileWidth + delta.y / tileHeight,
            y: delta.y / tileHeight - delta.x / tileWidth
        )
    }

    static func movementVector(up: Bool, down: Bool, left: Bool, right: Bool) -> WorldPoint {
        var worldX = 0.0
        var worldY = 0.0
        if up {
            worldX -= 1
            worldY -= 1
        }
        if down {
            worldX += 1
            worldY += 1
        }
        if left {
            worldX -= 1
            worldY += 1
        }
        if right {
            worldX += 1
            worldY -= 1
        }

        guard worldX != 0 || worldY != 0 else {
            return .zero
        }

        let screen = screenDelta(for: WorldPoint(x: worldX, y: worldY))
        let screenLength = (screen.x * screen.x + screen.y * screen.y).squareRoot()
        guard screenLength > 0 else {
            return .zero
        }
        let normalizedScreen = CGPoint(x: screen.x / screenLength, y: screen.y / screenLength)
        return worldVector(forScreenDelta: normalizedScreen)
    }

    static func facing(for movement: WorldPoint) -> CharacterFacing {
        let screen = screenDelta(for: movement)
        if abs(screen.x) > abs(screen.y) {
            return screen.x < 0 ? .left : .right
        }
        return screen.y < 0 ? .back : .front
    }

    static func fitScale(
        canvas: CGSize,
        content: CGSize,
        padding: CGFloat = 24
    ) -> CGFloat {
        guard content.width > 0, content.height > 0 else {
            return 1
        }
        let widthScale = (canvas.width - padding * 2) / content.width
        let heightScale = (canvas.height - padding * 2) / content.height
        return max(0.1, min(widthScale, heightScale))
    }

    static func projectedBounds(
        width: Double,
        depth: Double,
        height: Double,
        camera: HomeCamera
    ) -> CGRect {
        let corners = [
            project(WorldPoint(x: 0, y: 0), z: 0, camera: camera),
            project(WorldPoint(x: width, y: 0), z: 0, camera: camera),
            project(WorldPoint(x: width, y: depth), z: 0, camera: camera),
            project(WorldPoint(x: 0, y: depth), z: 0, camera: camera),
            project(WorldPoint(x: 0, y: 0), z: height, camera: camera),
            project(WorldPoint(x: width, y: 0), z: height, camera: camera)
        ]
        let xs = corners.map(\.x)
        let ys = corners.map(\.y)
        let minX = xs.min() ?? 0
        let maxX = xs.max() ?? 0
        let minY = ys.min() ?? 0
        let maxY = ys.max() ?? 0
        return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }
}
