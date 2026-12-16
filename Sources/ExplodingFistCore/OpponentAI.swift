import Foundation

/// Exact port of `ai_opponent.asm` and `ai_tables.asm` across skill levels `0...11` (`NOVICE` to `10TH DAN`).
public struct OpponentAI: Equatable, Sendable {
    public private(set) var lfsr: UInt8 = 0x53

    // Per-fighter AI runtime slots
    public var cpuSkill: [Int] = [0, 0]
    public var aiCommand: [Int] = [MoveTable.stance, MoveTable.stance]
    public var holdTimer: [Int] = [-1, -1]
    public var releaseTimer: [Int] = [0x1F, 0x1F]
    public var attackTimer: [Int] = [-1, -1]
    public var walkTimer: [Int] = [1, 1]
    public var reactTimer: [Int] = [-1, -1]
    public var turning: [Bool] = [false, false]
    public var specialAction: [Int] = [0, 0]

    // Level-configured masks
    public var holdMask: UInt8 = 0x1F
    public var spreadMask: UInt8 = 0x07
    public var attackMask: UInt8 = 0x7F
    public var walkMask: [UInt8] = [0x1F, 0x1F]
    public var stopMask: [UInt8] = [0x3F, 0x3F]
    public var variantMask: UInt8 = 0x8F
    public var responseMask: UInt8 = 0xA3
    public var reactMask: UInt8 = 0x1F

    private var cachedOpponentMoves: [Int] = [MoveTable.stance, MoveTable.stance]

    public init(seed: UInt8 = 0x53) {
        self.lfsr = seed == 0 ? 0x53 : seed
    }

    @discardableResult
    public mutating func nextRandom() -> UInt8 {
        let bit7 = (lfsr & 0x80) != 0
        var v = lfsr &<< 1
        if bit7 { v ^= 0x1D }
        if v == 0 { v = 0x1D }
        lfsr = v
        return v
    }

    public mutating func setupLevel(_ level: Int, forFighter x: Int) {
        let lvl = max(0, min(11, level))
        cpuSkill[x] = lvl
        holdMask = Self.levelHoldMask[lvl]
        releaseTimer = [Int(holdMask), Int(holdMask)]
        spreadMask = Self.levelSpreadMask[lvl]
        variantMask = Self.levelVariantMask[lvl]
        holdTimer = [-1, -1]
        aiCommand = [MoveTable.stance, MoveTable.stance]
        attackMask = Self.levelAttackMask[lvl]
        attackTimer = [-1, -1]
        turning = [false, false]
        specialAction = [0, 0]
        responseMask = Self.levelResponseMask[lvl]
        walkMask[x] = Self.levelWalkMask[min(lvl, Self.levelWalkMask.count - 1)]
        stopMask[x] = Self.levelStopMask[lvl]
        walkTimer = [1, 1]
        reactTimer[x] = -1
        reactMask = Self.levelReactMask[lvl]
    }

    /// Computes next `inputMove` command for fighter `x`.
    public mutating func chooseInput(for fighter: inout FighterState, opponent: FighterState) -> Int {
        let x = fighter.index
        cachedOpponentMoves[opponent.index] = opponent.move

        if opponent.hitReaction != 0 {
            if fighter.move == MoveTable.flyingKick {
                return MoveTable.stance
            }
            if releaseTimer[x] > 0 { releaseTimer[x] -= 1 }
            if releaseTimer[x] == 0 {
                return MoveTable.stance
            }
            return aiCommand[x]
        }

        if specialAction[x] != 0 {
            return dispatchSpecial(action: specialAction[x], x: x, fighter: &fighter, opponent: opponent)
        }

        if !opponent.animReverse && MoveTable.isAttackMove(opponent.move) {
            if fighter.move == MoveTable.lowBlock || fighter.move == MoveTable.highBlock {
                if MoveTable.counter(for: opponent.move) == fighter.move {
                    return aiCommand[x]
                }
                aiCommand[x] = MoveTable.stance
                return MoveTable.stance
            }

            if fighter.move == MoveTable.aboutTurn {
                return aiMovement(fighter: &fighter, opponent: opponent)
            }

            if fighter.move == MoveTable.stance || fighter.move == MoveTable.walkBack || fighter.move == MoveTable.walkForward {
                return reactToAttack(fighter: &fighter, opponent: opponent)
            }

            if fighter.poseHeld || fighter.animReverse {
                aiCommand[x] = MoveTable.stance
                return MoveTable.stance
            }

            if opponent.move == MoveTable.footSweep || opponent.move == MoveTable.backSweep {
                let keepSet: Set<Int> = [MoveTable.footSweep, MoveTable.backSweep, MoveTable.crouch, MoveTable.crouchPunch, MoveTable.lowKick]
                if !keepSet.contains(fighter.move) {
                    aiCommand[x] = MoveTable.stance
                    return MoveTable.stance
                }
            }
            return aiCommand[x]
        }

        return aiMovement(fighter: &fighter, opponent: opponent)
    }

