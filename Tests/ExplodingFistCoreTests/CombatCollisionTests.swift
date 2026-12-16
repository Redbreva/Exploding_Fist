import XCTest
@testable import ExplodingFistCore

final class CombatCollisionTests: XCTestCase {
    func testLowKickFullPointAndHalfPointReachWindows() {
        // Spec worked example from combat.md: low kick ($0B) vs standing frame $00 -> extent $0B (11),
        // full reach 1 -> dist 10..11 gives full point; half reach 6 -> dist 5..9 gives half point; dist 15 misses.
        func testAtDistance(_ dist: Int) -> (Int, Int) {
            var att = FighterState(index: 0, x: 50, facing: .right, cpuControlled: false)
            att.resetForExchange(startX: 50, facing: .right, startWithBow: false)
            var def = FighterState(index: 1, x: 50 + dist, facing: .left, cpuControlled: false)
            def.resetForExchange(startX: 50 + dist, facing: .left, startWithBow: false)

            att.move = MoveTable.lowKick
            att.frame = MoveTable.hitFrame[MoveTable.lowKick]
            att.animFrameTick = true
            att.animReverse = false
            att.poseHeld = false

            var ev: [GameEvent] = []
            CombatResolver.evaluateHit(attacker: &att, defender: &def, emitEvents: &ev)
            return (att.hitPointsScored, def.hitReaction)
        }

        XCTAssertEqual(testAtDistance(11).0, 2) // Full point (Ippon)
        XCTAssertEqual(testAtDistance(10).0, 2)
        XCTAssertEqual(testAtDistance(7).0, 1)  // Half point (Waza-ari)
        XCTAssertEqual(testAtDistance(15).0, 0) // Out of reach -> miss
        XCTAssertEqual(testAtDistance(11).1, MoveTable.hitReaction16)
    }

    func testDirectionalAutoBlockHighAndLow() {
        var att = FighterState(index: 0, x: 50, facing: .right, cpuControlled: false)
        att.resetForExchange(startX: 50, facing: .right, startWithBow: false)
        var def = FighterState(index: 1, x: 64, facing: .left, cpuControlled: false)
        def.resetForExchange(startX: 64, facing: .left, startWithBow: false)

        att.move = MoveTable.highKick
        def.inputMove = MoveTable.walkBack
        def.fixInput(against: att)
        XCTAssertEqual(def.inputMove, MoveTable.highBlock)

        att.move = MoveTable.midKick
        def.inputMove = MoveTable.walkBack
        def.fixInput(against: att)
        XCTAssertEqual(def.inputMove, MoveTable.lowBlock)

        // Sweeps cannot be auto-blocked by walking back!
        att.move = MoveTable.footSweep
        def.inputMove = MoveTable.walkBack
        def.fixInput(against: att)
        XCTAssertEqual(def.inputMove, MoveTable.walkBack)
    }

    func testJumpingEvadesFootSweep() {
        var att = FighterState(index: 0, x: 50, facing: .right, cpuControlled: false)
        att.resetForExchange(startX: 50, facing: .right, startWithBow: false)
        var def = FighterState(index: 1, x: 65, facing: .left, cpuControlled: false)
        def.resetForExchange(startX: 65, facing: .left, startWithBow: false)

        att.move = MoveTable.footSweep
        att.frame = MoveTable.hitFrame[MoveTable.footSweep]
        att.animFrameTick = true

        // Airborne jump frame 0x09 and flying kick frame 0x0A have 0x80 (unhittable) in hitzone_fire_down
        def.frame = 0x09
        var ev: [GameEvent] = []
        CombatResolver.evaluateHit(attacker: &att, defender: &def, emitEvents: &ev)
        XCTAssertEqual(att.hitPointsScored, 0)
    }
}
