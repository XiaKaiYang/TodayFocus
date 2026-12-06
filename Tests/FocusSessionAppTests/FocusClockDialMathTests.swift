import XCTest
@testable import FocusSession

final class FocusClockDialMathTests: XCTestCase {
    func testNormalizedValueStartsAtTopAndMovesClockwise() {
        let size = CGSize(width: 200, height: 200)

        XCTAssertEqual(
            FocusClockDialMath.normalizedValue(
                for: CGPoint(x: 100, y: 0),
                in: size
            ),
            0,
            accuracy: 0.001
        )
        XCTAssertEqual(
            FocusClockDialMath.normalizedValue(
                for: CGPoint(x: 200, y: 100),
                in: size
            ),
            0.25,
            accuracy: 0.001
        )
        XCTAssertEqual(
            FocusClockDialMath.normalizedValue(
                for: CGPoint(x: 100, y: 200),
                in: size
            ),
            0.5,
            accuracy: 0.001
        )
        XCTAssertEqual(
            FocusClockDialMath.normalizedValue(
                for: CGPoint(x: 0, y: 100),
                in: size
            ),
            0.75,
            accuracy: 0.001
        )
    }

    func testMinutesUseOneMinutePrecisionAndClampToRange() {
        XCTAssertEqual(FocusClockDialMath.minutes(for: -0.2), 0)
        XCTAssertEqual(FocusClockDialMath.minutes(for: 0.0), 0)
        XCTAssertEqual(FocusClockDialMath.minutes(for: 1.0 / 60.0), 1)
        XCTAssertEqual(FocusClockDialMath.minutes(for: 29.0 / 60.0), 29)
        XCTAssertEqual(FocusClockDialMath.minutes(for: 0.5), 30)
        XCTAssertEqual(FocusClockDialMath.minutes(for: 59.6 / 60.0), 60)
        XCTAssertEqual(FocusClockDialMath.minutes(for: 1.2), 60)
    }

    func testNormalizedValueForMinutesMatchesDialRange() {
        XCTAssertEqual(FocusClockDialMath.normalizedValue(forMinutes: 0), 0, accuracy: 0.001)
        XCTAssertEqual(FocusClockDialMath.normalizedValue(forMinutes: 1), 1.0 / 60.0, accuracy: 0.001)
        XCTAssertEqual(FocusClockDialMath.normalizedValue(forMinutes: 30), 0.5, accuracy: 0.001)
        XCTAssertGreaterThan(FocusClockDialMath.normalizedValue(forMinutes: 60), 0.98)
        XCTAssertLessThan(FocusClockDialMath.normalizedValue(forMinutes: 60), 1)
    }

    func testThirtyMinutesFallsStraightBelowDialCenter() {
        let size = CGSize(width: 200, height: 200)
        let point = FocusClockDialMath.point(
            for: FocusClockDialMath.normalizedValue(forMinutes: 30),
            in: size
        )

        XCTAssertEqual(point.x, 100, accuracy: 0.001)
        XCTAssertGreaterThan(point.y, 100)
    }

    func testFiveMinuteHapticTriggerOnlyOnFiveMinuteDetents() {
        // Forward motion
        XCTAssertFalse(FocusClockDialMath.shouldTriggerFiveMinuteHaptic(from: 0, to: 1))
        XCTAssertFalse(FocusClockDialMath.shouldTriggerFiveMinuteHaptic(from: 1, to: 2))
        XCTAssertFalse(FocusClockDialMath.shouldTriggerFiveMinuteHaptic(from: 2, to: 3))
        XCTAssertFalse(FocusClockDialMath.shouldTriggerFiveMinuteHaptic(from: 3, to: 4))
        XCTAssertTrue(FocusClockDialMath.shouldTriggerFiveMinuteHaptic(from: 4, to: 5))
        XCTAssertFalse(FocusClockDialMath.shouldTriggerFiveMinuteHaptic(from: 5, to: 6))
        XCTAssertFalse(FocusClockDialMath.shouldTriggerFiveMinuteHaptic(from: 8, to: 9))
        XCTAssertTrue(FocusClockDialMath.shouldTriggerFiveMinuteHaptic(from: 9, to: 10))

        // Backward motion
        XCTAssertFalse(FocusClockDialMath.shouldTriggerFiveMinuteHaptic(from: 10, to: 9))
        XCTAssertFalse(FocusClockDialMath.shouldTriggerFiveMinuteHaptic(from: 9, to: 8))
        XCTAssertFalse(FocusClockDialMath.shouldTriggerFiveMinuteHaptic(from: 7, to: 6))
        XCTAssertTrue(FocusClockDialMath.shouldTriggerFiveMinuteHaptic(from: 6, to: 5))
        XCTAssertFalse(FocusClockDialMath.shouldTriggerFiveMinuteHaptic(from: 5, to: 4))
        XCTAssertTrue(FocusClockDialMath.shouldTriggerFiveMinuteHaptic(from: 1, to: 0))

        // Fast drag jumping across a 5-min mark
        XCTAssertTrue(FocusClockDialMath.shouldTriggerFiveMinuteHaptic(from: 23, to: 27))
        XCTAssertTrue(FocusClockDialMath.shouldTriggerFiveMinuteHaptic(from: 27, to: 23))

        // Same minute or negative
        XCTAssertFalse(FocusClockDialMath.shouldTriggerFiveMinuteHaptic(from: 5, to: 5))
        XCTAssertFalse(FocusClockDialMath.shouldTriggerFiveMinuteHaptic(from: -1, to: 5))
    }

    @MainActor
    func testClockDialSoundPlayerPreloadAndPlay() {
        let player = ClockDialSoundPlayer.shared
        player.preloadSounds()
        XCTAssertNotEqual(player.tickSoundID, 0, "Normal tick sound ID should be loaded successfully")
        XCTAssertNotEqual(player.majorTickSoundID, 0, "Major tick sound ID should be loaded successfully")

        // Calling playTick should execute cleanly without exceptions
        player.playTick(isMajor: false)
        player.playTick(isMajor: true)
    }

    func testDialMinuteChangesClassifyMajorAndMinorTicksCorrectly() {
        var tickEvents: [(minute: Int, isMajor: Bool)] = []
        var previousMinute = 0

        for currentMinute in 1...60 {
            let isMajor = FocusClockDialMath.shouldTriggerFiveMinuteHaptic(from: previousMinute, to: currentMinute)
            tickEvents.append((minute: currentMinute, isMajor: isMajor))
            previousMinute = currentMinute
        }

        XCTAssertEqual(tickEvents.count, 60)
        for event in tickEvents {
            if event.minute % 5 == 0 {
                XCTAssertTrue(event.isMajor, "Minute \(event.minute) should trigger a major tick sound")
            } else {
                XCTAssertFalse(event.isMajor, "Minute \(event.minute) should trigger a regular tick sound")
            }
        }
    }
}