    private mutating func reactToAttack(fighter: inout FighterState, opponent: FighterState) -> Int {
        let x = fighter.index
        guard CombatResolver.isAttackInRange(attacker: opponent, defender: fighter) else {
            return aiMovement(fighter: &fighter, opponent: opponent)
        }

        if reactTimer[x] < 0 {
            let r = Int(nextRandom() & reactMask)
            if r != 0 {
                reactTimer[x] = r
                return aiMovement(fighter: &fighter, opponent: opponent)
            }
        } else if reactTimer[x] > 0 {
            reactTimer[x] -= 1
            if reactTimer[x] > 0 {
                return aiMovement(fighter: &fighter, opponent: opponent)
            }
            reactTimer[x] = -1
        }

        // Choose response
        let masked = nextRandom() & responseMask
        if (masked & 0x80) != 0 {
            return chooseAttack(fighter: fighter, opponent: opponent)
        }
        if (masked & 0x70) != 0 {
            return counterCommand(for: opponent.move, x: x)
        }
        if (masked & 0x0F) != 0 {
            let spec = (opponent.move >= 0 && opponent.move < Self.specialByMove.count) ? Self.specialByMove[opponent.move] : 0
            if spec == 0 {
                return counterCommand(for: opponent.move, x: x)
            }
            specialAction[x] = spec
            return aiCommand[x]
        }

        let cmd = (nextRandom() & 0x80) != 0 ? MoveTable.somersaultForward : MoveTable.lowKick
        aiCommand[x] = cmd
        return cmd
    }

    private mutating func counterCommand(for oppMove: Int, x: Int) -> Int {
        let c = MoveTable.counter(for: oppMove)
        let cmd = c == 0 ? MoveTable.stance : c
        aiCommand[x] = cmd
        return cmd
    }

    private mutating func aiMovement(fighter: inout FighterState, opponent: FighterState) -> Int {
        let x = fighter.index
        if fighter.animReverse {
            return aiCommand[x]
        }

        if fighter.poseHeld {
            if fighter.move == MoveTable.crouch {
                return aiCommand[x]
            }
            if fighter.move == MoveTable.aboutTurn {
                if turning[x] {
                    fighter.move = MoveTable.stance
                    fighter.facing = fighter.facing.toggled
                    fighter.poseHeld = false
                    turning[x] = false
                    aiCommand[x] = MoveTable.stance
                    return MoveTable.stance
                }
                return aiCommand[x]
            }

            if holdTimer[x] < 0 {
                holdTimer[x] = Int(nextRandom() & holdMask) + 5
                return aiCommand[x]
            }
            holdTimer[x] -= 1
            if holdTimer[x] > 0 {
                return aiCommand[x]
            }
            holdTimer[x] = -1
            aiCommand[x] = MoveTable.stance
            return MoveTable.stance
        }

        guard fighter.move == MoveTable.stance || fighter.move == MoveTable.walkBack || fighter.move == MoveTable.walkForward else {
            return aiCommand[x]
        }

        if fighter.facing != opponent.facing {
            let dist = Int8(truncatingIfNeeded: fighter.facing == .right
                ? (opponent.x - fighter.x)
                : (fighter.x - opponent.x))
            if dist >= -43 && dist < 21 { // [$D5..$FF] or [0..$14]
                return runAttackTiming(fighter: fighter, opponent: opponent, signedDistance: Int(dist))
            }
            if dist < -43 {
                return startTurn(x: x)
            }
            return walkDecision(fighter: fighter, x: x)
        } else {
            let dist = Int8(truncatingIfNeeded: fighter.facing == .left
                ? (opponent.x - fighter.x)
                : (fighter.x - opponent.x))
            if dist >= -33 && dist < 31 { // [$DF..$FF] or [0..$1E]
                return runAttackTiming(fighter: fighter, opponent: opponent, signedDistance: Int(dist))
            }
            if dist < -33 {
                return walkDecision(fighter: fighter, x: x)
            }
            return startTurn(x: x)
        }
    }

