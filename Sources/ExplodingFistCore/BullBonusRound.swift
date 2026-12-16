import Foundation

/// Exact port of the v2 Charging Bull bonus round (`bull_round_12f8.asm`).
public struct BullBonusRound: Equatable, Sendable {
    public enum Phase: Int, Equatable, Sendable {
        case charging = 0
        case bullHitPlayer = 1
        case bullStopped = 0x80
    }

    public var bullX: Int = FistConstants.bullStartX
    public var prevBullX: Int = FistConstants.bullStartX
    public var bullY: Int = FistConstants.floorY
    public var bullFrame: Int = 0x3C
    public var animScript: Int = MoveTable.animBullCharge
    public var stepIndex: Int = -1
    public var frameDelay: Int = 1
    public var stepDX: Int = 0
    public var phase: Phase = .charging
    public var sfxDone: Bool = true
    public var finished: Bool = false
    public var knockdownOccurred: Bool = false
    public var awardPoints: Int = 0

    /// `bull_reach_by_frame` (`$142F`): 59 entries for fighter frames `$00...$3A`. `0x80` = out of reach.
    public static let reachByFighterFrame: [Int] = [
        0x12,0x12,0x13,0x12,0x13,0x0F,0x18,0x14, 0x0F,0x14,0x80,0x12,0x13,0x05,0x13,0x10,
        0x11,0x0F,0x05,0x14,0x80,0x80,0x80,0x80, 0x11,0x15,0x1A,0x12,0x15,0x17,0x12,0x1A,
        0x80,0x80,0x0A,0x10,0x13,0x80,0x80,0x80, 0x80,0x80,0x80,0x80,0x80,0x80,0x80,0x80,
        0x15,0x15,0x12,0x16,0x0D,0x80,0x80,0x80, 0x80,0x04,0x80
    ]

    public init() {}

    public mutating func reset(fighter: inout FighterState) {
        fighter.resetForExchange(startX: FistConstants.startXPlayer0, facing: .right, startWithBow: false)
        bullX = FistConstants.bullStartX
        prevBullX = FistConstants.bullStartX
        bullY = FistConstants.floorY
        bullFrame = 0x3C
        animScript = MoveTable.animBullCharge
        stepIndex = -1
        frameDelay = 1
        stepDX = 0
        phase = .charging
        sfxDone = true
        finished = false
        knockdownOccurred = false
        awardPoints = 0
    }

    /// Runs one 50 Hz tick of the bull bonus round. Returns bonus points earned if finished on this tick.
    public mutating func step(
        fighter: inout FighterState,
        control: FighterControlInput,
        scores: inout [Int],
        emitEvents: inout [GameEvent]
    ) {
        guard !finished else { return }

        if phase == .charging {
            let dist = bullX - fighter.x
            // 1. Check stop condition: new frame $0D at distance 25..29 ($19..$1D)
            if fighter.frame == 0x0D && fighter.animFrameTick && dist >= 0x19 && dist <= 0x1D {
                awardPoints = 3000
                scores[0] = (scores[0] + 3000) % 1_000_000
                phase = .bullStopped
                animScript = MoveTable.animBullHit
                stepIndex = -1
                frameDelay = 1
                stepDX = 0
                emitEvents.append(.bullStopped(x: bullX))
                emitEvents.append(.controllerRumble(playerIndex: 0, low: 1.0, high: 0.9, ms: 260))
            } else if bullX >= fighter.x {
                // 2. Check bull contact hit test against fighter frame reach
                let fIdx = max(0, min(Self.reachByFighterFrame.count - 1, fighter.frame))
                let reach = Self.reachByFighterFrame[fIdx]
                if reach != 0x80 && dist <= reach {
                    fighter.hitReaction = MoveTable.hitReaction16
                    phase = .bullHitPlayer
                    emitEvents.append(.bullHitPlayer(x: fighter.x))
                    emitEvents.append(.controllerRumble(playerIndex: 0, low: 0.95, high: 0.7, ms: 280))
                }
            }
        }

        // 3. Step fighter unless knocked down (`bout_knockdown == 0`)
        if !knockdownOccurred {
            if fighter.hitReaction != 0 {
                fighter.inputMove = fighter.hitReaction
            } else {
                fighter.inputMove = MoveTable.mapControlInput(control, facing: fighter.facing)
                fighter.fixInput(against: fighter, allowBlockCheck: false)
            }
            fighter.updateMoveState(emitEvents: &emitEvents)
            fighter.startAndStepAnimation(emitEvents: &emitEvents)
            var kd = 0
            if fighter.handleAnimationEnd(boutKnockdown: &kd) {
                knockdownOccurred = true
            }
        }

        // 4. Step bull animation
        stepBullAnimation(fighter: fighter, scores: &scores, emitEvents: &emitEvents)
    }

    private mutating func stepBullAnimation(
        fighter: FighterState,
        scores: inout [Int],
        emitEvents: inout [GameEvent]
    ) {
        prevBullX = bullX
        frameDelay -= 1
        if frameDelay <= 0 {
            let script = MoveTable.script(for: animScript)
            guard !script.isEmpty else { return }
            stepIndex += 1
            if stepIndex >= script.count {
                // Animation ended
                if phase == .bullStopped {
                    finished = true
                    return
                }
                if bullX == 0 {
                    bullX = 0x0C
                    animScript = MoveTable.animBullExitTwoCols
                    stepIndex = -1
                    frameDelay = 1
                    stepDX = 0
                } else if bullX == 2 {
                    bullX = 0x0E
                    animScript = MoveTable.animBullExitOneCol
                    stepIndex = -1
                    frameDelay = 1
                    stepDX = 0
                } else if bullX == 1 {
                    if fighter.hitReaction == 0 && !knockdownOccurred {
                        awardPoints = 500
                        scores[0] = (scores[0] + 500) % 1_000_000
                    }
                    finished = true
                    return
                } else {
                    animScript = MoveTable.animBullCharge
                    stepIndex = -1
                    frameDelay = 1
                    stepDX = 0
                }
                emitEvents.append(.bullStep(x: bullX))
                stepBullAnimation(fighter: fighter, scores: &scores, emitEvents: &emitEvents)
                return
            }
            let step = script[stepIndex]
            frameDelay = step.delay
            bullFrame = step.frame
            stepDX = step.dx
        }
        bullX = max(0, bullX + stepDX)
    }
}
