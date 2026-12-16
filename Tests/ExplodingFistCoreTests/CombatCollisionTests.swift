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

    func testHitReactionMovesNeverCrashSnapshotOrAI() {
        let store = HighScoreStore(loadFromDisk: false)
        let session = MatchSession(store: store)
        session.startNewGame()
        let rast = ClassicRasterizer()

        for reaction in [MoveTable.hitReaction16, MoveTable.animBoutEndPose, MoveTable.hitReaction1A, MoveTable.hitReaction1B] {
            XCTAssertFalse(MoveTable.isAttackMove(reaction))
            XCTAssertEqual(MoveTable.counter(for: reaction), 0)
            XCTAssertEqual(MoveTable.scoreHundreds(for: reaction), 0)

            var f0 = FighterState(index: 0, x: 50, facing: .right, cpuControlled: false)
            var f1 = FighterState(index: 1, x: 65, facing: .left, cpuControlled: true)
            f0.move = reaction
            f1.move = reaction
            f1.hitReaction = reaction
            var ev: [GameEvent] = []
            CombatResolver.evaluateHit(attacker: &f0, defender: &f1, emitEvents: &ev)
            XCTAssertTrue(ev.isEmpty)
            _ = CombatResolver.isAttackInRange(attacker: f0, defender: f1)
            f0.fixInput(against: f1)
            var ai = OpponentAI(seed: 0x53)
            _ = ai.chooseInput(for: &f1, opponent: f0)
        }

        let snap = session.snapshot(alpha: 0.5)
        rast.render(snapshot: snap)
        XCTAssertEqual(rast.pixels.count, 256 * 192 * 4)
    }

    func testExtended10000TickCombatStressWithSnapshots() {
        let store = HighScoreStore(loadFromDisk: false)
        let session = MatchSession(store: store)
        let inputs: [FighterControlInput] = [
            .neutral,
            FighterControlInput(right: true),
            FighterControlInput(left: true),
            FighterControlInput(up: true, right: true),
            FighterControlInput(down: true, right: true),
            FighterControlInput(up: true, fire: true),
            FighterControlInput(right: true, fire: true),
            FighterControlInput(down: true, fire: true),
            FighterControlInput(down: true, left: true, fire: true),
            FighterControlInput(up: true, left: true, fire: true),
            FighterControlInput(left: true, fire: true)
        ]

        // 4,000 ticks in AI demo attract
        for i in 0..<4000 {
            session.step(p1: .neutral, p2: .neutral)
            _ = session.drainEvents()
            let snap = session.snapshot(alpha: Double(i % 4) * 0.25)
            XCTAssertEqual(snap.scores.count, 2)
        }

        // 6,000 ticks in active 1P career with varied inputs (hits, reactions 0x16/0x1A/0x1B, bouts, bull)
        session.startNewGame()
        for i in 0..<6000 {
            let p1 = inputs[(i / 11) % inputs.count]
            session.step(p1: p1, p2: .neutral)
            _ = session.drainEvents()
            if session.phase == .nameEntry {
                session.commitNameEntry()
                session.startNewGame()
            }
            let snap = session.snapshot(alpha: 0.5)
            XCTAssertEqual(snap.halfPoints.count, 2)
        }
    }
}