    private mutating func walkDecision(fighter: FighterState, x: Int) -> Int {
        walkTimer[x] -= 1
        if walkTimer[x] > 0 {
            return aiCommand[x]
        }
        if fighter.move == MoveTable.walkForward {
            let st = Int(nextRandom() & stopMask[x])
            if st != 0 {
                walkTimer[x] = st
                aiCommand[x] = MoveTable.stance
                return MoveTable.stance
            }
        }
        let wt = Int(nextRandom() & walkMask[x])
        walkTimer[x] = wt == 0 ? 256 : wt
        aiCommand[x] = MoveTable.walkForward
        return MoveTable.walkForward
    }

    private mutating func startTurn(x: Int) -> Int {
        aiCommand[x] = MoveTable.aboutTurn
        turning[x] = true
        return MoveTable.aboutTurn
    }

    private mutating func runAttackTiming(fighter: FighterState, opponent: FighterState, signedDistance: Int) -> Int {
        let x = fighter.index
        if attackTimer[x] < 0 {
            attackTimer[x] = Int(nextRandom() & attackMask)
            if attackTimer[x] != 0 {
                aiCommand[x] = MoveTable.stance
                return MoveTable.stance
            }
        }
        if attackTimer[x] > 0 {
            attackTimer[x] -= 1
            if attackTimer[x] > 0 {
                aiCommand[x] = MoveTable.stance
                return MoveTable.stance
            }
            attackTimer[x] = -1
        }
        return chooseAttack(fighter: fighter, opponent: opponent, explicitDistance: signedDistance)
    }

    private mutating func chooseAttack(fighter: FighterState, opponent: FighterState, explicitDistance: Int? = nil) -> Int {
        let x = fighter.index
        if fighter.facing != opponent.facing {
            if opponent.move == MoveTable.lowBlock {
                let cmd = Self.replyToLowBlock[Int(nextRandom() & 0x03)]
                aiCommand[x] = cmd
                return cmd
            }
            if opponent.move == MoveTable.highBlock {
                let cmd = Self.replyToHighBlock[Int(nextRandom() & 0x03)]
                if cmd == MoveTable.crouchPunch { return startCrouchPunch(x: x) }
                aiCommand[x] = cmd
                return cmd
            }
            let d = explicitDistance ?? (fighter.facing == .right ? (opponent.x - fighter.x) : (fighter.x - opponent.x))
            let spread = Int(nextRandom() & spreadMask)
            let idx = max(0, min(Self.attackFacingTable.count - 1, (d &+ 0x33) &+ spread))
            var chosen = Self.attackFacingTable[idx]

            if chosen == MoveTable.flyingKick {
                if cpuSkill[x] >= 7 { chosen = MoveTable.walkForward }
                aiCommand[x] = chosen
                return chosen
            }

            chosen = substituteMove(chosen, opponentMove: opponent.move)
            if chosen == MoveTable.footSweep {
                if cpuSkill[x] < 2 { return aiCommand[x] }
                aiCommand[x] = chosen
                return chosen
            }
            if chosen == MoveTable.crouchPunch {
                return startCrouchPunch(x: x)
            }
            if chosen == MoveTable.roundhouse || chosen == MoveTable.backSweep {
                return attackVariant(move: chosen, x: x)
            }
            aiCommand[x] = chosen
            return chosen
        } else {
            let d = explicitDistance ?? (fighter.facing == .left ? (opponent.x - fighter.x) : (fighter.x - opponent.x))
            let spread = Int(nextRandom() & spreadMask)
            let idx = max(0, min(Self.attackSameFacingTable.count - 1, (d &+ 0x29) &+ spread))
            var chosen = Self.attackSameFacingTable[idx]
            chosen = substituteMove(chosen, opponentMove: opponent.move)
            if chosen == MoveTable.roundhouse || chosen == MoveTable.backSweep {
                return attackVariant(move: chosen, x: x)
            }
            aiCommand[x] = chosen
            return chosen
        }
    }

