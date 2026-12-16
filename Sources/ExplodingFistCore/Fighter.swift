import Foundation

/// Per-fighter runtime state matching the 1985 6502/Z80 fighter state machine (`fighter_moves.asm` / `anim_step.asm`).
public struct FighterState: Equatable, Sendable {
    public var index: Int
    public var x: Int
    public var y: Int
    public var prevX: Int
    public var prevY: Int
    public var facing: Facing
    public var cpuControlled: Bool

    public var move: Int = MoveTable.boutStartBow
    public var inputMove: Int = MoveTable.stance
    public var frame: Int = 0x1A

    public var animNumber: Int = 0
    public var animStarted: Int = 0
    public var animStepIndex: Int = 0
    public var animFrameDelay: Int = 1
    public var animStepDX: Int = 0
    public var animStepDY: Int = 0
    public var animReverse: Bool = false
    public var animFinished: Bool = false
    public var animFrameTick: Bool = false
    public var poseHeld: Bool = false

    public var hitReaction: Int = 0
    public var hitPointsScored: Int = 0 // 2 = full point, 1 = half point
    public var knockdownDelay: Int = FistConstants.knockdownFreezeFrames

    public init(index: Int, x: Int, facing: Facing, cpuControlled: Bool) {
        self.index = index
        self.x = x
        self.y = FistConstants.floorY
        self.prevX = x
        self.prevY = FistConstants.floorY
        self.facing = facing
        self.cpuControlled = cpuControlled
    }

    public mutating func resetForExchange(startX: Int, facing: Facing, startWithBow: Bool = true) {
        self.x = startX
        self.y = FistConstants.floorY
        self.prevX = startX
        self.prevY = FistConstants.floorY
        self.facing = facing
        self.move = startWithBow ? MoveTable.boutStartBow : MoveTable.stance
        self.inputMove = self.move
        self.frame = startWithBow ? 0x1A : 0x00
        self.animNumber = 0
        self.animStarted = 0
        self.animStepIndex = 0
        self.animFrameDelay = 1
        self.animStepDX = 0
        self.animStepDY = 0
        self.animReverse = false
        self.animFinished = false
        self.animFrameTick = false
        self.poseHeld = false
        self.hitReaction = 0
        self.hitPointsScored = 0
        self.knockdownDelay = FistConstants.knockdownFreezeFrames
    }

    /// Runs `move_fix_input` before state transition.
    public mutating func fixInput(against opponent: FighterState, allowBlockCheck: Bool = true) {
        if allowBlockCheck && inputMove == MoveTable.walkBack {
            if move == MoveTable.lowBlock || move == MoveTable.highBlock {
                inputMove = move
                return
            }
            if !opponent.animReverse && !opponent.poseHeld &&
                opponent.move != MoveTable.backSweep && opponent.move != MoveTable.footSweep &&
                MoveTable.isAttackMove(opponent.move) &&
                CombatResolver.isAttackInRange(attacker: opponent, defender: self) {
                let blockMove = MoveTable.counter(for: opponent.move)
                if blockMove != 0 {
                    inputMove = blockMove
                }
            }
            return
        }

        if inputMove == MoveTable.crouchPunch {
            if move != MoveTable.crouch && move != MoveTable.crouchPunch {
                inputMove = MoveTable.steppingLowPunch
            }
        }
    }

    /// Runs `move_update_state`.
    public mutating func updateMoveState(emitEvents: inout [GameEvent]) {
        if inputMove == MoveTable.hitReaction1A || inputMove == MoveTable.hitReaction1B || inputMove == MoveTable.hitReaction16 {
            if knockdownDelay > 0 {
                knockdownDelay -= 1
                poseHeld = true
                return
            }
            move = inputMove
            y = FistConstants.floorY
            poseHeld = false
            animReverse = false
            if animFrameTick && (frame == 0x2C || frame == 0x28) {
                emitEvents.append(.floorImpact(fighterIndex: index, x: x))
            }
            return
        }

        if inputMove == move {
            return
        }

        if move == MoveTable.stance {
            if inputMove == MoveTable.backKick {
                move = MoveTable.aboutTurn
            } else if inputMove == MoveTable.crouchPunch || inputMove == MoveTable.backSweep || inputMove == MoveTable.footSweep {
                move = MoveTable.crouch
            } else {
                move = inputMove
            }
            return
        }

        if inputMove == MoveTable.footSweep || inputMove == MoveTable.backSweep || inputMove == MoveTable.crouchPunch {
            if move == MoveTable.crouch {
                if poseHeld {
                    move = inputMove
                }
            } else if move == MoveTable.aboutTurn {
                animReverse = true
            }
            return
        }

        if move == MoveTable.aboutTurn {
            if inputMove == MoveTable.backKick {
                if poseHeld {
                    move = inputMove
                }
                return
            }
        } else if move == MoveTable.backKick {
            if poseHeld {
                move = MoveTable.backKickReturn
                animReverse = true
                animStarted = 0
                poseHeld = false
                return
            }
        }

        let rmode = MoveTable.returnMode(move)
        switch rmode {
        case .switchImmediate:
            poseHeld = false
            move = (inputMove == MoveTable.backKick) ? MoveTable.aboutTurn : inputMove
        case .holdAndRetract:
            animReverse = true
            poseHeld = false
        case .runToCompletion:
            poseHeld = false
        }
    }

