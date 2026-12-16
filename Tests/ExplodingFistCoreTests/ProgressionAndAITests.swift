import XCTest
@testable import ExplodingFistCore

final class ProgressionAndAITests: XCTestCase {
    func testTwoFullPointsWinBout() {
        var s = ScoringAndJudgeState()
        var scores = [0, 0]
        var f0 = FighterState(index: 0, x: 50, facing: .right, cpuControlled: false)
        f0.move = MoveTable.flyingKick
        f0.hitPointsScored = 2
        var f1 = FighterState(index: 1, x: 60, facing: .left, cpuControlled: true)
        f1.hitReaction = MoveTable.hitReaction16

        let w1 = s.applyExchangeResult(f0: f0, f1: f1, isTwoPlayer: false, isDemo: false, scores: &scores)
        XCTAssertNil(w1)
        XCTAssertEqual(s.halfPoints[0], 2)
        XCTAssertEqual(scores[0], 1000)

        let w2 = s.applyExchangeResult(f0: f0, f1: f1, isTwoPlayer: false, isDemo: false, scores: &scores)
        XCTAssertEqual(w2, 0)
        XCTAssertEqual(s.halfPoints[0], 4)
        XCTAssertEqual(scores[0], 2000)
    }

    func testSimultaneousHitProducesNoPoints() {
        var s = ScoringAndJudgeState()
        var scores = [0, 0]
        var f0 = FighterState(index: 0, x: 50, facing: .right, cpuControlled: false)
        f0.move = MoveTable.highPunch
        f0.hitPointsScored = 2
        f0.hitReaction = MoveTable.hitReaction16
        var f1 = FighterState(index: 1, x: 60, facing: .left, cpuControlled: true)
        f1.move = MoveTable.highPunch
        f1.hitPointsScored = 2
        f1.hitReaction = MoveTable.hitReaction16

        let w = s.applyExchangeResult(f0: f0, f1: f1, isTwoPlayer: false, isDemo: false, scores: &scores)
        XCTAssertNil(w)
        XCTAssertEqual(s.halfPoints, [0, 0])
        XCTAssertEqual(scores, [0, 0])
    }

    func testRankStringsAndAICapEscalation() {
        XCTAssertEqual(FistConstants.rankTitle(for: 0), "NOVICE")
        XCTAssertEqual(FistConstants.rankTitle(for: 1), "1ST DAN")
        XCTAssertEqual(FistConstants.rankTitle(for: 2), "2ND DAN")
        XCTAssertEqual(FistConstants.rankTitle(for: 3), "3RD DAN")
        XCTAssertEqual(FistConstants.rankTitle(for: 10), "10TH DAN")
        XCTAssertEqual(FistConstants.rankTitle(for: 22), "10TH DAN")

        var ai = OpponentAI(seed: 0x53)
        ai.setupLevel(0, forFighter: 1)
        XCTAssertEqual(ai.attackMask, 0x7F)
        XCTAssertEqual(ai.responseMask, 0xA3)
        ai.setupLevel(10, forFighter: 1)
        XCTAssertEqual(ai.reactMask, 0x00) // instant reaction at 10th Dan
        XCTAssertEqual(ai.responseMask, 0x7F)
    }

    func testTwoPlayerModeStart() {
        let session = MatchSession(store: HighScoreStore(loadFromDisk: false))
        session.isTwoPlayer = true
        session.startNewGame()
        XCTAssertFalse(session.isDemo)
        XCTAssertFalse(session.fighter0.cpuControlled)
        XCTAssertFalse(session.fighter1.cpuControlled)
        XCTAssertEqual(session.activeTuneID, 3)
    }
}