    private mutating func startCrouchPunch(x: Int) -> Int {
        specialAction[x] = 5
        aiCommand[x] = MoveTable.crouch
        return MoveTable.crouch
    }

    private func substituteMove(_ chosen: Int, opponentMove: Int) -> Int {
        if opponentMove == MoveTable.footSweep || opponentMove == MoveTable.backSweep ||
            opponentMove == MoveTable.crouch || opponentMove == MoveTable.crouchPunch {
            return Self.moveSubstitute[max(0, min(chosen, Self.moveSubstitute.count - 1))]
        }
        return chosen
    }

    private mutating func attackVariant(move: Int, x: Int) -> Int {
        let v = nextRandom() & variantMask
        if (v & 0x80) != 0 {
            return startTurn(x: x)
        }
        if v >= 0x40 {
            aiCommand[x] = MoveTable.walkBack
            return MoveTable.walkBack
        }
        let chosen = (v >= 0x20) ? MoveTable.somersaultBack : move
        aiCommand[x] = chosen
        return chosen
    }

    private mutating func dispatchSpecial(action: Int, x: Int, fighter: inout FighterState, opponent: FighterState) -> Int {
        switch action {
        case 1:
            if cpuSkill[x] < 7 {
                if opponent.move == MoveTable.stance {
                    specialAction[x] = 0
                    aiCommand[x] = MoveTable.footSweep
                    return MoveTable.footSweep
                }
            } else if opponent.frame == 0x19 {
                specialAction[x] = 0
                aiCommand[x] = MoveTable.footSweep
                return MoveTable.footSweep
            }
            aiCommand[x] = MoveTable.crouch
            return MoveTable.crouch
        case 2:
            if fighter.move == MoveTable.footSweep {
                specialAction[x] = 0
                return aiCommand[x]
            }
            aiCommand[x] = MoveTable.footSweep
            return MoveTable.footSweep
        case 3:
            specialAction[x] = 0
            aiCommand[x] = MoveTable.flyingKick
            return MoveTable.flyingKick
        case 4:
            specialAction[x] = 0
            aiCommand[x] = MoveTable.somersaultForward
            return MoveTable.somersaultForward
        case 5:
            if fighter.poseHeld {
                specialAction[x] = 0
                aiCommand[x] = MoveTable.crouchPunch
                return MoveTable.crouchPunch
            }
            aiCommand[x] = MoveTable.crouch
            return MoveTable.crouch
        case 6:
            specialAction[x] = 0
            let cmd = (nextRandom() & 0x80) != 0 ? MoveTable.steppingLowPunch : MoveTable.highPunch
            aiCommand[x] = cmd
            return cmd
        case 7:
            specialAction[x] = 0
            let cmd = (fighter.facing.rawValue != cachedOpponentMoves[0]) ? MoveTable.backSweep : MoveTable.footSweep
            aiCommand[x] = cmd
            return cmd
        case 8:
            if (nextRandom() & 0x80) != 0 {
                specialAction[x] = 5
                return dispatchSpecial(action: 5, x: x, fighter: &fighter, opponent: opponent)
            }
            return dispatchSpecial(action: 6, x: x, fighter: &fighter, opponent: opponent)
        case 9:
            if cpuSkill[x] >= 7 && (nextRandom() & 0x80) == 0 {
                specialAction[x] = 0
                aiCommand[x] = MoveTable.highKick
                return MoveTable.highKick
            }
            specialAction[x] = 1
            return dispatchSpecial(action: 1, x: x, fighter: &fighter, opponent: opponent)
        default:
            specialAction[x] = 0
            return aiCommand[x]
        }
    }

