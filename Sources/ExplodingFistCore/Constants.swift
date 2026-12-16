import Foundation

/// Core architectural constants matching the 1985 PAL simulation.
public enum FistConstants {
    public static let palTickRate: Double = 50.0
    public static let palTickDuration: Double = 1.0 / 50.0

    /// Classic logical picture dimensions (`256x192` ZX Spectrum 4:3 picture inside `1024x832` BBC frame).
    public static let classicWidth = 256
    public static let classicHeight = 192
    public static let pictureWidth = 1024.0
    public static let pictureHeight = 768.0

    /// Arena coordinates in 1985 units (1 unit = 2 C64 hires pixels).
    public static let floorY = 0x50 // 80
    public static let startXPlayer0 = 0x3E // 62
    public static let startXPlayer1 = 0x5A // 90
    public static let bullStartX = 0xB0 // 176

    /// Facing 0 = right, Facing 1 = left. Matches `fighter_x_min` / `fighter_x_max`.
    public static let xMinFacingRight = 0x0C // 12
    public static let xMaxFacingRight = 0x95 // 149
    public static let xMinFacingLeft = 0x00  // 0
    public static let xMaxFacingLeft = 0x89  // 137

    public static let boutDurationSeconds = 30
    public static let halfPointsToWinBout = 4 // 2 full Yin-Yang (ippon) = 4 half points (waza-ari)
    public static let knockdownFreezeFrames = 8
    public static let maxDanRank = 10

    /// Rank titles (`NOVICE`, `1ST DAN` ... `10TH DAN`).
    public static func rankTitle(for rankIndex: Int) -> String {
        let clamped = max(0, min(maxDanRank, rankIndex))
        if clamped == 0 { return "NOVICE" }
        let suffix: String
        switch clamped {
        case 1: suffix = "ST"
        case 2: suffix = "ND"
        case 3: suffix = "RD"
        default: suffix = "TH"
        }
        return "\(clamped)\(suffix) DAN"
    }
}

/// Player control direction & fire state (world space: left/right are screen left/right).
public struct FighterControlInput: Equatable, Sendable {
    public var up: Bool = false
    public var down: Bool = false
    public var left: Bool = false
    public var right: Bool = false
    public var fire: Bool = false
    public var aboutFacePressed: Bool = false

    public init(up: Bool = false, down: Bool = false, left: Bool = false, right: Bool = false,
                fire: Bool = false, aboutFacePressed: Bool = false) {
        self.up = up
        self.down = down
        self.left = left
        self.right = right
        self.fire = fire
        self.aboutFacePressed = aboutFacePressed
    }

    public static let neutral = FighterControlInput()
}

/// Facing direction in the 1985 engine (`0` = right, `1` = left).
public enum Facing: Int, Codable, Sendable {
    case right = 0
    case left = 1

    public var toggled: Facing { self == .right ? .left : .right }
}

/// Discrete combat event emitted by deterministic simulation ticks for audio & FX.
public enum GameEvent: Equatable, Sendable {
    case attackSwish(fighterIndex: Int, move: Int, x: Int)
    case strikeLanded(attackerIndex: Int, move: Int, isFullPoint: Bool, pointsAwarded: Int, reaction: Int, x: Int)
    case blocked(defenderIndex: Int, x: Int)
    case floorImpact(fighterIndex: Int, x: Int)
    case kiaiShout(fighterIndex: Int, x: Int)
    case footstep(fighterIndex: Int, x: Int)
    case boutGong
    case judgeCall(winnerIndex: Int?, isDraw: Bool)
    case bullStep(x: Int)
    case bullHitPlayer(x: Int)
    case bullStopped(x: Int)
    case controllerRumble(playerIndex: Int, low: Float, high: Float, ms: Int)
}

/// 1985 ZX Spectrum display mode selection (`F9`).
public enum ClassicPaletteMode: Int, CaseIterable, Codable, Sendable {
    case spectrumColor = 0
    case spectrumMono = 1

    public var title: String {
        self == .spectrumColor ? "ZX COLOR" : "ZX B&W"
    }
}

/// Display rendition mode (`F12`).
public enum VisualDisplayMode: Int, CaseIterable, Codable, Sendable {
    case classic1985 = 0
    case nextGen2027 = 1

    public var title: String {
        self == .classic1985 ? "CLASSIC" : "2027 PS5"
    }
}

/// Control scheme (`F8`).
public enum ControlScheme: Int, CaseIterable, Codable, Sendable {
    case keyboard = 0
    case joystick = 1
    case twoPlayerPad = 2

    public var title: String {
        switch self {
        case .keyboard: return "KEYS"
        case .joystick: return "JOY"
        case .twoPlayerPad: return "2P PAD"
        }
    }
}

/// Controller UI badge family.
public enum PadGlyphStyle: Int, Codable, Sendable {
    case none = 0
    case xbox = 1
    case playStation = 2
}

/// 8-way analog stick sector quantizer with radial deadzone (`0.30`) and `6°` sector-boundary
/// hysteresis so diagonal moves (Flying Kick, High Kick, Back Sweep, Somersault) hold cleanly.
public enum AnalogStickQuantizer {
    public static func quantize8Way(
        x: Float,
        y: Float,
        previousSector: inout Int,
        deadzone: Float = 0.30
    ) -> (up: Bool, down: Bool, left: Bool, right: Bool) {
        let mag = hypot(x, y)
        guard mag >= deadzone else {
            previousSector = -1
            return (false, false, false, false)
        }
        var deg = atan2(y, x) * 180.0 / .pi
        if deg < 0 { deg += 360.0 }

        var sector = Int(((deg + 22.5).truncatingRemainder(dividingBy: 360.0)) / 45.0)
        if previousSector >= 0 && previousSector < 8 && sector != previousSector {
            let prevCenter = Float(previousSector) * 45.0
            var diff = abs(deg - prevCenter)
            if diff > 180.0 { diff = 360.0 - diff }
            if diff < 28.5 { // 22.5° half-sector + 6.0° hysteresis
                sector = previousSector
            }
        }
        previousSector = sector

        switch sector {
        case 0: return (false, false, false, true)  // E
        case 1: return (true,  false, false, true)  // NE
        case 2: return (true,  false, false, false) // N
        case 3: return (true,  false, true,  false) // NW
        case 4: return (false, false, true,  false) // W
        case 5: return (false, true,  true,  false) // SW
        case 6: return (false, true,  false, false) // S
        case 7: return (false, true,  false, true)  // SE
        default: return (false, false, false, false)
        }
    }
}
