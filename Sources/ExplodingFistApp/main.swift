import AppKit
import BBCAppShell
import BBCFrame
import ExplodingFistCore
import MetalKit

/// Metal view forwarding keyboard, mouse/strip clicks, and always keeping an ordinary arrow pointer.
final class GameView: MTKView {
    weak var inputManager: InputManager?
    weak var scene: GameScene?
    var layout = FrameLayout.fit(FrameLayout.logical)

    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .arrow)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for t in trackingAreas { removeTrackingArea(t) }
        addTrackingArea(NSTrackingArea(
            rect: bounds,
            options: [.mouseMoved, .activeInKeyWindow, .inVisibleRect, .mouseEnteredAndExited, .cursorUpdate],
            owner: self,
            userInfo: nil
        ))
    }

    override func cursorUpdate(with event: NSEvent) { NSCursor.arrow.set() }
    override func mouseExited(with event: NSEvent) { scene?.stripHover = nil }

    override func keyDown(with event: NSEvent) {
        if event.modifierFlags.contains(.command) {
            super.keyDown(with: event)
            return
        }
        inputManager?.keyDown(event.keyCode, characters: event.characters, isRepeat: event.isARepeat)
    }

    override func keyUp(with event: NSEvent) {
        inputManager?.keyUp(event.keyCode)
    }

    override func flagsChanged(with event: NSEvent) {
        inputManager?.flagsChanged(event.modifierFlags)
    }

    private func viewPoint(_ e: NSEvent) -> CGPoint {
        convert(e.locationInWindow, from: nil)
    }

    override func mouseMoved(with event: NSEvent) {
        let p = viewPoint(event)
        scene?.stripHover = KeyStrip.hit(layout.strip, p)
    }

    override func mouseDragged(with event: NSEvent) { mouseMoved(with: event) }

    override func mouseDown(with event: NSEvent) {
        let p = viewPoint(event)
        if let f = KeyStrip.fKeyNumber(at: p, in: layout.strip) {
            scene?.pressKey(f)
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate, MTKViewDelegate, GameSceneHost, NSWindowDelegate {
    var window: NSWindow!
    var view: GameView!
    var renderer: Renderer!
    var scene: GameScene!
    let input = InputManager()
    let audio = AudioEngine()
    var lastTime = CACurrentMediaTime()

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard let device = MTLCreateSystemDefaultDevice(), let r = Renderer(device: device) else {
            let alert = NSAlert()
            alert.messageText = "The Way of the Exploding Fist needs a Metal graphics device."
            alert.runModal()
            NSApp.terminate(nil)
            return
        }
        renderer = r
        buildMenu()

        window = BBCAppShell.makeWindow(BBCWindowConfig(title: "The Way of the Exploding Fist"), delegate: self)
        let rect = window.contentRect(forFrameRect: window.frame)

        view = GameView(frame: NSRect(origin: .zero, size: rect.size), device: device)
        view.colorPixelFormat = r.outputFormat
        view.framebufferOnly = true
        view.preferredFramesPerSecond = 120
        view.delegate = self
        view.inputManager = input
        view.autoresizingMask = [.width, .height]
        window.contentView = view
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(view)

        scene = GameScene(renderer: r, audio: audio, input: input)
        scene.host = self
        view.scene = scene
        audio.start()
        input.ensureControllerDiscovery()
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func applicationDidResignActive(_ notification: Notification) {
        scene?.pauseIfPlaying()
    }

    private func buildMenu() {
        BBCAppShell.installStandardMenu(BBCMenuConfig(
            appName: "Exploding Fist",
            pauseTitle: "Pause (F2 / P)",
            onPauseResume: { [weak self] in self?.scene?.pressKey(2) },
            onEndGame: { [weak self] in self?.scene?.pressKey(11) },
            extraGameItems: [
                BBCMenuItemSpec(title: "Play / Resume (F1)") { [weak self] in self?.scene?.pressKey(1) },
                BBCMenuItemSpec(title: "Toggle Sound (F3)") { [weak self] in self?.scene?.pressKey(3) },
                BBCMenuItemSpec(title: "Toggle Music (F4)") { [weak self] in self?.scene?.pressKey(4) },
            ],
            extraViewItems: [
                BBCMenuItemSpec(title: "Toggle C64 / Spectrum Palette (F9)") { [weak self] in
                    self?.scene?.pressKey(9)
                },
                BBCMenuItemSpec(title: "Show Records in Finder") { [weak self] in
                    self?.menuShowRecords()
                },
            ],
            onToggleFullScreen: { [weak self] in self?.toggleFullscreen() }
        ))
    }

    private func menuShowRecords() {
        let url = HighScoreStore.defaultURL()
        let dir = url.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        if !FileManager.default.fileExists(atPath: url.path) {
            scene.session.scoreStore.save(to: url)
        }
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    func toggleFullscreen() { window?.toggleFullScreen(nil) }
    func quitApp() { NSApp.terminate(nil) }

    // MARK: - MTKViewDelegate

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        let now = CACurrentMediaTime()
        let dt = now - lastTime
        lastTime = now

        let size = view.bounds.size
        let layout = FrameLayout.fit(size)
        if layout.picture != self.view.layout.picture {
            self.view.layout = layout
            window.invalidateCursorRects(for: self.view)
        }

        scene.stripRect = layout.strip
        scene.hostViewSize = size
        scene.update(dt: dt)

        let picturePx = layout.picturePixels(viewSize: size,
                                             targetWidth: Int(view.drawableSize.width),
                                             targetHeight: Int(view.drawableSize.height))
        guard let drawable = view.currentDrawable,
              let cb = renderer.queue.makeCommandBuffer() else { return }
        scene.buildAndRender(picturePx: picturePx, to: drawable.texture, commandBuffer: cb)
        cb.present(drawable)
        cb.commit()
    }
}

// MARK: - Entry Point

let args = CommandLine.arguments
if args.contains("--trace") {
    FileHandle.standardOutput.write(Trace.run().data(using: .utf8)!)
    exit(0)
}
if BBCAppShell.handleStandardCLI(
    arguments: args,
    onIcon: { IconRenderer.write(to: $0.path) },
    onSnapshot: { Snapshot.run(outputDirectory: $0.path) }
) {
    exit(0)
}

let app = NSApplication.shared
app.setActivationPolicy(.regular)
let delegate = AppDelegate()
app.delegate = delegate
app.run()
