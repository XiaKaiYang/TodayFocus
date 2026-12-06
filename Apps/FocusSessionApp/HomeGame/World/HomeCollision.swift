import Foundation

enum HomeCollision {
    /// 单步最大位移。一帧最多推进这么多米，避免低帧率时一步跨过薄家具。
    static let maxStep: Double = 0.06

    static func move(
        from position: WorldPoint,
        delta: WorldPoint,
        radius: Double,
        bounds: WorldRect,
        obstacles: [WorldRect]
    ) -> WorldPoint {
        // 连续扫掠：把这一帧的位移切成若干小步，逐步做「先 X 后 Y」的分轴滑动。
        // 之前只测终点，一帧跨 9 米时会直接穿过整张床。
        let distance = (delta.x * delta.x + delta.y * delta.y).squareRoot()
        let steps = max(1, Int((distance / maxStep).rounded(.up)))
        let stepX = delta.x / Double(steps)
        let stepY = delta.y / Double(steps)

        var result = position
        for _ in 0..<steps {
            result = slideOnce(
                from: result,
                dx: stepX,
                dy: stepY,
                radius: radius,
                bounds: bounds,
                obstacles: obstacles
            )
        }
        return result
    }

    private static func slideOnce(
        from position: WorldPoint,
        dx: Double,
        dy: Double,
        radius: Double,
        bounds: WorldRect,
        obstacles: [WorldRect]
    ) -> WorldPoint {
        var result = position

        let minX = bounds.minX + radius
        let maxX = bounds.maxX - radius
        let minY = bounds.minY + radius
        let maxY = bounds.maxY - radius

        if dx != 0 {
            let nextX = min(max(result.x + dx, minX), maxX)
            let candidate = WorldPoint(x: nextX, y: result.y)
            if !isBlocked(candidate, radius: radius, obstacles: obstacles) {
                result.x = nextX
            }
        }

        if dy != 0 {
            let nextY = min(max(result.y + dy, minY), maxY)
            let candidate = WorldPoint(x: result.x, y: nextY)
            if !isBlocked(candidate, radius: radius, obstacles: obstacles) {
                result.y = nextY
            }
        }

        return result
    }

    /// 找最近的可站立点。出生点、进门落点、装修后卡在柜子里都走这里。
    static func nearestFreePoint(
        to point: WorldPoint,
        radius: Double,
        bounds: WorldRect,
        obstacles: [WorldRect]
    ) -> WorldPoint? {
        if !isBlocked(point, radius: radius, obstacles: obstacles)
            && isInsideBounds(point, radius: radius, bounds: bounds) {
            return point
        }
        var ring = 0.15
        while ring <= 4.0 {
            let samples = max(8, Int(ring * 24))
            for index in 0..<samples {
                let angle = Double(index) / Double(samples) * 2 * .pi
                let candidate = WorldPoint(
                    x: point.x + cos(angle) * ring,
                    y: point.y + sin(angle) * ring
                )
                if isInsideBounds(candidate, radius: radius, bounds: bounds),
                   !isBlocked(candidate, radius: radius, obstacles: obstacles) {
                    return candidate
                }
            }
            ring += 0.15
        }
        return nil
    }

    static func isBlocked(
        _ point: WorldPoint,
        radius: Double,
        obstacles: [WorldRect]
    ) -> Bool {
        for obstacle in obstacles where obstacle.distance(to: point) < radius {
            return true
        }
        return false
    }

    static func isInsideBounds(
        _ point: WorldPoint,
        radius: Double,
        bounds: WorldRect
    ) -> Bool {
        point.x >= bounds.minX + radius
            && point.x <= bounds.maxX - radius
            && point.y >= bounds.minY + radius
            && point.y <= bounds.maxY - radius
    }
}
