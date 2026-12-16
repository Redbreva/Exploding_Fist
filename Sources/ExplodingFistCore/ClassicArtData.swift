import Foundation

/// Authentic `320 × 200` 8-bit framebuffer rasterizer for Classic 1985 mode (`v0.5`).
/// Produces sharp nearest-neighbor-ready RGBA pixels in both C64 pastel and ZX Spectrum palettes.
public final class ClassicRasterizer {
    public let width = FistConstants.classicWidth
    public let height = FistConstants.classicHeight
    public private(set) var pixels: [UInt8]

    public init() {
        self.pixels = [UInt8](repeating: 0, count: FistConstants.classicWidth * FistConstants.classicHeight * 4)
    }

    public struct Palette {
        let bgSkyTop: UInt32
        let bgSkyBot: UInt32
        let panelBg: UInt32
        let panelText: UInt32
        let panelAccent: UInt32
        let floorLight: UInt32
        let floorShadow: UInt32
        let horizonDark: UInt32
        let horizonMid: UInt32
        let wood: UInt32
        let woodLight: UInt32
        let foliage: UInt32
        let snow: UInt32
        let stone: UInt32
        let bull: UInt32
        let outline: UInt32
        let skin: UInt32
        let p1Gi: UInt32
        let p1Shade: UInt32
        let p2Gi: UInt32
        let p2Shade: UInt32
        let belt: UInt32
        let gold: UInt32
    }

    public static let c64Palette = Palette(
        bgSkyTop: 0x352879FF,    // C64 dark indigo blue
        bgSkyBot: 0x6C5EB5FF,    // C64 light blue
        panelBg: 0x6C5EB5FF,     // C64 blue/lavender status band
        panelText: 0xB8C76FFF,   // C64 pastel yellow
        panelAccent: 0xFFFFFFFF, // crisp white
        floorLight: 0xB8C76FFF,  // C64 yellow sandy/mat floor
        floorShadow: 0x6F4F25FF, // C64 ochre/brown shadow
        horizonDark: 0x433900FF, // dark olive
        horizonMid: 0x588D43FF,  // C64 medium green
        wood: 0x68372BFF,        // C64 red-brown
        woodLight: 0x9A6759FF,   // C64 light red/terracotta
        foliage: 0x588D43FF,     // C64 green
        snow: 0xFFFFFFFF,        // white snow cap
        stone: 0x959595FF,       // C64 light grey
        bull: 0x6F3D25FF,        // C64 brown bull
        outline: 0x000000FF,     // black
        skin: 0xC89B7CFF,        // warm skin tone
        p1Gi: 0xFFFFFFFF,        // player 1 white gi
        p1Shade: 0xA8B0C8FF,     // player 1 light blue-grey shading
        p2Gi: 0xB83C38FF,        // player 2 red gi
        p2Shade: 0x682420FF,     // player 2 deep red shading
        belt: 0x181818FF,        // black belt
        gold: 0xB8C76FFF         // C64 yellow gold
    )

    public static let spectrumPalette = Palette(
        bgSkyTop: 0x000000FF,    // Spectrum black sky / dramatic monochrome contrast
        bgSkyBot: 0x0000C8FF,    // Spectrum blue
        panelBg: 0x0000C8FF,     // Spectrum blue panel
        panelText: 0xFFFF00FF,   // bright yellow
        panelAccent: 0x00FFFFFF, // bright cyan
        floorLight: 0xD8D800FF,  // Spectrum yellow floor
        floorShadow: 0x008000FF, // green/olive shadow stripe
        horizonDark: 0x000000FF,
        horizonMid: 0x00C800FF,
        wood: 0xC80000FF,
        woodLight: 0xFF4040FF,
        foliage: 0x00C800FF,
        snow: 0xFFFFFFFF,
        stone: 0xC8C8C8FF,
        bull: 0xC80000FF,
        outline: 0x000000FF,
        skin: 0xFFC8A0FF,
        p1Gi: 0xFFFFFFFF,
        p1Shade: 0x00FFFFFF,
        p2Gi: 0xFF0000FF,
        p2Shade: 0xC800C8FF,
        belt: 0x000000FF,
        gold: 0xFFFF00FF
    )

