import AppKit
import BBCController
import BBCFrame
import ExplodingFistCore
import simd

protocol GameSceneHost: AnyObject {
    func toggleFullscreen()
    func quitApp()
}

/// Coordinates `MatchSession`, `InputManager`, `AudioEngine`, `Renderer`, and the `BBCFrame` strip.
final class GameScene {
    let renderer: Renderer
    let audio: AudioEngine
    let input: InputManager
    let session: MatchSession
    let controllerSession: BBCControllerSession
    weak var host: GameSceneHost?

    var stripRect = CGRect(x: 0, y: 0, width: 1024, height: 64)
    var hostViewSize = FrameLayout.logical
    var stripHover: Int? = nil

    private var accumulator: Double = 0
    private var time: Double = 0
    private var prevPadGlyph: PadGlyphStyle = .none
    private var preferredPadScheme: ControlScheme = .joystick

    init(renderer: Renderer, audio: AudioEngine, input: InputManager, store: HighScoreStore = HighScoreStore(loadFromDisk: true)) {
        self.renderer = renderer
        self.audio = audio
        self.input = input
        self.session = MatchSession(store: store)
        self.controllerSession = BBCControllerSession(monitor: input.controllerMonitor, allowedModes: [.keys, .joystick])
        if session.controlScheme != .keyboard {
            preferredPadScheme = session.controlScheme
            if !input.hasController {
                session.controlScheme = .keyboard
                controllerSession.selectMode(.keys)
            } else {
                controllerSession.selectMode(.joystick)
            }
        }
    }

    func pressKey(_ fKey: Int) {
        switch fKey {
        case 1, 2, 11:
            controllerSession.clearPauseBanner()
        case 8:
            let pads = input.activeControllers().count
            guard pads > 0 else {
                session.controlScheme = .keyboard
                controllerSession.selectMode(.keys)
                return
            }
            switch session.controlScheme {
            case .keyboard:
                session.controlScheme = .joystick
                preferredPadScheme = .joystick
                controllerSession.selectMode(.joystick)
            case .joystick:
                if pads >= 2 {
                    session.controlScheme = .twoPlayerPad
                    preferredPadScheme = .twoPlayerPad
                    controllerSession.selectMode(.joystick)
                } else {
                    session.controlScheme = .keyboard
                    controllerSession.selectMode(.keys)
                }
            case .twoPlayerPad:
                session.controlScheme = .keyboard
                controllerSession.selectMode(.keys)
            }
            return
        default:
            break
        }
        if session.handleFunctionKey(fKey) {
            host?.toggleFullscreen()
        }
        if fKey == 2 || fKey == 11 {
            input.stopAllHaptics()
        }
    }

    func pauseIfPlaying() {
        if session.phase == .fighting || session.phase == .bowIn || session.phase == .bullBonus {
            session.togglePause()
        }
        input.clearAll()
        audio.silence()
    }

