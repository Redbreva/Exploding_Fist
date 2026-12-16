import Foundation

/// Exact port of `hit_test.asm`: evaluates hit frames, hit-zone tables, reach windows,
/// reaction selection, and `hit_range_test` blocking/AI range window.
public enum CombatResolver {
    /// Checks whether `attacker` scores on `defender` on this tick (`hit_check` + `hit_test`).
    public static func evaluateHit(
        attacker: inout FighterState,
        defender: inout FighterState,
        emitEvents: inout [GameEvent]
    ) {
        guard MoveTable.isAttackMove(attacker.move),
              attacker.animFrameTick,
              !attacker.animReverse,
              !attacker.poseHeld,
              attacker.frame == MoveTable.hitFrame(for: attacker.move)
        else { return }

        guard defender.frame >= 0 && defender.frame < 0x3B else { return }

        let sameFacing = attacker.facing == defender.facing
        let zoneTable = sameFacing
            ? MoveTable.hitZoneSameFacing[attacker.move]
            : MoveTable.hitZoneFacing[attacker.move]

        guard let table = zoneTable, defender.frame < table.count else { return }
        let rawExtent = table[defender.frame]
        if rawExtent == 0x80 { return } // Cannot hit this pose

        let extent = Int(Int8(bitPattern: rawExtent)) + 128

        let signedDelta: Int
        if !sameFacing {
            signedDelta = attacker.facing == .right
                ? (defender.x - attacker.x)
                : (attacker.x - defender.x)
        } else {
            signedDelta = attacker.facing == .right
                ? (attacker.x - defender.x)
                : (defender.x - attacker.x)
        }
        let dist = signedDelta + 128

        let reachType = MoveTable.reachType(for: attacker.move)
        let fReach = MoveTable.fullReach(for: attacker.move)
        let hReach = MoveTable.halfReach(for: attacker.move)

        var awardedPoints = 0 // 2 = full, 1 = half

        if !sameFacing {
            if reachType == 0 {
                // Full: extent - fullReach <= dist <= extent; Half: extent - halfReach <= dist < extent - fullReach
                if dist <= extent && dist >= extent - fReach {
                    awardedPoints = 2
                } else if dist < extent - fReach && dist >= extent - hReach {
                    awardedPoints = 1
                }
            } else {
                // Full: extent <= dist < extent + fullReach; Half: extent + fullReach <= dist < extent + halfReach
                if dist >= extent && dist < extent + fReach {
                    awardedPoints = 2
                } else if dist >= extent + fReach && dist < extent + hReach {
                    awardedPoints = 1
                }
            }
        } else {
            // Same-facing rules mirror the sign/bounds (`hit_same_facing_zone`)
            if reachType == 0 {
                if dist >= extent && dist < extent + fReach {
                    awardedPoints = 2
                } else if dist >= extent + fReach && dist < extent + hReach {
                    awardedPoints = 1
                }
            } else {
                if dist <= extent && dist >= extent - fReach {
                    awardedPoints = 2
                } else if dist < extent - fReach && dist >= extent - hReach {
                    awardedPoints = 1
                }
            }
        }

        guard awardedPoints > 0 else { return }

        attacker.hitPointsScored = awardedPoints

        let reaction: Int
        if !sameFacing {
            if reachType != 0 {
                reaction = MoveTable.hitReaction1A
            } else if attacker.move == MoveTable.steppingLowPunch ||
                        attacker.move == MoveTable.crouchPunch ||
                        attacker.move == MoveTable.midKick {
                reaction = MoveTable.hitReaction1B
            } else {
                reaction = MoveTable.hitReaction16
            }
        } else {
            reaction = (reachType == 0) ? MoveTable.hitReaction1A : MoveTable.hitReaction16
        }

        defender.hitReaction = reaction
        let movePts = MoveTable.scoreHundreds(for: attacker.move) * 100
        let scoreAwarded = (awardedPoints == 2) ? movePts : (movePts / 2)

        emitEvents.append(.strikeLanded(
            attackerIndex: attacker.index,
            move: attacker.move,
            isFullPoint: awardedPoints == 2,
            pointsAwarded: scoreAwarded,
            reaction: reaction,
            x: defender.x
        ))
        emitEvents.append(.controllerRumble(playerIndex: 0, low: awardedPoints == 2 ? 0.9 : 0.55, high: 0.85, ms: awardedPoints == 2 ? 220 : 120))
        emitEvents.append(.controllerRumble(playerIndex: 1, low: awardedPoints == 2 ? 0.9 : 0.55, high: 0.85, ms: awardedPoints == 2 ? 220 : 120))
    }

    /// Port of `hit_range_test` (`$2D01`): checks whether `attacker`'s current attack threatens `defender`
    /// for auto-blocking (`move_fix_input`) and OpponentAI danger reaction.
    public static func isAttackInRange(attacker: FighterState, defender: FighterState) -> Bool {
        let rt = MoveTable.reachType(for: attacker.move)
        if defender.facing != attacker.facing {
            guard rt == 0 else { return false }
            let d = (defender.facing == .right)
                ? (attacker.x - defender.x)
                : (defender.x - attacker.x)
            return d >= -17 && d <= 19
        } else {
            guard rt != 0 else { return false }
            let d = (defender.facing == .right)
                ? (defender.x - attacker.x)
                : (attacker.x - defender.x)
            return d >= 3 && d <= 31
        }
    }
}