    public func render(snapshot s: RenderSnapshot) {
        let pal = s.classicPalette == .c64 ? Self.c64Palette : Self.spectrumPalette

        // 1. Top Panel (rows 0...39)
        fillRect(x: 0, y: 0, w: width, h: 40, rgba: pal.panelBg)
        fillRect(x: 0, y: 39, w: width, h: 1, rgba: pal.outline)

        drawPanelHUD(s, pal: pal)

        // 2. Backdrop Stage (rows 40...141)
        drawStageBackdrop(s.stage, pal: pal, isSpectrum: s.classicPalette == .spectrum)

        // 3. Floor (rows 142...199)
        fillRect(x: 0, y: 142, w: width, h: 1, rgba: pal.outline)
        fillRect(x: 0, y: 143, w: width, h: 57, rgba: pal.floorLight)
        for sx in stride(from: 0, to: width, by: 16) {
            fillRect(x: sx, y: 143, w: 8, h: 1, rgba: pal.floorShadow)
        }

        // 4. Judge (when decision is active)
        if s.judgeVisible || s.phase == .bowIn {
            let jx = Int(Double(s.stage.judgeX) * 2.0)
            drawJudge(cx: jx, baseY: 142, onRight: s.stage.judgeOnRight, winnerIndex: s.judgeWinnerIndex, pal: pal)
        }

        // 5. Fighters & Charging Bull
        let f0x = Int(Double(s.fighter0.x) * 2.0)
        let f0y = s.fighter0.y * 2 - 4
        if s.bull.active {
            drawFighter(cx: f0x, baseY: f0y, facing: s.fighter0.facing, frame: s.fighter0.frame, isP1: true, pal: pal)
            let bx = Int(Double(s.bull.x) * 2.0)
            drawBull(cx: bx, baseY: 164, frame: s.bull.frame, phase: s.bull.phase, pal: pal)
        } else {
            let f1x = Int(Double(s.fighter1.x) * 2.0)
            let f1y = s.fighter1.y * 2 - 4
            if s.fighter0.isAttacking {
                drawFighter(cx: f1x, baseY: f1y, facing: s.fighter1.facing, frame: s.fighter1.frame, isP1: false, pal: pal)
                drawFighter(cx: f0x, baseY: f0y, facing: s.fighter0.facing, frame: s.fighter0.frame, isP1: true, pal: pal)
            } else {
                drawFighter(cx: f0x, baseY: f0y, facing: s.fighter0.facing, frame: s.fighter0.frame, isP1: true, pal: pal)
                drawFighter(cx: f1x, baseY: f1y, facing: s.fighter1.facing, frame: s.fighter1.frame, isP1: false, pal: pal)
            }
        }

        // 6. Status Banners / Overlays inside 320x200
        if s.phase == .titleAttract && s.overlay == .none {
            drawTitleBanner(s, pal: pal)
        } else if let banner = s.bannerText, s.overlay == .none {
            drawCenteredBanner(banner, sub: s.subBannerText, pal: pal)
        }

        if s.phase == .nameEntry {
            drawNameEntryOverlay(s, pal: pal)
        } else if s.phase == .paused && s.overlay == .none {
            drawCenteredBanner("PAUSED", sub: "PRESS F1 OR F2 TO RESUME", pal: pal)
        }

        if s.overlay == .highScores {
            drawHighScoresPage(s, pal: pal)
        } else if s.overlay == .controls {
            drawControlsPage(s, pal: pal)
        }
    }

    // MARK: - Panel HUD

    private func drawPanelHUD(_ s: RenderSnapshot, pal: Palette) {
        // Yin-Yang symbols for Player 1 (columns left) and Player 2/CPU (columns right)
        drawYinYangPair(halfPoints: s.halfPoints[0], xStart: 24, y: 6, rightToLeft: false, isP1: true, pal: pal)
        drawYinYangPair(halfPoints: s.halfPoints[1], xStart: 266, y: 6, rightToLeft: true, isP1: false, pal: pal)

        // Scores & Timer
        drawText(String(format: "%06d", s.scores[0]), x: 72, y: 8, color: pal.panelText)
        let clockStr = String(format: "%2d", s.timeRemainingSeconds)
        drawText(clockStr, x: 152, y: 8, color: pal.panelAccent)
        if s.isTwoPlayer {
            drawText(String(format: "%06d", s.scores[1]), x: 200, y: 8, color: pal.panelText)
        }

        // Bottom row: Rank / DEMO · High Score · Player Mode / Input Mode
        let leftTag = s.isDemo ? "DEMO" : s.rankTitle
        drawText(leftTag, x: 8, y: 28, color: pal.panelAccent)

        drawText("HI \(String(format: "%06d", s.highScore))", x: 120, y: 28, color: pal.panelText)

        if s.phase == .titleAttract {
            drawCenteredText(s.controlScheme.title, y: 18, color: pal.panelText)
            drawText(s.isTwoPlayer ? "2 PLAYER" : "1 PLAYER", x: 258, y: 28, color: pal.panelAccent)
        } else {
            drawText(s.isTwoPlayer ? "2P VERSUS" : "BOUT \(s.boutInStage)/2", x: 254, y: 28, color: pal.panelAccent)
        }
    }

    private func drawYinYangPair(halfPoints: Int, xStart: Int, y: Int, rightToLeft: Bool, isP1: Bool, pal: Palette) {
        let fullCount = halfPoints / 2
        let hasHalf = (halfPoints % 2) == 1
        for i in 0..<2 {
            let cx = rightToLeft ? (xStart + (1 - i) * 18) : (xStart + i * 18)
            if i < fullCount {
                drawYinYangSymbol(cx: cx, cy: y + 7, halfOnly: false, fillA: isP1 ? pal.p1Gi : pal.p2Gi, fillB: pal.outline, pal: pal)
            } else if i == fullCount && hasHalf {
                drawYinYangSymbol(cx: cx, cy: y + 7, halfOnly: true, fillA: isP1 ? pal.p1Gi : pal.p2Gi, fillB: pal.outline, pal: pal)
            } else {
                // Dim empty socket outline
                drawCircleOutline(cx: cx, cy: y + 7, r: 6, color: pal.bgSkyTop)
            }
        }
    }