    // MARK: - Authentic Lookup Tables (`ai_tables.asm`)

    private static let attackFacingTable: [Int] = [
        0x01,0x01,0x01,0x03,0x03,0x01,0x01,0x02, 0x10,0x10,0x03,0x10,0x10,0x10,0x02,0x10,
        0x10,0x10,0x09,0x10,0x08,0x10,0x0F,0x0F, 0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,
        0x0F,0x0F,0x02,0x02,0x03,0x02,0x03,0x08, 0x02,0x03,0x02,0x02,0x03,0x03,0x09,0x03,
        0x18,0x18,0x06,0x18,0x06,0x18,0x06,0x07, 0x11,0x06,0x18,0x07,0x0D,0x11,0x0B,0x0B,
        0x0E,0x0C,0x0A,0x0E,0x0A,0x0E,0x0A,0x0A, 0x01,0x02,0x01,0x03,0x01,0x01,0x01,0x01
    ]

    private static let attackSameFacingTable: [Int] = [
        0x02,0x02,0x03,0x03,0x03,0x02,0x03,0x02, 0x0A,0x0E,0x0A,0x0C,0x0E,0x0C,0x0E,0x0A,
        0x0B,0x11,0x0D,0x0C,0x0B,0x18,0x06,0x11, 0x06,0x06,0x18,0x18,0x02,0x02,0x02,0x09,
        0x08,0x03,0x03,0x03,0x02,0x03,0x09,0x03, 0x03,0x02,0x02,0x08,0x03,0x02,0x0F,0x0F,
        0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x03, 0x03,0x02,0x02,0x03,0x02,0x03,0x10,0x10,
        0x10,0x10,0x10,0x10,0x10,0x10,0x10,0x03, 0x03,0x02,0x03,0x02,0x03,0x03,0x02
    ]

    private static let moveSubstitute: [Int] = [
        0x01,0x01,0x02,0x03,0x04,0x05,0x0B,0x0A, 0x08,0x09,0x0A,0x0B,0x0A,0x0B,0x0A,0x10,
        0x10,0x0A,0x12,0x13,0x14,0x15,0x16,0x17, 0x0B
    ]

    private static let specialByMove: [Int] = [
        0,0,0,0,0,0,8,2, 0,0,4,3,2,0,9,4, 7,2,0,0,0,0,0,0, 6
    ]

    private static let replyToLowBlock: [Int] = [0x06, 0x0D, 0x0E, 0x11]
    private static let replyToHighBlock: [Int] = [0x07, 0x0B, 0x0C, 0x18]

    private static let levelHoldMask: [UInt8] = [0x1F,0x1F,0x0F,0x0F,0x0F,0x0F,0x07,0x07,0x07,0x07,0x07,0x07]
    private static let levelSpreadMask: [UInt8] = [0x07,0x07,0x07,0x07,0x07,0x03,0x03,0x03,0x03,0x03,0x03,0x03]
    private static let levelAttackMask: [UInt8] = [0x7F,0x1F,0x0F,0x0F,0x0F,0x07,0x7F,0x1F,0x07,0x0F,0x3F,0x1F]
    private static let levelWalkMask: [UInt8] = [0x1F,0x3F,0x1F,0x3F,0x3F,0x3F,0x3F,0x3F,0x1F,0x3F,0x3F,0x3F]
    private static let levelStopMask: [UInt8] = [0x3F,0x3F,0x1F,0x3F,0x1F,0x1F,0x0F,0x00,0x0F,0x07,0x1F,0x0F]
    private static let levelVariantMask: [UInt8] = [0x8F,0x2F,0x4F,0xFF,0x8F,0xE0,0x87,0xE7,0xE7,0x27,0xFF,0x8F]
    private static let levelResponseMask: [UInt8] = [0xA3,0xB2,0xF1,0xF0,0x70,0x8F,0x7F,0x0F,0x7F,0x7F,0x7F,0x7F]
    private static let levelReactMask: [UInt8] = [0x1F,0x0F,0x07,0x03,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00]
}
