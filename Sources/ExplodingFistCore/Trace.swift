import Foundation

/// Deterministic simulation trace runner (`ExplodingFistApp --trace`) verifying bit-identical
/// 50 Hz PAL execution across scripted combat and Charging Bull sequences.
public enum Trace {
    public struct TraceResult: Equatable, Sendable {
        public let summary: String
        public let checksum: UInt64
    }

    public static func runDeterministicTrace() -> TraceResult {
        let store = HighScoreStore(loadFromDisk: false)
        let session = MatchSession(store: store)
        session.startNewGame()

        var hash: UInt64 = 0xcbf29ce484222325
        func mix(_ value: Int) {
            hash ^= UInt64(bitPattern: Int64(value))
            hash &*= 0x100000001b3
        }

        // Scripted 300-tick combat exchange sequence (walk in, sweep, mid kick, high kick, block)
        for t in 0..<300 {
            var p1 = FighterControlInput()
            if t >= 75 && t < 115 { p1.right = true }
            else if t >= 120 && t < 135 { p1.right = true; p1.fire = true } // mid kick
            else if t >= 145 && t < 165 { p1.down = true } // crouch
            else if t >= 165 && t < 180 { p1.down = true; p1.fire = true } // sweep
            else if t >= 200 && t < 235 { p1.up = true; p1.fire = true } // flying kick

            session.step(p1: p1, p2: .neutral)
            let snap = session.snapshot(alpha: 0)
            mix(snap.fighter0.x)
            mix(snap.fighter0.frame)
            mix(snap.fighter1.x)
            mix(snap.fighter1.frame)
            mix(snap.scores[0])
            mix(snap.halfPoints[0])
            mix(snap.halfPoints[1])
        }

        // Scripted Bull bonus round (crouch -> down-forward strike at stop window)
        session.startBullBonusDirect(atRank: 3)
        for t in 0..<180 {
            var p1 = FighterControlInput()
            if t >= 75 && t < 96 { p1.down = true }
            else if t >= 96 && t < 110 { p1.down = true; p1.right = true }
            session.step(p1: p1, p2: .neutral)
            let snap = session.snapshot(alpha: 0)
            mix(snap.bull.x)
            mix(snap.bull.frame)
            mix(snap.scores[0])
        }

        let finalSnap = session.snapshot(alpha: 0)
        let hex = String(format: "%016llx", hash)
        let text = "TRACE OK ticks=480 score=\(finalSnap.scores[0]) halfPoints=\(finalSnap.halfPoints[0]):\(finalSnap.halfPoints[1]) hash=\(hex)\n"
        return TraceResult(summary: text, checksum: hash)
    }

    public static func run() -> String {
        runDeterministicTrace().summary
    }
}