    private func drawYinYangSymbol(cx: Int, cy: Int, halfOnly: Bool, fillA: UInt32, fillB: UInt32, pal: Palette) {
        let r = 6
        for dy in -r...r {
            for dx in -r...r {
                if dx * dx + dy * dy <= r * r {
                    if halfOnly && dx > 0 { continue }
                    let isLight = dx < 0 || (dx == 0 && dy < 0)
                    setPixel(x: cx + dx, y: cy + dy, rgba: isLight ? fillA : fillB)
                }
            }
        }
        drawCircleOutline(cx: cx, cy: cy, r: r, color: pal.outline)
    }

    private func drawCircleOutline(cx: Int, cy: Int, r: Int, color: UInt32) {
        for dy in -r...r {
            for dx in -r...r {
                let d2 = dx * dx + dy * dy
                if d2 <= r * r && d2 >= (r - 1) * (r - 1) {
                    setPixel(x: cx + dx, y: cy + dy, rgba: color)
                }
            }
        }
    }

    // MARK: - Classic Stage Backdrops

    private func drawStageBackdrop(_ stage: StageID, pal: Palette, isSpectrum: Bool) {
        // Sky gradient bands
        for y in 40..<142 {
            let col = y < 90 ? pal.bgSkyTop : pal.bgSkyBot
            fillRect(x: 0, y: y, w: width, h: 1, rgba: col)
        }

        switch stage {
        case .dojoCourtyard:
            // Rising sun + shoji wall + garden silhouettes
            drawFilledDisc(cx: 160, cy: 84, r: 22, color: isSpectrum ? pal.woodLight : 0xD85038FF)
            // Dojo roof beams left and right
            fillRect(x: 0, y: 40, w: 68, h: 102, rgba: pal.wood)
            fillRect(x: 12, y: 56, w: 44, h: 78, rgba: pal.snow)
            for gx in stride(from: 22, to: 56, by: 11) {
                fillRect(x: gx, y: 56, w: 2, h: 78, rgba: pal.wood)
            }
            for gy in stride(from: 70, to: 134, by: 16) {
                fillRect(x: 12, y: gy, w: 44, h: 2, rgba: pal.wood)
            }
            fillRect(x: 252, y: 40, w: 68, h: 102, rgba: pal.wood)
            fillRect(x: 264, y: 56, w: 44, h: 78, rgba: pal.snow)
            for gx in stride(from: 274, to: 308, by: 11) {
                fillRect(x: gx, y: 56, w: 2, h: 78, rgba: pal.wood)
            }
            for gy in stride(from: 70, to: 134, by: 16) {
                fillRect(x: 264, y: gy, w: 44, h: 2, rgba: pal.wood)
            }
            // Garden wall
            fillRect(x: 68, y: 126, w: 184, h: 16, rgba: pal.stone)
            fillRect(x: 68, y: 124, w: 184, h: 3, rgba: pal.outline)

        case .pagodaBridge:
            // Distant water + arched red bridge + multi-tier pagoda
            fillRect(x: 0, y: 120, w: width, h: 22, rgba: 0x204890FF)
            // Bridge arch
            for x in 175..<310 {
                let t = Double(x - 242) / 68.0
                let by = 114 + Int(t * t * 14.0)
                fillRect(x: x, y: by, w: 1, h: 10, rgba: pal.woodLight)
                setPixel(x: x, y: by - 4, rgba: pal.woodLight)
                if x % 14 == 0 { fillRect(x: x, y: by - 4, w: 2, h: 10, rgba: pal.wood) }
            }
            // Three-tier Pagoda on left
            for tier in 0..<3 {
                let y0 = 96 - tier * 20
                let w0 = 76 - tier * 14
                let x0 = 56 - w0 / 2
                fillRect(x: x0 + 8, y: y0, w: w0 - 16, h: 14, rgba: pal.wood)
                fillRect(x: x0, y: y0 - 4, w: w0, h: 5, rgba: pal.outline)
                fillRect(x: x0 + 2, y: y0 - 3, w: w0 - 4, h: 3, rgba: pal.woodLight)
            }
            fillRect(x: 55, y: 42, w: 2, h: 16, rgba: pal.gold)

        case .mountFuji:
            // Iconic Mount Fuji cone with snow cap + pine trees + stone lantern
            for y in 62..<142 {
                let halfW = 14 + (y - 62) * 14 / 10
                let x0 = 160 - halfW
                let col = y < 86 ? pal.snow : (y < 92 && ((y + x0) % 4 == 0) ? pal.snow : 0x423878FF)
                fillRect(x: x0, y: y, w: halfW * 2, h: 1, rgba: col)
            }
            // Foliage hills
            for x in 0..<width {
                let h = 12 + Int(sin(Double(x) * 0.06) * 5.0 + cos(Double(x) * 0.13) * 3.0)
                fillRect(x: x, y: 142 - h, w: 1, h: h, rgba: pal.foliage)
            }
            // Stone lantern left
            fillRect(x: 24, y: 112, w: 12, h: 30, rgba: pal.stone)
            fillRect(x: 20, y: 106, w: 20, h: 6, rgba: pal.stone)
            fillRect(x: 26, y: 114, w: 8, h: 6, rgba: pal.gold)

        case .greatBuddha:
            // Monumental Great Buddha (Kamakura / Temple backdrop for Bull round!)
            fillRect(x: 96, y: 126, w: 128, h: 16, rgba: pal.stone) // pedestal
            // Torso / robes
            fillRect(x: 112, y: 88, w: 96, h: 38, rgba: 0x386858FF)
            // Halo / aura
            drawCircleOutline(cx: 160, cy: 70, r: 22, color: pal.gold)
            // Head & ears
            fillRect(x: 144, y: 54, w: 32, h: 34, rgba: 0x4C806CFF)
            fillRect(x: 148, y: 48, w: 24, h: 8, rgba: 0x386858FF)
            fillRect(x: 140, y: 62, w: 4, h: 18, rgba: 0x4C806CFF)
            fillRect(x: 176, y: 62, w: 4, h: 18, rgba: 0x4C806CFF)
            // Tranquil pine boughs on flanks
            fillRect(x: 0, y: 40, w: 42, h: 18, rgba: pal.foliage)
            fillRect(x: 278, y: 40, w: 42, h: 18, rgba: pal.foliage)
        }
    }

