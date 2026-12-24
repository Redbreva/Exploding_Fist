import AppKit
import BBCController
import CoreHaptics
import ExplodingFistCore
import GameController

/// Handles 1P/2P keyboard input, Xbox & PlayStation DualShock/DualSense controllers
/// with 8-way polar sector quantization + boundary hysteresis, auto glyph detection,
/// and CoreHaptics rumble with strict cleanup on pause/exit.
final class InputManager {
    enum K {
        static let w: UInt16 = 13, a: UInt16 = 0, s: UInt16 = 1, d: UInt16 = 2
        static let q: UInt16 = 12, e: UInt16 = 14, z: UInt16 = 6, x: UInt16 = 7, c: UInt16 = 8
        static let f: UInt16 = 3, p: UInt16 = 35
        static let i: UInt16 = 34, j: UInt16 = 38, k: UInt16 = 40, l: UInt16 = 37
        static let slash: UInt16 = 44, comma: UInt16 = 43, period: UInt16 = 47
        static let space: UInt16 = 49, ret: UInt16 = 36, enter: UInt16 = 76, escape: UInt16 = 53, delete: UInt16 = 51
        static let left: UInt16 = 123, right: UInt16 = 124, down: UInt16 = 125, up: UInt16 = 126
        static let leftShift: UInt16 = 56, rightShift: UInt16 = 60
    }

    private var down = Set<UInt16>()
    private var pressed: [UInt16] = []
    private var typedChars: [Character] = []
    private var leftShiftDown = false
    private var rightShiftDown = false
    private var discoveryStarted = false

    let controllerMonitor = BBCControllerMonitor()
    var hasController: Bool { controllerMonitor.hasController }
    var controllerBattery: BBCControllerBattery? { controllerMonitor.battery }

    private var prevSector: [Int] = [-1, -1]
    private var prevPadStart: [Bool] = [false, false]
    private var prevPadSelect: [Bool] = [false, false]

    private var hapticEngines: [ObjectIdentifier: CHHapticEngine] = [:]

    func keyDown(_ keyCode: UInt16, characters: String?, isRepeat: Bool) {
        if isRepeat { return }   // a key still held is not a new press
        pressed.append(keyCode)
        down.insert(keyCode)
        if let characters {
            for ch in characters { typedChars.append(ch) }
        }
    }

    func keyUp(_ keyCode: UInt16) { down.remove(keyCode) }

    func flagsChanged(_ flags: NSEvent.ModifierFlags) {
        let raw = flags.rawValue
        leftShiftDown = flags.contains(.shift) && ((raw & 0x02) != 0 || (raw & 0x04) == 0)
        rightShiftDown = flags.contains(.shift) && ((raw & 0x04) != 0)
    }

    /// Space or Return has just started the fight, and must be let go before it counts as an attack.
    func dropStartKeys() { down.subtract([K.space, K.ret, K.enter]) }

    func clearAll() {
        down.removeAll()
        pressed.removeAll()
        typedChars.removeAll()
        leftShiftDown = false
        rightShiftDown = false
        stopAllHaptics()
    }

    func takePressed() -> [UInt16] {
        defer { pressed.removeAll() }
        return pressed
    }

    func takeTypedChars() -> [Character] {
        defer { typedChars.removeAll() }
        return typedChars
    }

    private func isDown(_ codes: UInt16...) -> Bool { codes.contains { down.contains($0) } }

    // MARK: - Controller Discovery & Glyph Styling

    func ensureControllerDiscovery() {
        guard !discoveryStarted else { return }
        discoveryStarted = true
        GCController.shouldMonitorBackgroundEvents = true
        GCController.startWirelessControllerDiscovery(completionHandler: nil)
    }

    func activeControllers() -> [GCController] {
        ensureControllerDiscovery()
        controllerMonitor.refreshController()
        return GCController.controllers().filter { $0.extendedGamepad != nil }
    }

    func detectedGlyphStyle() -> PadGlyphStyle {
        guard let first = activeControllers().first else { return .none }
        let label = "\(first.vendorName ?? "") \(first.productCategory)".lowercased()
        let isPS = ["dualshock", "dualsense", "playstation", "sony", "ps4", "ps5"].contains { label.contains($0) }
        return isPS ? .playStation : .xbox
    }

    // MARK: - Polling (1P + 2P Keyboard + Dual Controllers)

    struct PolledFrame {
        var p1: FighterControlInput = .neutral
        var p2: FighterControlInput = .neutral
        var padMenuPressed: Bool = false
        var padPausePressed: Bool = false
    }

