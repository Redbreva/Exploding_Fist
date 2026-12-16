import QuartzCore
import ExplodingFistCore

/// Coalesces staggered multi-key transitions (e.g. `Up` + `Right` + `Fire` pressed 1–2 display frames
/// apart) over a 40 ms (~2 PAL tick) window so diagonal moves and attacks register reliably on macOS
/// keyboards without adding any lag to held inputs.
final class KeyboardChordStabilizer: @unchecked Sendable {
    static let p1 = KeyboardChordStabilizer()

    private let windowSeconds: CFTimeInterval = 0.040
    private var stabilizing = false
    private var onsetTime: CFTimeInterval = 0
    private var accumulated = FighterControlInput.neutral
    private var prevWasNeutral = true

    func filter(_ raw: FighterControlInput, now: CFTimeInterval = CACurrentMediaTime()) -> FighterControlInput {
        let rawActive = raw.up || raw.down || raw.left || raw.right || raw.fire
        let aboutFace = raw.aboutFacePressed

        if stabilizing {
            accumulated.up = accumulated.up || raw.up
            accumulated.down = accumulated.down || raw.down
            accumulated.left = accumulated.left || raw.left
            accumulated.right = accumulated.right || raw.right
            accumulated.fire = accumulated.fire || raw.fire

            if !rawActive || (now - onsetTime >= windowSeconds) {
                stabilizing = false
                var emitted = accumulated
                emitted.aboutFacePressed = aboutFace
                prevWasNeutral = !rawActive
                return emitted
            }
            var waitOut = FighterControlInput.neutral
            waitOut.aboutFacePressed = aboutFace
            return waitOut
        }

        if prevWasNeutral && rawActive {
            stabilizing = true
            onsetTime = now
            accumulated = raw
            prevWasNeutral = false
            var waitOut = FighterControlInput.neutral
            waitOut.aboutFacePressed = aboutFace
            return waitOut
        }

        prevWasNeutral = !rawActive
        return raw
    }
}