    private func drawFilledDisc(cx: Int, cy: Int, r: Int, color: UInt32) {
        for dy in -r...r {
            for dx in -r...r {
                if dx * dx + dy * dy <= r * r {
                    setPixel(x: cx + dx, y: cy + dy, rgba: color)
                }
            }
        }
    }

    // MARK: - Judge & Bull Drawing

    private func drawJudge(cx: Int, baseY: Int, onRight: Bool, winnerIndex: Int?, pal: Palette) {
        // Seated grey-robed judge + raised decision flag
        fillRect(x: cx - 8, y: baseY - 12, w: 16, h: 12, rgba: pal.stone)
        fillRect(x: cx - 6, y: baseY - 24, w: 12, h: 14, rgba: pal.stone)
        fillRect(x: cx - 4, y: baseY - 31, w: 8, h: 7, rgba: pal.skin)
        fillRect(x: cx - 5, y: baseY - 32, w: 10, h: 3, rgba: pal.outline)
        if let win = winnerIndex {
            let fx = onRight ? cx - 6 : cx + 6
            let fy = baseY - 36
            fillRect(x: fx, y: fy, w: 2, h: 20, rgba: pal.wood)
            let flagCol = (win == 0) ? pal.p1Gi : pal.p2Gi
            fillRect(x: fx + (onRight ? -10 : 2), y: fy, w: 10, h: 7, rgba: flagCol)
            drawRectOutline(x: fx + (onRight ? -10 : 2), y: fy, w: 10, h: 7, color: pal.outline)
        }
    }

    private func drawBull(cx: Int, baseY: Int, frame: Int, phase: BullBonusRound.Phase, pal: Palette) {
        let fallen = (phase == .bullStopped || frame >= 0x40 && frame <= 0x42)
        if fallen {
            // Felled bull lying on the floor
            fillRect(x: cx - 22, y: baseY - 12, w: 44, h: 12, rgba: pal.bull)
            drawRectOutline(x: cx - 22, y: baseY - 12, w: 44, h: 12, color: pal.outline)
            fillRect(x: cx - 28, y: baseY - 10, w: 10, h: 8, rgba: pal.bull)
            fillRect(x: cx - 32, y: baseY - 14, w: 4, h: 3, rgba: pal.snow) // horns
            return
        }
        let strideOffset = (frame % 4) * 3 - 4
        // Massive charging bull silhouette facing left
        fillRect(x: cx - 18, y: baseY - 32, w: 38, h: 20, rgba: pal.bull)
        drawRectOutline(x: cx - 18, y: baseY - 32, w: 38, h: 20, color: pal.outline)
        // Muscular shoulder hump & lowered head
        fillRect(x: cx - 24, y: baseY - 34, w: 15, h: 19, rgba: pal.bull)
        fillRect(x: cx - 33, y: baseY - 24, w: 12, h: 12, rgba: pal.bull)
        drawRectOutline(x: cx - 33, y: baseY - 24, w: 12, h: 12, color: pal.outline)
        // Glaring eye + flared nostril
        setPixel(x: cx - 28, y: baseY - 20, rgba: pal.gold)
        setPixel(x: cx - 32, y: baseY - 15, rgba: pal.outline)
        // Curved white sharp horns
        fillRect(x: cx - 39, y: baseY - 27, w: 7, h: 3, rgba: pal.snow)
        fillRect(x: cx - 40, y: baseY - 30, w: 3, h: 4, rgba: pal.snow)
        fillRect(x: cx - 33, y: baseY - 29, w: 3, h: 5, rgba: pal.snow)
        // Floor shadow & 4 pumping muscular legs with hooves
        fillRect(x: cx - 22, y: baseY - 1, w: 46, h: 2, rgba: pal.floorShadow)
        fillRect(x: cx - 16 + strideOffset, y: baseY - 12, w: 5, h: 11, rgba: pal.bull)
        fillRect(x: cx - 10 + strideOffset, y: baseY - 11, w: 4, h: 10, rgba: pal.outline)
        fillRect(x: cx + 8 - strideOffset, y: baseY - 12, w: 5, h: 11, rgba: pal.bull)
        fillRect(x: cx + 14 - strideOffset, y: baseY - 11, w: 4, h: 10, rgba: pal.outline)
        fillRect(x: cx - 16 + strideOffset, y: baseY - 2, w: 5, h: 2, rgba: pal.outline)
        fillRect(x: cx + 8 - strideOffset, y: baseY - 2, w: 5, h: 2, rgba: pal.outline)
        // Whipping tail
        fillRect(x: cx + 20, y: baseY - 31, w: 3, h: 11, rgba: pal.outline)
        fillRect(x: cx + 22, y: baseY - 22, w: 3, h: 4, rgba: pal.bull)
    }

