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

        session.handleFunctionKey(9)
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
        session.handleFunctionKey(5)
        rast.render(snapshot: session.snapshot(alpha: 0))
        session.handleFunctionKey(6)
        rast.render(snapshot: session.snapshot(alpha: 0))
    }
}