    /// Runs `move_start_anim` + `anim_update`.
    public mutating func startAndStepAnimation(emitEvents: inout [GameEvent]) {
        if move != animStarted {
            animNumber = move
            if MoveTable.isAttackMove(move) {
                emitEvents.append(.attackSwish(fighterIndex: index, move: move, x: x))
                if move == MoveTable.flyingKick || move == MoveTable.highKick || move == MoveTable.roundhouse || move == MoveTable.backKick {
                    emitEvents.append(.kiaiShout(fighterIndex: index, x: x))
                }
            }
            if move == MoveTable.lowBlock || move == MoveTable.highBlock {
                emitEvents.append(.blocked(defenderIndex: index, x: x))
            }
            animStarted = 0
            poseHeld = false
        } else if poseHeld {
            animNumber = 0
        } else {
            animNumber = animStarted
        }

        updateAnimation()
    }

    public mutating func updateAnimation() {
        prevX = x
        prevY = y
        guard animNumber != 0 else {
            animFrameTick = false
            return
        }
        if animStarted == 0 {
            setupAnimation(animNumber)
        }
        stepAnimation()
    }

    public mutating func setupAnimation(_ scriptID: Int) {
        animNumber = scriptID
        animStarted = scriptID
        animFinished = false
        animStepDX = 0
        animStepDY = 0
        animFrameDelay = 1
        let script = MoveTable.script(for: scriptID)
        animStepIndex = animReverse ? max(0, script.count - 1) : 0
        // Note: on fresh setup in 6502, anim_step_offset starts at 0 and decrements animFrameDelay (1 -> 0), loading step 0 on the first frame!
        if !animReverse {
            animStepIndex = -1
        } else {
            // Reversing mid-script runs backwards from current step index; when called freshly on move $15 it starts from last step.
            animStepIndex = script.count
        }
    }

    private mutating func setupContinueCrouch() {
        animNumber = MoveTable.crouch
        move = MoveTable.crouch
        setupAnimation(MoveTable.crouch)
        animReverse = false
        // Skips to last crouch step (7 frames of $0C) matching `anim_end_back_to_crouch` (`anim_step_offset = 8`, next adds 4 -> step 3).
        animStepIndex = 2
    }

    private mutating func stepAnimation() {
        let script = MoveTable.script(for: animNumber)
        guard !script.isEmpty else {
            animNumber = 0
            animFinished = true
            animFrameTick = false
            return
        }
        animFrameDelay -= 1
        if animFrameDelay <= 0 {
            animFrameTick = true
            if animReverse {
                if animStepIndex <= 0 {
                    animNumber = 0
                    animFinished = true
                    animFrameDelay = 1
                    animFrameTick = false
                    return
                }
                animStepIndex -= 1
            } else {
                let nextIndex = animStepIndex + 1
                if nextIndex >= script.count {
                    animNumber = 0
                    animFrameTick = false
                    animFinished = true
                    animFrameDelay = 1
                    return
                }
                animStepIndex = nextIndex
            }
            let step = script[animStepIndex]
            animFrameDelay = step.delay
            frame = step.frame
            animStepDX = step.dx
            animStepDY = step.dy
        } else {
            animFrameTick = false
        }

        // Apply movement delta
        y += animStepDY
        let moveLeft = (facing == .left) != animReverse
        x += moveLeft ? -animStepDX : animStepDX

        // Check X bounds (`$3B+` bull frames bypass limits)
        if frame < 0x3B {
            let minX = facing == .right ? FistConstants.xMinFacingRight : FistConstants.xMinFacingLeft
            let maxX = facing == .right ? FistConstants.xMaxFacingRight : FistConstants.xMaxFacingLeft
            if x < minX { x = minX }
            if x > maxX { x = maxX }
        }
    }

    /// Runs `move_anim_end`. Returns true if knockdown just finished.
    @discardableResult
    public mutating func handleAnimationEnd(boutKnockdown: inout Int, onAISetStand: (() -> Void)? = nil) -> Bool {
        guard animFinished else { return false }
        animFinished = false

        if hitReaction != 0 {
            boutKnockdown = hitReaction
            return true
        }

        if animReverse {
            if move == MoveTable.backKick || move == MoveTable.backKickReturn {
                facing = facing.toggled
            }
            animReverse = false
            poseHeld = false
            animStarted = 0
            if move == MoveTable.footSweep || move == MoveTable.backSweep || move == MoveTable.crouchPunch {
                setupContinueCrouch()
                return false
            }
            move = MoveTable.stance
            return false
        }

        if MoveTable.returnMode(move) == .holdAndRetract {
            poseHeld = true
            return false
        }

        move = MoveTable.stance
        onAISetStand?()
        animStarted = 0
        return false
    }

    /// Starts one of the shared non-combat script sequences (`script_bout_end_pose`, `script_bout_start`, etc.).
    public mutating func startDirectScript(_ scriptID: Int, reverse: Bool = false) {
        move = scriptID
        animReverse = reverse
        poseHeld = false
        animStarted = 0
        setupAnimation(scriptID)
    }
}