    // MARK: - Authentic Multi-Pose 8-Bit Karateka Sprite Renderer

    private struct FighterPoseSpec {
        var torsoDx: Int = 0
        var torsoDy: Int = 0
        var torsoTilt: Int = 0 // degrees approx represented as pixel shear
        var crouch: Bool = false
        var groundedLying: Bool = false
        var airborne: Bool = false
        var somersaultAngle: Int = 0 // 0=upright, 1=fwd tilt, 2=inverted, 3=back tilt
        var legFrontDx: Int = 6
        var legFrontDy: Int = 0 // negative lifts leg up!
        var legBackDx: Int = -6
        var legBackDy: Int = 0
        var armFrontDx: Int = 8
        var armFrontDy: Int = -24
        var armBackDx: Int = -4
        var armBackDy: Int = -22
    }

    private func poseSpec(forFrame frame: Int) -> FighterPoseSpec {
        var p = FighterPoseSpec()
        switch frame {
        case 0x00, 0x01, 0x02, 0x03, 0x30, 0x31, 0x32, 0x33:
            // Stance & walk cycle
            let phase = (frame % 4)
            let s = (phase == 1) ? 4 : (phase == 3 ? -4 : (phase == 2 ? 2 : 0))
            p.legFrontDx = 6 + s
            p.legBackDx = -6 - s
            p.armFrontDx = 10
            p.armFrontDy = -25
            p.armBackDx = 3
            p.armBackDy = -22
        case 0x04, 0x18, 0x1E:
            // Chamber / windup for kicks
            p.legFrontDx = 4
            p.legFrontDy = -12
            p.armFrontDx = 8
            p.armFrontDy = -26
        case 0x05: // Mid kick extended
            p.legFrontDx = 24
            p.legFrontDy = -20
            p.torsoTilt = -4
            p.armFrontDx = 6
            p.armBackDx = -8
        case 0x06: // Punch windup / stepping forward
            p.legFrontDx = 10
            p.armFrontDx = 6
            p.armFrontDy = -27
        case 0x07: // High Punch!
            p.legFrontDx = 12
            p.torsoTilt = 3
            p.armFrontDx = 24
            p.armFrontDy = -31
            p.armBackDx = -3
        case 0x08: // Low / short jab kick
            p.legFrontDx = 21
            p.legFrontDy = -9
            p.armFrontDx = 7
        case 0x09: // Airborne jump tuck
            p.airborne = true
            p.legFrontDx = 6
            p.legFrontDy = -10
            p.legBackDx = -6
            p.legBackDy = -8
            p.armFrontDy = -32
        case 0x0A, 0x3A: // Flying Jump Kick!
            p.airborne = true
            p.torsoTilt = -6
            p.legFrontDx = 26
            p.legFrontDy = -18
            p.legBackDx = -10
            p.legBackDy = -10
            p.armFrontDx = 12
            p.armBackDx = -10
        case 0x0B: // High Kick!
            p.legFrontDx = 23
            p.legFrontDy = -33
            p.torsoTilt = -6
            p.armBackDx = -9
        case 0x0C: // Crouch!
            p.crouch = true
            p.torsoDy = 12
            p.legFrontDx = 7
            p.legBackDx = -7
            p.armFrontDx = 9
            p.armFrontDy = -15
        case 0x0D: // Low Crouch Punch (Bull stopper!)
            p.crouch = true
            p.torsoDy = 12
            p.armFrontDx = 24
            p.armFrontDy = -16
        case 0x0E: // High Block
            p.armFrontDx = 9
            p.armFrontDy = -35
            p.armBackDx = 6
            p.armBackDy = -26
        case 0x0F, 0x10: // Forward Foot Sweep
            p.crouch = true
            p.torsoDy = 15
            p.legFrontDx = (frame == 0x10) ? 26 : 14
            p.legFrontDy = -3
            p.legBackDx = -10
            p.armFrontDx = 4
            p.armFrontDy = -14
        case 0x11, 0x22, 0x12: // Roundhouse behind (hits backwards!)
            p.torsoTilt = 5
            p.legBackDx = (frame == 0x12) ? -25 : -14
            p.legBackDy = -26
            p.armFrontDx = 9
        case 0x13: // Stepping Low Punch
            p.crouch = true
            p.torsoDy = 10
            p.legFrontDx = 13
            p.armFrontDx = 24
            p.armFrontDy = -18
        case 0x14, 0x15, 0x16, 0x17, 0x20: // Somersault frames
            p.airborne = true
            p.somersaultAngle = (frame == 0x20) ? 2 : ((frame == 0x14 || frame == 0x15) ? 1 : 3)
        case 0x19: // Jump crouch prep / landing
            p.crouch = true
            p.torsoDy = 7
            p.armFrontDy = -20
        case 0x1A, 0x21: // Respectful Bow
            p.torsoTilt = (frame == 0x21) ? 8 : 2
            p.armFrontDx = 4
            p.armFrontDy = -16
            p.legFrontDx = 2
            p.legBackDx = -2
        case 0x1B, 0x1C, 0x1D, 0x1F, 0x24: // About-turn & Back Kick!
            p.torsoTilt = 4
            p.legBackDx = (frame == 0x24) ? -26 : -10
            p.legBackDy = (frame == 0x24) ? -22 : -14
        case 0x23: // Low Block
            p.crouch = true
            p.torsoDy = 9
            p.armFrontDx = 11
            p.armFrontDy = -14
        case 0x25, 0x26, 0x27, 0x29, 0x2A, 0x2B, 0x2D, 0x2E, 0x35, 0x36: // Staggering / falling
            p.torsoTilt = -8
            p.torsoDy = 8
            p.legFrontDx = 12
            p.legFrontDy = -6
            p.armFrontDx = -6
            p.armFrontDy = -28
        case 0x28, 0x2C, 0x2F, 0x37, 0x38: // Knocked down on floor
            p.groundedLying = true
        case 0x34, 0x39: // Back Sweep (hits behind low!)
            p.crouch = true
            p.torsoDy = 15
            p.legBackDx = (frame == 0x39) ? -26 : -14
            p.legBackDy = -3
        default:
            break
        }
        return p
    }