    func update(dt: Double) {
        let stepDt = min(max(dt, 0), 0.25)
        time += stepDt

        let isActivePlaying = (session.phase == .fighting || session.phase == .bowIn || session.phase == .bullBonus) && session.overlay == .none
        let ctrlTick = controllerSession.tick(
            dt: stepDt,
            isPlaying: isActivePlaying,
            isPaused: session.phase == .paused,
            allowBatteryPopup: session.phase != .nameEntry
        )
        if ctrlTick.shouldAutoPause {
            pauseIfPlaying()
            session.controlScheme = .keyboard
        }
        if ctrlTick.didReconnect {
            let pads = input.activeControllers().count
            session.controlScheme = (preferredPadScheme == .twoPlayerPad && pads < 2) ? .joystick : preferredPadScheme
        }

        let glyph = input.detectedGlyphStyle()
        if glyph != prevPadGlyph {
            prevPadGlyph = glyph
            session.padGlyphStyle = glyph
        }

        let presses = input.takePressed()
        let typed = input.takeTypedChars()

        // Process discrete keys
        for k in presses {
            if let f = KeyStrip.fKeyCodes[k] {
                pressKey(f)
                continue
            }
            if session.phase == .nameEntry && session.overlay == .none {
                if k == InputManager.K.ret || k == InputManager.K.enter {
                    session.commitNameEntry()
                } else if k == InputManager.K.delete {
                    session.backspaceNameEntry()
                } else if k == InputManager.K.escape {
                    session.startDemoLoop()
                }
                continue
            }
            if k == InputManager.K.escape {
                if session.overlay != .none {
                    session.overlay = .none
                } else if session.phase == .paused {
                    controllerSession.clearPauseBanner()
                    session.togglePause()
                } else if session.phase != .titleAttract {
                    controllerSession.clearPauseBanner()
                    session.startDemoLoop()
                }
            } else if k == InputManager.K.p && session.overlay == .none {
                controllerSession.clearPauseBanner()
                session.togglePause()
                input.stopAllHaptics()
            } else if k == InputManager.K.space || k == InputManager.K.ret || k == InputManager.K.enter {
                controllerSession.clearPauseBanner()
                if session.toggleTitleStart() { input.dropStartKeys() }
            }
        }

        if session.phase == .nameEntry && session.overlay == .none {
            for ch in typed {
                session.appendNameCharacter(ch)
            }
        }

        let polled = input.poll(controlScheme: session.controlScheme, isTwoPlayer: session.isTwoPlayer, pressList: presses)
        if polled.padMenuPressed {
            controllerSession.clearPauseBanner()
            _ = session.toggleTitleStart()
        }
        if polled.padPausePressed && session.overlay == .none && session.phase != .titleAttract {
            controllerSession.clearPauseBanner()
            session.togglePause()
            input.stopAllHaptics()
        }

        // Fixed 50 Hz PAL accumulator (max 4 ticks per frame)
        accumulator += stepDt
        var steps = 0
        while accumulator >= FistConstants.palTickDuration && steps < 4 {
            accumulator -= FistConstants.palTickDuration
            steps += 1
            session.step(p1: polled.p1, p2: polled.p2)
            let events = session.drainEvents()
            audio.handleEvents(events)
            for ev in events {
                if case .controllerRumble(let pIdx, let low, let high, let ms) = ev {
                    if session.controlScheme != .keyboard {
                        input.rumble(playerIndex: pIdx, low: low, high: high, ms: ms)
                    }
                }
            }
        }
        if steps == 4 { accumulator = 0 }

        let alpha = min(1.0, max(0.0, accumulator / FistConstants.palTickDuration))
        let snap = session.snapshot(alpha: alpha)
        audio.update(snapshot: snap, silenced: snap.phase == .paused || snap.overlay != .none)
    }

    func stripKeys(for s: RenderSnapshot) -> [StripKey] {
        let onTitle = s.phase == .titleAttract
        let paused = s.phase == .paused
        let f8Title = s.controlScheme == .joystick ? "JOYSTICK" : s.controlScheme.title
        let f8Active = (onTitle || paused) && input.hasController
        let f8State: StripKey.State = f8Active ? (s.controlScheme == .keyboard ? .normal : .on) : .dim
        return [
            StripKey(label: "F1", title: onTitle ? "PLAY" : (paused ? "RESUME" : "PLAY"),
                     status: (!onTitle && !paused && s.overlay == .none) ? "PLAYING" : "",
                     state: (!onTitle && !paused && s.overlay == .none) ? .on : .normal),
            StripKey(label: "F2", title: "PAUSE",
                     status: paused ? "PAUSED" : "",
                     state: onTitle ? .dim : (paused ? .on : .normal)),
            StripKey(label: "F3", title: "SOUND",
                     status: s.soundEnabled ? "ON" : "OFF",
                     state: s.soundEnabled ? .on : .normal),
            StripKey(label: "F4", title: "MUSIC",
                     status: s.musicEnabled ? "ON" : "OFF",
                     state: s.musicEnabled ? .on : .normal),
            StripKey(label: "F5", title: "SCORES",
                     status: "",
                     state: (onTitle || paused) ? (s.overlay == .highScores ? .on : .normal) : .dim),
            StripKey(label: "F6", title: "CONTROLS",
                     status: "",
                     state: s.overlay == .controls ? .on : .normal),
            StripKey(label: "F7", title: "PLAYERS",
                     status: s.isTwoPlayer ? "2P VS" : "1P CARE",
                     state: onTitle ? (s.isTwoPlayer ? .on : .normal) : .dim),
            StripKey(label: "F8", title: "CONTROL",
                     status: f8Title,
                     state: f8State),
            StripKey(label: "F9",
                     title: s.displayMode == .nextGen2027 ? "FX" : "DISPLAY",
                     status: s.displayMode == .nextGen2027 ? (s.hiresFXEnabled ? "FULL" : "CLEAN") : s.classicPalette.title,
                     state: s.displayMode == .nextGen2027 ? (s.hiresFXEnabled ? .on : .normal) : (s.classicPalette == .spectrumColor ? .normal : .on)),
            StripKey(label: "F10", title: "FULL",
                     status: "SCREEN",
                     state: .normal),
            StripKey.endGame(isActiveGame: !onTitle, state: onTitle ? .dim : .normal),
            StripKey(label: "F12", title: "GRAPHICS",
                     status: s.displayMode == .nextGen2027 ? "HI-RES" : "1985 ZX",
                     state: s.displayMode == .nextGen2027 ? .on : .normal)
        ]
    }

