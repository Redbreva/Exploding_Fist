import XCTest
@testable import ExplodingFistCore

final class ZXSpectrumGraphicsTests: XCTestCase {
    func testZXSpectrumAssetsDecodeCleanly() {
        XCTAssertEqual(ZXSpectrumAssets.loadingScreen.bitmap.count, 6144)
        XCTAssertEqual(ZXSpectrumAssets.loadingScreen.attributes.count, 768)
        XCTAssertTrue(ZXSpectrumAssets.loadingScreen.bitmap.contains(where: { $0 != 0 }))

        XCTAssertEqual(ZXSpectrumAssets.backgrounds.count, 3)
        for bg in ZXSpectrumAssets.backgrounds {
            XCTAssertEqual(bg.bitmap.count, 6144)
            XCTAssertEqual(bg.attributes.count, 768)
            XCTAssertTrue(bg.bitmap.contains(where: { $0 != 0 }))
        }

        XCTAssertEqual(ZXSpectrumAssets.fighterFrames.count, 59)
        XCTAssertFalse(ZXSpectrumAssets.fighterFrames[0].pieces.isEmpty)
        XCTAssertFalse(ZXSpectrumAssets.fighterFrames[10].pieces.isEmpty)

        XCTAssertEqual(ZXSpectrumAssets.bullFrames.count, 18)
        XCTAssertEqual(ZXSpectrumAssets.bullFrames[0].ink.count, 294)
        XCTAssertEqual(ZXSpectrumAssets.bullFrames[0].mask.count, 294)

        XCTAssertEqual(ZXSpectrumAssets.tables.leftMask.count, 256)
        XCTAssertEqual(ZXSpectrumAssets.tables.rightMask.count, 256)
        XCTAssertEqual(ZXSpectrumAssets.tables.bitReverse.count, 256)
        XCTAssertEqual(ZXSpectrumAssets.tables.firstTransform.count, 256)
        XCTAssertEqual(ZXSpectrumAssets.tables.secondTransform.count, 256)

        XCTAssertEqual(ZXSpectrumAssets.yinYangFull.count, 32)
        XCTAssertEqual(ZXSpectrumAssets.yinYangHalf.count, 32)
        XCTAssertEqual(ZXSpectrumAssets.romFont.count, 96 * 8)
    }

    /// Tests, traces and snapshots must never write over the player's own scores and settings.
    func testStoreThatDoesNotLoadNeverSavesToThePlayersFile() throws {
        let url = HighScoreStore.defaultURL()
        let modified = { try? FileManager.default.attributesOfItem(atPath: url.path)[.modificationDate] as? Date }
        let before = modified()
        let session = MatchSession(store: HighScoreStore(loadFromDisk: false))
        _ = session.handleFunctionKey(12)
        session.scoreStore.save()
        XCTAssertEqual(modified(), before)
    }

    func testRasterizerRendersAllModesWithoutCrash() {
        let session = MatchSession(store: HighScoreStore(loadFromDisk: false))
        let rast = ClassicRasterizer()
        XCTAssertEqual(rast.width, 256)
        XCTAssertEqual(rast.height, 192)
        XCTAssertEqual(rast.pixels.count, 256 * 192 * 4)

        // Loading screen phase (< 4.5s)
        rast.render(snapshot: session.snapshot(alpha: 0))
        let uniqueLoading = Set(stride(from: 0, to: rast.pixels.count, by: 4).map {
            UInt32(rast.pixels[$0]) | (UInt32(rast.pixels[$0 + 1]) << 8) | (UInt32(rast.pixels[$0 + 2]) << 16)
        })
        XCTAssertGreaterThan(uniqueLoading.count, 4)

        // Combat across all 3 authentic ZX Spectrum backdrops + B&W mode
        session.startNewGame()
        for stage in StageID.allCases {
            session.debugSelectStage(stage)
            session.step(p1: FighterControlInput(right: true), p2: .neutral)
            rast.render(snapshot: session.snapshot(alpha: 0.5))
            XCTAssertEqual(rast.pixels.count, 256 * 192 * 4)
        }

        XCTAssertEqual(session.displayMode, .classic1985)
        _ = session.handleFunctionKey(9)
        XCTAssertEqual(session.classicPalette, .spectrumMono)
        rast.render(snapshot: session.snapshot(alpha: 0))
        for i in stride(from: 0, to: rast.pixels.count, by: 4) {
            XCTAssertEqual(rast.pixels[i], rast.pixels[i + 1])
            XCTAssertEqual(rast.pixels[i + 1], rast.pixels[i + 2])
        }

        // Bull bonus
        session.startBullBonusDirect(atRank: 3)
        session.step(p1: .neutral, p2: .neutral)
        rast.render(snapshot: session.snapshot(alpha: 0))

        // Overlays
        _ = session.handleFunctionKey(5)
        rast.render(snapshot: session.snapshot(alpha: 0))
        _ = session.handleFunctionKey(6)
        rast.render(snapshot: session.snapshot(alpha: 0))
    }

    func testDisplayModeAndHiResFXToggles() {
        let sessionA = MatchSession(store: HighScoreStore(loadFromDisk: false))
        let sessionB = MatchSession(store: HighScoreStore(loadFromDisk: false))

        // The first run starts in Classic; F12 switches to Hi-Res
        XCTAssertEqual(sessionA.displayMode, .classic1985)
        _ = sessionA.handleFunctionKey(12)
        _ = sessionB.handleFunctionKey(12)
        XCTAssertEqual(sessionA.displayMode, .nextGen2027)
        XCTAssertTrue(sessionA.hiresFXEnabled)

        // F9 in Hi-Res toggles hiresFXEnabled without mutating classicPalette
        let initialClassicPalette = sessionA.classicPalette
        _ = sessionA.handleFunctionKey(9)
        XCTAssertFalse(sessionA.hiresFXEnabled)
        XCTAssertEqual(sessionA.classicPalette, initialClassicPalette)
        _ = sessionA.handleFunctionKey(9)
        XCTAssertTrue(sessionA.hiresFXEnabled)

        // F12 toggles cleanly between .nextGen2027 and .classic1985
        _ = sessionA.handleFunctionKey(12)
        XCTAssertEqual(sessionA.displayMode, .classic1985)
        _ = sessionA.handleFunctionKey(12)
        XCTAssertEqual(sessionA.displayMode, .nextGen2027)

        // Determinism parity: toggling display mode keeps 1985 simulation coordinates & frames identical
        _ = sessionB.handleFunctionKey(12)
        sessionA.startNewGame()
        sessionB.startNewGame()
        let script: [FighterControlInput] = [
            FighterControlInput(right: true),
            FighterControlInput(right: true, fire: true),
            FighterControlInput(up: true, fire: true),
            FighterControlInput(down: true, fire: true),
        ]
        for tick in 0..<80 {
            let p1 = script[(tick / 20) % script.count]
            sessionA.step(p1: p1, p2: .neutral)
            sessionB.step(p1: p1, p2: .neutral)
        }
        let snapA = sessionA.snapshot(alpha: 0)
        let snapB = sessionB.snapshot(alpha: 0)
        XCTAssertEqual(snapA.displayMode, .nextGen2027)
        XCTAssertEqual(snapB.displayMode, .classic1985)
        XCTAssertEqual(snapA.fighter0, snapB.fighter0)
        XCTAssertEqual(snapA.fighter1, snapB.fighter1)
    }
}
