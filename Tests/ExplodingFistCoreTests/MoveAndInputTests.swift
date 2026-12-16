import XCTest
@testable import ExplodingFistCore

final class MoveAndInputTests: XCTestCase {
    func testAll18MovesAndMirroringMapCorrectly() {
        // Facing right: right = forward, left = back
        XCTAssertEqual(MoveTable.mapControlInput(FighterControlInput(up: true), facing: .right), MoveTable.jump)
        XCTAssertEqual(MoveTable.mapControlInput(FighterControlInput(up: true, right: true), facing: .right), MoveTable.highPunch)
        XCTAssertEqual(MoveTable.mapControlInput(FighterControlInput(right: true), facing: .right), MoveTable.walkForward)
        XCTAssertEqual(MoveTable.mapControlInput(FighterControlInput(down: true, right: true), facing: .right), MoveTable.crouchPunch)
        XCTAssertEqual(MoveTable.mapControlInput(FighterControlInput(down: true), facing: .right), MoveTable.crouch)
        XCTAssertEqual(MoveTable.mapControlInput(FighterControlInput(down: true, left: true), facing: .right), MoveTable.somersaultBack)
        XCTAssertEqual(MoveTable.mapControlInput(FighterControlInput(left: true), facing: .right), MoveTable.walkBack)
        XCTAssertEqual(MoveTable.mapControlInput(FighterControlInput(up: true, left: true), facing: .right), MoveTable.somersaultForward)

        // Fire moves facing right
        XCTAssertEqual(MoveTable.mapControlInput(FighterControlInput(up: true, fire: true), facing: .right), MoveTable.flyingKick)
        XCTAssertEqual(MoveTable.mapControlInput(FighterControlInput(up: true, right: true, fire: true), facing: .right), MoveTable.highKick)
        XCTAssertEqual(MoveTable.mapControlInput(FighterControlInput(right: true, fire: true), facing: .right), MoveTable.midKick)
        XCTAssertEqual(MoveTable.mapControlInput(FighterControlInput(down: true, right: true, fire: true), facing: .right), MoveTable.lowKick)
        XCTAssertEqual(MoveTable.mapControlInput(FighterControlInput(down: true, fire: true), facing: .right), MoveTable.footSweep)
        XCTAssertEqual(MoveTable.mapControlInput(FighterControlInput(down: true, left: true, fire: true), facing: .right), MoveTable.backSweep)
        XCTAssertEqual(MoveTable.mapControlInput(FighterControlInput(left: true, fire: true), facing: .right), MoveTable.backKick)
        XCTAssertEqual(MoveTable.mapControlInput(FighterControlInput(up: true, left: true, fire: true), facing: .right), MoveTable.roundhouse)

        // Facing left mirrors left/right
        XCTAssertEqual(MoveTable.mapControlInput(FighterControlInput(left: true, fire: true), facing: .left), MoveTable.midKick)
        XCTAssertEqual(MoveTable.mapControlInput(FighterControlInput(right: true, fire: true), facing: .left), MoveTable.backKick)
    }

    func testCrouchPunchRequiresHeldCrouchOtherwiseSteppingLowPunch() {
        var f = FighterState(index: 0, x: 60, facing: .right, cpuControlled: false)
        f.resetForExchange(startX: 60, facing: .right, startWithBow: false)
        let opp = FighterState(index: 1, x: 90, facing: .left, cpuControlled: true)

        // Standing + down-forward becomes stepping low punch ($18)
        f.inputMove = MoveTable.mapControlInput(FighterControlInput(down: true, right: true), facing: .right)
        f.fixInput(against: opp)
        XCTAssertEqual(f.inputMove, MoveTable.steppingLowPunch)

        // From held crouch, down-forward remains crouch punch ($07)
        f.move = MoveTable.crouch
        f.poseHeld = true
        f.inputMove = MoveTable.mapControlInput(FighterControlInput(down: true, right: true), facing: .right)
        f.fixInput(against: opp)
        XCTAssertEqual(f.inputMove, MoveTable.crouchPunch)
    }

    func testBackKickSpinTurnCancelFlipsFacing() {
        var f = FighterState(index: 0, x: 60, facing: .right, cpuControlled: false)
        f.resetForExchange(startX: 60, facing: .right, startWithBow: false)
        let opp = FighterState(index: 1, x: 90, facing: .left, cpuControlled: true)
        var ev: [GameEvent] = []
        var kd = 0

        // Hold fire + back to perform about turn -> back kick, then release midway before back kick ends
        for _ in 0..<8 {
            f.inputMove = MoveTable.mapControlInput(FighterControlInput(left: true, fire: true), facing: f.facing)
            f.fixInput(against: opp)
            f.updateMoveState(emitEvents: &ev)
            f.startAndStepAnimation(emitEvents: &ev)
            f.handleAnimationEnd(boutKnockdown: &kd)
        }
        XCTAssertEqual(f.move, MoveTable.backKick)

        // Advance one step into backKick, then release to retract & flip facing
        f.inputMove = MoveTable.stance
        for _ in 0..<30 {
            f.fixInput(against: opp)
            f.updateMoveState(emitEvents: &ev)
            f.startAndStepAnimation(emitEvents: &ev)
            f.handleAnimationEnd(boutKnockdown: &kd)
            if f.facing == .left && f.move == MoveTable.stance { break }
        }
        XCTAssertEqual(f.facing, .left)
    }

    func testQuantize8WayDeadzoneSectorsAndHysteresis() {
        var prev = -1
        // Inside radial deadzone -> neutral
        XCTAssertTrue(AnalogStickQuantizer.quantize8Way(x: 0.15, y: -0.15, previousSector: &prev) == (false, false, false, false))
        XCTAssertEqual(prev, -1)

        // All 8 cardinal/diagonal sectors
        XCTAssertTrue(AnalogStickQuantizer.quantize8Way(x: 0.9, y: 0.0, previousSector: &prev) == (false, false, false, true))   // E (0)
        XCTAssertTrue(AnalogStickQuantizer.quantize8Way(x: 0.7, y: 0.7, previousSector: &prev) == (true, false, false, true))    // NE (1)
        XCTAssertTrue(AnalogStickQuantizer.quantize8Way(x: 0.0, y: 0.9, previousSector: &prev) == (true, false, false, false))   // N (2)
        XCTAssertTrue(AnalogStickQuantizer.quantize8Way(x: -0.7, y: 0.7, previousSector: &prev) == (true, false, true, false))   // NW (3)
        XCTAssertTrue(AnalogStickQuantizer.quantize8Way(x: -0.9, y: 0.0, previousSector: &prev) == (false, false, true, false))  // W (4)
        XCTAssertTrue(AnalogStickQuantizer.quantize8Way(x: -0.7, y: -0.7, previousSector: &prev) == (false, true, true, false))  // SW (5)
        XCTAssertTrue(AnalogStickQuantizer.quantize8Way(x: 0.0, y: -0.9, previousSector: &prev) == (false, true, false, false))  // S (6)
        XCTAssertTrue(AnalogStickQuantizer.quantize8Way(x: 0.7, y: -0.7, previousSector: &prev) == (false, true, false, true))   // SE (7)

        // Hysteresis stability at NE (45°) + 25° = 70° (< 45 + 28.5 = 73.5°) keeps NE instead of slipping to N
        prev = 1 // NE center 45°
        let rad = Float(70.0 * .pi / 180.0)
        let heldNE = AnalogStickQuantizer.quantize8Way(x: cos(rad), y: sin(rad), previousSector: &prev)
        XCTAssertTrue(heldNE == (true, false, false, true))
        XCTAssertEqual(prev, 1)
    }
}
