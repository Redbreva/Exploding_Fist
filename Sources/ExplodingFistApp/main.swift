import AppKit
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

        let screen = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let k = min(1.4, min(screen.width * 0.9 / FrameLayout.logical.width,
                             screen.height * 0.9 / FrameLayout.logical.height))
        let w = FrameLayout.logical.width * k
        let h = FrameLayout.logical.height * k
        let rect = NSRect(x: screen.midX - w / 2, y: screen.midY - h / 2, width: w, height: h)

        window = NSWindow(
            contentRect: rect,
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "The Way of the Exploding Fist"
        window.collectionBehavior = [.fullScreenPrimary]
        window.contentMinSize = NSSize(width: 640, height: 520)
        window.contentAspectRatio = FrameLayout.logical
        window.backgroundColor = .black
        window.colorSpace = .sRGB
        window.delegate = self
        window.acceptsMouseMovedEvents = true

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
        let main = NSMenu()
        let appItem = NSMenuItem()
        main.addItem(appItem)
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "About The Way of the Exploding Fist",
                        action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Hide Exploding Fist", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Quit Exploding Fist", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu

        let gameItem = NSMenuItem()
        main.addItem(gameItem)
        let gameMenu = NSMenu(title: "Game")
        gameMenu.addItem(withTitle: "Play / Resume (F1)", action: #selector(menuPlay), keyEquivalent: "")
        gameMenu.addItem(withTitle: "Pause (F2 / P)", action: #selector(menuPause), keyEquivalent: "p")
        gameMenu.addItem(withTitle: "End Current Game (F11)", action: #selector(menuTitle), keyEquivalent: "")
        gameMenu.addItem(.separator())
        gameMenu.addItem(withTitle: "Toggle Sound (F3)", action: #selector(menuSound), keyEquivalent: "")
        gameMenu.addItem(withTitle: "Toggle Music (F4)", action: #selector(menuMusic), keyEquivalent: "")
        gameItem.submenu = gameMenu

        let viewItem = NSMenuItem()
        main.addItem(viewItem)
        let viewMenu = NSMenu(title: "View")
        viewMenu.addItem(withTitle: "Toggle C64 / Spectrum Palette (F9)", action: #selector(menuPalette), keyEquivalent: "")
        viewMenu.addItem(withTitle: "Show Records in Finder", action: #selector(menuShowRecords), keyEquivalent: "")
        let fs = viewMenu.addItem(withTitle: "Toggle Full Screen", action: #selector(menuFullscreen), keyEquivalent: "f")
        fs.keyEquivalentModifierMask = [.command, .control]
        viewItem.submenu = viewMenu

        NSApp.mainMenu = main
    }

    @objc func menuPlay() { scene?.pressKey(1) }
    @objc func menuPause() { scene?.pressKey(2) }
    @objc func menuSound() { scene?.pressKey(3) }
    @objc func menuMusic() { scene?.pressKey(4) }
    @objc func menuPalette() { scene?.pressKey(9) }
    @objc func menuFullscreen() { toggleFullscreen() }
    @objc func menuTitle() { scene?.pressKey(11) }

    @objc func menuShowRecords() {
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
if let i = args.firstIndex(of: "--icon"), i + 1 < args.count {
    IconRenderer.write(to: args[i + 1])
    exit(0)
}
if let i = args.firstIndex(of: "--snapshot"), i + 1 < args.count {
    Snapshot.run(outputDirectory: args[i + 1])
    exit(0)
}

let app = NSApplication.shared
app.setActivationPolicy(.regular)
let delegate = AppDelegate()
app.delegate = delegate
app.run()