    private func drawFighter(cx: Int, baseY: Int, facing: Facing, frame: Int, isP1: Bool, pal: Palette) {
        let dir = facing == .right ? 1 : -1
        let gi = isP1 ? pal.p1Gi : pal.p2Gi
        let shade = isP1 ? pal.p1Shade : pal.p2Shade
        let p = poseSpec(forFrame: frame)

        if p.groundedLying {
            // Flat stretched knocked-down karateka
            drawThickSegment(x0: cx - 16 * dir, y0: baseY - 4, x1: cx + 10 * dir, y1: baseY - 3, r: 3, fill: gi, outline: pal.outline)
            drawFilledDisc(cx: cx - 18 * dir, cy: baseY - 6, r: 4, color: pal.skin)
            fillRect(x: cx - 3 * dir - 1, y: baseY - 6, w: 3, h: 5, rgba: pal.belt)
            return
        }

        if p.somersaultAngle != 0 {
            // Dynamic tucked aerial spin silhouette
            let sy = baseY - 22
            drawFilledDisc(cx: cx, cy: sy, r: 9, color: gi)
            drawCircleOutline(cx: cx, cy: sy, r: 9, color: pal.outline)
            let hx = p.somersaultAngle == 2 ? cx : (cx + (p.somersaultAngle == 1 ? 6 : -6) * dir)
            let hy = p.somersaultAngle == 2 ? sy + 8 : sy - 7
            drawFilledDisc(cx: hx, cy: hy, r: 4, color: pal.skin)
            fillRect(x: cx - 3, y: sy - 2, w: 6, h: 3, rgba: pal.belt)
            return
        }

        let hipX = cx + p.torsoDx * dir
        let hipY = baseY - 18 + p.torsoDy
        let shX = hipX + p.torsoTilt * dir
        let shY = hipY - (p.crouch ? 12 : 16)

        // Floor shadow under fighter
        fillRect(x: cx - 10, y: 158, w: 20, h: 2, rgba: pal.floorShadow)

        // Back leg & Front leg
        drawThickSegment(x0: hipX, y0: hipY, x1: cx + p.legBackDx * dir, y1: baseY + p.legBackDy, r: 3, fill: shade, outline: pal.outline)
        drawThickSegment(x0: hipX, y0: hipY, x1: cx + p.legFrontDx * dir, y1: baseY + p.legFrontDy, r: 3, fill: gi, outline: pal.outline)
        // Bare feet highlights
        fillRect(x: cx + p.legBackDx * dir - 2, y: baseY + p.legBackDy - 2, w: 4, h: 3, rgba: pal.skin)
        fillRect(x: cx + p.legFrontDx * dir - 2, y: baseY + p.legFrontDy - 2, w: 4, h: 3, rgba: pal.skin)

        // Torso Gi + Black Belt
        drawThickSegment(x0: hipX, y0: hipY, x1: shX, y1: shY, r: 5, fill: gi, outline: pal.outline)
        fillRect(x: hipX - 5, y: hipY - 3, w: 10, h: 3, rgba: pal.belt)

        // Arms & Fists
        drawThickSegment(x0: shX, y0: shY + 2, x1: cx + p.armBackDx * dir, y1: baseY + p.armBackDy, r: 2, fill: shade, outline: pal.outline)
        drawThickSegment(x0: shX, y0: shY + 2, x1: cx + p.armFrontDx * dir, y1: baseY + p.armFrontDy, r: 2, fill: gi, outline: pal.outline)
        fillRect(x: cx + p.armFrontDx * dir - 2, y: baseY + p.armFrontDy - 2, w: 4, h: 4, rgba: pal.skin)

        // Head & hair
        let headX = shX + (p.torsoTilt / 2) * dir
        let headY = shY - 6
        drawFilledDisc(cx: headX, cy: headY, r: 4, color: pal.skin)
        fillRect(x: headX - 4, y: headY - 5, w: 8, h: 3, rgba: pal.outline) // hair
        // Headband for P1
        fillRect(x: headX - 4, y: headY - 2, w: 8, h: 1, rgba: isP1 ? pal.gold : pal.p2Gi)
    }

