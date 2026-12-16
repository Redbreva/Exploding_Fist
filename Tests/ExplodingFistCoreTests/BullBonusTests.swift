import XCTest
@testable import ExplodingFistCore

final class BullBonusTests: XCTestCase {
    func testBullStopAtExactWindowAwards3000Points() {
        var fighter = FighterState(index: 0, x: FistConstants.startXPlayer0, facing: .right, cpuControlled: false)
        var bull = BullBonusRound()
        bull.reset(fighter: &fighter)

        var scores = [0, 0]
        var events: [GameEvent] = []

        // Let bull charge until ~distance 29, crouch first then press down+forward at run 4 end (tick ~89-96)
        for t in 0..<180 {
            var input = FighterControlInput()
            if t >= 75 && t < 96 {
                input.down = true
            } else if t >= 96 && t < 110 {
                input.down = true
                input.right = true
            }
            bull.step(fighter: &fighter, control: input, scores: &scores, emitEvents: &events)
            if bull.finished { break }
        }

        XCTAssertEqual(bull.awardPoints, 3000)
        XCTAssertEqual(scores[0], 3000)
        XCTAssertEqual(bull.phase, .bullStopped)
    }

    func testStandingIdleGetsHitByChargingBull() {
        var fighter = FighterState(index: 0, x: FistConstants.startXPlayer0, facing: .right, cpuControlled: false)
        var bull = BullBonusRound()
        bull.reset(fighter: &fighter)
        var scores = [0, 0]
        var events: [GameEvent] = []

        for _ in 0..<240 {
            bull.step(fighter: &fighter, control: .neutral, scores: &scores, emitEvents: &events)
            if bull.finished { break }
        }

        XCTAssertTrue(bull.finished)
        XCTAssertEqual(bull.awardPoints, 0)
        XCTAssertEqual(bull.phase, .bullHitPlayer)
    }
}
