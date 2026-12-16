import Foundation

/// Tracks bout Yin-Yang half points (`waza-ari` = 1, `ippon` = 2), 30s clock, `bout_hit_value`
/// tie-breaker, and robed judge decision display state.
public struct ScoringAndJudgeState: Equatable, Sendable {
    public var halfPoints: [Int] = [0, 0]
    public var boutHitValue: [Int] = [0, 0]
    public var timeRemainingSeconds: Int = FistConstants.boutDurationSeconds
    public var frameWithinSecond: Int = 50
    public var timeUp: Bool = false

    /// Judge presentation state when a bout finishes by decision.
    public var judgeVisible: Bool = false
    public var judgeWinnerIndex: Int? = nil // 0 = player 1 (white flag), 1 = player 2/CPU (red flag), nil = draw

    public init() {}

    public mutating func resetForBout() {
        halfPoints = [0, 0]
        boutHitValue = [0, 0]
        timeRemainingSeconds = FistConstants.boutDurationSeconds
        frameWithinSecond = 50
        timeUp = false
        judgeVisible = false
        judgeWinnerIndex = nil
    }

    /// Ticks the 30-second clock (`timer_tick`), paused while falling or during opening bow (`$17`).
    public mutating func tickClock(f0: FighterState, f1: FighterState) {
        guard f0.hitReaction == 0 && f1.hitReaction == 0 && f0.move != MoveTable.boutStartBow else { return }
        guard !timeUp else { return }
        frameWithinSecond -= 1
        if frameWithinSecond <= 0 {
            frameWithinSecond = 50
            if timeRemainingSeconds > 0 {
                timeRemainingSeconds -= 1
            }
            if timeRemainingSeconds == 0 {
                timeUp = true
            }
        }
    }

    /// Evaluates exchange knockdown result: exactly one fighter with `hitReaction != 0` awards points.
    /// Simultaneous hits in the same pass yield zero points.
    /// Returns winner index if someone reached 4 half-points (2 full Yin-Yang).
    public mutating func applyExchangeResult(
        f0: FighterState,
        f1: FighterState,
        isTwoPlayer: Bool,
        isDemo: Bool,
        scores: inout [Int]
    ) -> Int? {
        let hit0 = f0.hitReaction != 0
        let hit1 = f1.hitReaction != 0
        guard hit0 != hit1 else { return nil }

        let attackerIndex = hit1 ? 0 : 1
        let attacker = attackerIndex == 0 ? f0 : f1
        let ptsAward = attacker.hitPointsScored
        let moveVal = MoveTable.scoreHundreds(for: attacker.move) * 100
        let deltaScore = (ptsAward == 2) ? moveVal : (moveVal / 2)

        if isTwoPlayer {
            scores[attackerIndex] = (scores[attackerIndex] + deltaScore) % 1_000_000
            return nil
        }

        if !isDemo && attackerIndex == 0 {
            scores[0] = (scores[0] + deltaScore) % 1_000_000
        }

        halfPoints[attackerIndex] = min(FistConstants.halfPointsToWinBout, halfPoints[attackerIndex] + ptsAward)
        boutHitValue[attackerIndex] += deltaScore

        if halfPoints[attackerIndex] >= FistConstants.halfPointsToWinBout {
            return attackerIndex
        }
        return nil
    }

    /// Resolves time-up decision (`judge_show_winner`): returns `0`, `1`, or `nil` (draw).
    public mutating func resolveTimeUpDecision(emitEvents: inout [GameEvent]) -> Int? {
        let winner: Int?
        if halfPoints[0] > halfPoints[1] {
            winner = 0
        } else if halfPoints[1] > halfPoints[0] {
            winner = 1
        } else if boutHitValue[0] > boutHitValue[1] {
            winner = 0
        } else if boutHitValue[1] > boutHitValue[0] {
            winner = 1
        } else {
            winner = nil
        }

        if let w = winner {
            judgeVisible = true
            judgeWinnerIndex = w
            emitEvents.append(.judgeCall(winnerIndex: w, isDraw: false))
        } else {
            judgeVisible = false
            judgeWinnerIndex = nil
            emitEvents.append(.judgeCall(winnerIndex: nil, isDraw: true))
        }
        return winner
    }
}