    private func drawThickSegment(x0: Int, y0: Int, x1: Int, y1: Int, r: Int, fill: UInt32, outline: UInt32) {
        let steps = max(1, max(abs(x1 - x0), abs(y1 - y0)))
        for s in 0...steps {
            let x = x0 + (x1 - x0) * s / steps
            let y = y0 + (y1 - y0) * s / steps
            drawFilledDisc(cx: x, cy: y, r: r + 1, color: outline)
        }
        for s in 0...steps {
            let x = x0 + (x1 - x0) * s / steps
            let y = y0 + (y1 - y0) * s / steps
            drawFilledDisc(cx: x, cy: y, r: r, color: fill)
        }
    }

    // MARK: - Title & Overlays

    private func drawTitleBanner(_ s: RenderSnapshot, pal: Palette) {
        fillRect(x: 34, y: 46, w: 252, h: 40, rgba: pal.outline)
        drawRectOutline(x: 34, y: 46, w: 252, h: 40, color: pal.gold)
        drawCenteredText("THE WAY OF THE", y: 52, color: pal.panelAccent)
        drawCenteredText("EXPLODING FIST", y: 63, color: pal.gold)
        let blink = (s.elapsedSeconds * 2.0).truncatingRemainder(dividingBy: 2.0) < 1.2
        if blink {
            drawCenteredText("PRESS F1 OR SPACE TO PLAY", y: 76, color: pal.p1Gi)
        }
        drawCenteredText("F5 SCORES  F6 CONTROLS  F7 MODE  F8 \(s.controlScheme.title)", y: 184, color: pal.outline)
    }

    private func drawCenteredBanner(_ title: String, sub: String?, pal: Palette) {
        let h = (sub == nil) ? 22 : 34
        let y = 48
        fillRect(x: 40, y: y, w: 240, h: h, rgba: pal.outline)
        drawRectOutline(x: 40, y: y, w: 240, h: h, color: pal.gold)
        drawCenteredText(title, y: y + 7, color: pal.gold)
        if let sub {
            drawCenteredText(sub, y: y + 19, color: pal.panelAccent)
        }
    }

    private func drawNameEntryOverlay(_ s: RenderSnapshot, pal: Palette) {
        fillRect(x: 44, y: 68, w: 232, h: 64, rgba: pal.outline)
        drawRectOutline(x: 44, y: 68, w: 232, h: 64, color: pal.gold)
        drawCenteredText("NEW HIGH SCORE: \(s.scores[0])", y: 76, color: pal.gold)
        drawCenteredText("RANK: \(s.rankTitle)", y: 88, color: pal.panelAccent)
        let cursor = (s.nameEntryBuffer.padding(toLength: 6, withPad: "_", startingAt: 0))
        drawCenteredText("NAME: \(cursor)", y: 104, color: pal.p1Gi)
        drawCenteredText("TYPE LETTERS, RETURN TO SAVE", y: 118, color: pal.panelText)
    }

    private func drawHighScoresPage(_ s: RenderSnapshot, pal: Palette) {
        fillRect(x: 16, y: 44, w: 288, h: 150, rgba: pal.outline)
        drawRectOutline(x: 16, y: 44, w: 288, h: 150, color: pal.gold)
        drawCenteredText("HALL OF MASTERS - TOP 10", y: 50, color: pal.gold)
        for (idx, entry) in s.highScores.prefix(10).enumerated() {
            let y = 64 + idx * 11
            let rankCol = idx == 0 ? pal.gold : pal.panelAccent
            let line = String(format: "%2d. %-6@  %-8@  %6d", idx + 1, entry.name as NSString, entry.rankTitle as NSString, entry.score)
            drawText(line, x: 40, y: y, color: rankCol)
        }
        drawCenteredText("PRESS F5 OR ESC TO CLOSE", y: 180, color: pal.panelText)
    }

    private func drawControlsPage(_ s: RenderSnapshot, pal: Palette) {
        fillRect(x: 10, y: 42, w: 300, h: 154, rgba: pal.outline)
        drawRectOutline(x: 10, y: 42, w: 300, h: 154, color: pal.gold)
        let padLabel: String
        switch s.padGlyphStyle {
        case .playStation: padLabel = "DUALSENSE"
        case .xbox: padLabel = "XBOX PAD"
        case .none: padLabel = "GAMEPAD"
        }
        drawCenteredText("THE 18 CLASSIC MOVES (\(s.controlScheme.title) / \(padLabel))", y: 48, color: pal.gold)

        let fireBtn = s.padGlyphStyle == .playStation ? "CROSS/R1" : "A/RB"
        // Keep every line <= 46 chars so it fits inside the 300px box with margin (46 * 6 = 276px)
        let lines = [
            "1P: ARROWS/WASD + SPACE/SHIFT   E: TURN",
            "2P: IJKL + ENTER/R-SHIFT (P2)",
            "\(padLabel): 8-WAY STICK/DPAD + \(fireBtn)",
            "NO FIRE: U=JUMP  UF=HI PUNCH  F=WALK",
            "NO FIRE: D=CROUCH  B=GUARD  UB=SOMERSAULT",
            "         DF=STEP PUNCH  DB=BACK ROLL",
            "FIRE+  : U=FLY KICK  UF=HI KICK  F=MID",
            "         DF=JAB  D=SWEEP  DB=BACK SWEEP",
            "         B=TURN/BACK KICK  UB=ROUNDHOUSE",
            "BULL   : CROUCH THEN DF = CROUCH PUNCH",
            "SPIN   : RELEASE FIRE MID BACK-KICK",
            "F8 CYCLES CONTROL (NOW: \(s.controlScheme.title))"
        ]
        for (i, line) in lines.enumerated() {
            let col = (i < 3) ? pal.panelAccent : (i == 11 ? pal.gold : pal.p1Gi)
            drawText(line, x: 18, y: 58 + i * 10, color: col)
        }
        drawCenteredText("PRESS F6 OR ESC TO CLOSE", y: 183, color: pal.panelText)
    }