    func poll(controlScheme: ControlScheme, isTwoPlayer: Bool, pressList: [UInt16]) -> PolledFrame {
        var out = PolledFrame()

        // 1. Player 1 Keyboard
        var k1 = FighterControlInput()
        if isTwoPlayer {
            k1.up = isDown(K.w, K.q, K.e)
            k1.down = isDown(K.s, K.z, K.c)
            k1.left = isDown(K.a, K.q, K.z)
            k1.right = isDown(K.d, K.e, K.c)
            k1.fire = isDown(K.space, K.f) || leftShiftDown
        } else {
            k1.up = isDown(K.up, K.w)
            k1.down = isDown(K.down, K.s)
            k1.left = isDown(K.left, K.a)
            k1.right = isDown(K.right, K.d)
            k1.fire = isDown(K.space, K.f) || leftShiftDown
        }
        k1.aboutFacePressed = isTwoPlayer
            ? pressList.contains(K.e)
            : (pressList.contains(K.e) || pressList.contains(K.q))
        out.p1 = KeyboardChordStabilizer.p1.filter(k1)

        // 2. Player 2 Keyboard
        var k2 = FighterControlInput()
        k2.up = isDown(K.up, K.i)
        k2.down = isDown(K.down, K.k)
        k2.left = isDown(K.left, K.j)
        k2.right = isDown(K.right, K.l)
        k2.fire = isDown(K.ret, K.enter, K.slash) || rightShiftDown
        out.p2 = k2

        // 3. Controllers
        if controlScheme == .joystick || controlScheme == .twoPlayerPad {
            let pads = activeControllers()
            if !pads.isEmpty {
                let (c1, menu1, pause1) = readPad(pads[0], slot: 0)
                if c1.up || c1.down || c1.left || c1.right || c1.fire || c1.aboutFacePressed {
                    out.p1 = c1
                }
                if menu1 { out.padMenuPressed = true }
                if pause1 { out.padPausePressed = true }
            }
            if controlScheme == .twoPlayerPad && pads.count >= 2 {
                let (c2, _, pause2) = readPad(pads[1], slot: 1)
                if c2.up || c2.down || c2.left || c2.right || c2.fire || c2.aboutFacePressed {
                    out.p2 = c2
                }
                if pause2 { out.padPausePressed = true }
            }
        }

        return out
    }

    private func readPad(_ gc: GCController, slot: Int) -> (FighterControlInput, Bool, Bool) {
        guard let gp = gc.extendedGamepad else { return (.neutral, false, false) }
        var c = FighterControlInput()

        if gp.dpad.up.isPressed || gp.dpad.down.isPressed || gp.dpad.left.isPressed || gp.dpad.right.isPressed {
            c.up = gp.dpad.up.isPressed
            c.down = gp.dpad.down.isPressed
            c.left = gp.dpad.left.isPressed
            c.right = gp.dpad.right.isPressed
            prevSector[slot] = -1
        } else {
            let q = AnalogStickQuantizer.quantize8Way(x: gp.leftThumbstick.xAxis.value,
                                                      y: gp.leftThumbstick.yAxis.value,
                                                      previousSector: &prevSector[slot])
            c.up = q.up; c.down = q.down; c.left = q.left; c.right = q.right
        }

        // Fire mapped to Cross/A, R1/RB, or Square/X; Triangle/Y or L1/LB gives quick about-face
        c.fire = gp.buttonA.isPressed || gp.rightShoulder.isPressed || gp.buttonX.isPressed || gp.rightTrigger.value > 0.35
        c.aboutFacePressed = gp.buttonY.isPressed || gp.leftShoulder.isPressed

        let startNow = gp.buttonMenu.isPressed
        let selNow = gp.buttonOptions?.isPressed ?? false
        let startEdge = startNow && !prevPadStart[slot]
        let selEdge = selNow && !prevPadSelect[slot]
        prevPadStart[slot] = startNow
        prevPadSelect[slot] = selNow

        return (c, startEdge, selEdge)
    }

    // MARK: - CoreHaptics

    func rumble(playerIndex: Int, low: Float, high: Float, ms: Int) {
        let pads = activeControllers()
        guard playerIndex < pads.count else { return }
        let gc = pads[playerIndex]
        guard let haptics = gc.haptics else { return }
        let key = ObjectIdentifier(gc)
        let engine: CHHapticEngine
        if let existing = hapticEngines[key] {
            engine = existing
        } else if let created = haptics.createEngine(withLocality: .default) {
            try? created.start()
            hapticEngines[key] = created
            engine = created
        } else {
            return
        }

        let iParam = CHHapticEventParameter(parameterID: .hapticIntensity, value: min(max(low, 0), 1))
        let sParam = CHHapticEventParameter(parameterID: .hapticSharpness, value: min(max(high, 0), 1))
        let ev = CHHapticEvent(eventType: .hapticContinuous, parameters: [iParam, sParam],
                               relativeTime: 0, duration: Double(ms) / 1000.0)
        if let pattern = try? CHHapticPattern(events: [ev], parameters: []),
           let player = try? engine.makePlayer(with: pattern) {
            try? player.start(atTime: 0)
        }
    }

    func stopAllHaptics() {
        for engine in hapticEngines.values {
            engine.stop(completionHandler: nil)
        }
        hapticEngines.removeAll()
    }
}