    func buildAndRender(picturePx: SIMD4<Float>, to texture: MTLTexture, commandBuffer cb: MTLCommandBuffer) {
        let alpha = min(1.0, max(0.0, accumulator / FistConstants.palTickDuration))
        let snap = session.snapshot(alpha: alpha)

        var batch = SpriteBatch(atlas: renderer.atlas)
        KeyStrip.draw(stripKeys(for: snap), into: &batch, strip: stripRect, hover: stripHover)

        let vw = Float(max(1, hostViewSize.width))
        let vh = Float(max(1, hostViewSize.height))
        let s = Float(stripRect.width / 1024)
        let picMinY = Float(stripRect.maxY)
        let picCenterX = Float(stripRect.midX)

        if snap.phase == .paused && snap.overlay == .none {
            let statusLine = "F8: \(controllerSession.statusText(showNoController: false))"
            let bannerLine: String
            let bannerColor: RGBA
            switch controllerSession.pauseBanner {
            case .disconnected:
                bannerLine = "CONTROLLER DISCONNECTED - PRESS SPACE / F1 FOR KEYS"
                bannerColor = color(1.0, 0.38, 0.24)
            case .reconnected:
                bannerLine = "CONTROLLER RECONNECTED - F1, F2, ESC OR OPTIONS TO RESUME"
                bannerColor = color(0.45, 0.96, 0.44)
            case .none:
                bannerLine = ""
                bannerColor = color(1, 1, 1)
            }
            let pillW = max(
                batch.textWidth(statusLine, size: 13 * s, style: .mono),
                bannerLine.isEmpty ? 0 : batch.textWidth(bannerLine, size: 12 * s, style: .mono)
            ) + 38 * s
            let pillH: Float = bannerLine.isEmpty ? 30 * s : 52 * s
            let pillY = picMinY + 210 * s
            batch.rect(x: picCenterX - pillW / 2, y: pillY, w: pillW, h: pillH, color: RGBA(0.04, 0.04, 0.05, 0.88))
            if !bannerLine.isEmpty {
                batch.text(bannerLine, x: picCenterX, y: pillY + 30 * s, size: 12 * s, style: .mono, align: .center, color: bannerColor)
            }
            batch.text(statusLine, x: picCenterX, y: pillY + 9 * s, size: 13 * s, style: .mono, align: .center, color: color(0.55, 0.88, 1.0))
        } else if snap.overlay == .controls {
            let statusLine = "F8: \(controllerSession.statusText(showNoController: true))"
            let pillW = batch.textWidth(statusLine, size: 13 * s, style: .mono) + 36 * s
            let pillY = picMinY + 12 * s
            batch.rect(x: picCenterX - pillW / 2, y: pillY, w: pillW, h: 28 * s, color: RGBA(0.04, 0.04, 0.05, 0.88))
            batch.text(statusLine, x: picCenterX, y: pillY + 8 * s, size: 13 * s, style: .mono, align: .center, color: color(1.0, 0.85, 0.45))
        }

        if controllerSession.showLowBatteryBanner {
            BBCOverlay.drawLowBatteryBanner(
                percent: controllerSession.lowBatteryToastPercent,
                time: time,
                viewWidth: vw,
                viewHeight: vh,
                into: &batch
            )
        }

        let xform = SIMD4<Float>(vw / 2, vh / 2, 2.0 / vw, 2.0 / vh)

        renderer.render(snapshot: snap, picturePx: picturePx, overlay: batch.items,
                        overlayXform: xform, to: texture, commandBuffer: cb)
    }

    // MARK: - Deterministic Test / Snapshot Helpers

    func debugPump(p1: FighterControlInput, p2: FighterControlInput = .neutral, seconds: Double) {
        let ticks = Int((seconds * FistConstants.palTickRate).rounded())
        for _ in 0..<ticks {
            session.step(p1: p1, p2: p2)
            _ = session.drainEvents()
        }
        accumulator = 0
    }
}