    // MARK: - Primitives & Crisp 5x7 Bitmap Font

    public func setPixel(x: Int, y: Int, rgba: UInt32) {
        guard x >= 0 && x < width && y >= 0 && y < height else { return }
        let idx = (y * width + x) * 4
        pixels[idx + 0] = UInt8((rgba >> 24) & 0xFF)
        pixels[idx + 1] = UInt8((rgba >> 16) & 0xFF)
        pixels[idx + 2] = UInt8((rgba >> 8) & 0xFF)
        pixels[idx + 3] = UInt8(rgba & 0xFF)
    }

    public func fillRect(x: Int, y: Int, w: Int, h: Int, rgba: UInt32) {
        let x0 = max(0, x), y0 = max(0, y)
        let x1 = min(width, x + w), y1 = min(height, y + h)
        guard x0 < x1 && y0 < y1 else { return }
        let r = UInt8((rgba >> 24) & 0xFF)
        let g = UInt8((rgba >> 16) & 0xFF)
        let b = UInt8((rgba >> 8) & 0xFF)
        let a = UInt8(rgba & 0xFF)
        for py in y0..<y1 {
            var idx = (py * width + x0) * 4
            for _ in x0..<x1 {
                pixels[idx + 0] = r
                pixels[idx + 1] = g
                pixels[idx + 2] = b
                pixels[idx + 3] = a
                idx += 4
            }
        }
    }

    public func drawRectOutline(x: Int, y: Int, w: Int, h: Int, color: UInt32) {
        fillRect(x: x, y: y, w: w, h: 1, rgba: color)
        fillRect(x: x, y: y + h - 1, w: w, h: 1, rgba: color)
        fillRect(x: x, y: y, w: 1, h: h, rgba: color)
        fillRect(x: x + w - 1, y: y, w: 1, h: h, rgba: color)
    }

    public func drawCenteredText(_ text: String, y: Int, color: UInt32) {
        let tw = text.count * 6
        drawText(text, x: (width - tw) / 2, y: y, color: color)
    }

    public func drawText(_ text: String, x: Int, y: Int, color: UInt32) {
        var cx = x
        for ch in text.uppercased() {
            if let rows = Self.font5x7[ch] {
                for (ry, bits) in rows.enumerated() {
                    for rx in 0..<5 {
                        if (bits & (1 << (4 - rx))) != 0 {
                            setPixel(x: cx + rx, y: y + ry, rgba: color)
                        }
                    }
                }
            }
            cx += 6
        }
    }

    private static let font5x7: [Character: [UInt8]] = [
        " ": [0,0,0,0,0,0,0],
        "!": [4,4,4,4,4,0,4],
        "-": [0,0,0,31,0,0,0],
        "+": [0,4,4,31,4,4,0],
        ".": [0,0,0,0,0,0,4],
        ",": [0,0,0,0,0,4,8],
        ":": [0,4,0,0,0,4,0],
        "/": [1,2,2,4,8,8,16],
        "(": [2,4,8,8,8,4,2],
        ")": [8,4,2,2,2,4,8],
        "=": [0,0,31,0,31,0,0],
        "_": [0,0,0,0,0,0,31],
        "0": [14,17,19,21,25,17,14],
        "1": [4,12,4,4,4,4,14],
        "2": [14,17,1,6,8,16,31],
        "3": [31,2,4,2,1,17,14],
        "4": [2,6,10,18,31,2,2],
        "5": [31,16,30,1,1,17,14],
        "6": [6,8,16,30,17,17,14],
        "7": [31,1,2,4,8,8,8],
        "8": [14,17,17,14,17,17,14],
        "9": [14,17,17,15,1,2,12],
        "A": [14,17,17,31,17,17,17],
        "B": [30,17,17,30,17,17,30],
        "C": [14,17,16,16,16,17,14],
        "D": [28,18,17,17,17,18,28],
        "E": [31,16,16,30,16,16,31],
        "F": [31,16,16,30,16,16,16],
        "G": [14,17,16,23,17,17,15],
        "H": [17,17,17,31,17,17,17],
        "I": [14,4,4,4,4,4,14],
        "J": [7,2,2,2,2,18,12],
        "K": [17,18,20,24,20,18,17],
        "L": [16,16,16,16,16,16,31],
        "M": [17,27,21,21,17,17,17],
        "N": [17,25,21,19,17,17,17],
        "O": [14,17,17,17,17,17,14],
        "P": [30,17,17,30,16,16,16],
        "Q": [14,17,17,17,21,18,13],
        "R": [30,17,17,30,20,18,17],
        "S": [15,16,16,14,1,1,30],
        "T": [31,4,4,4,4,4,4],
        "U": [17,17,17,17,17,17,14],
        "V": [17,17,17,17,17,10,4],
        "W": [17,17,17,21,21,27,17],
        "X": [17,17,10,4,10,17,17],
        "Y": [17,17,10,4,4,4,4],
        "Z": [31,1,2,4,8,16,31]
    ]
}
