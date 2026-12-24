import Foundation

/// Period-accurate 1985 ZX Spectrum ULA (`256 × 192` bitmap + `32 × 24` attributes) rasterizer.
/// Renders bit-accurate Spectrum backgrounds, fighter frames, P2 cross-hatch shading,
/// Yin-Yang UDGs, Sinclair 48K ROM typography, Loading Screen, and Bull Bonus sprites.
public final class ClassicRasterizer {
    public let width = FistConstants.classicWidth   // 256
    public let height = FistConstants.classicHeight // 192
    public private(set) var pixels: [UInt8]

    private var bitmap: [UInt8]
    private var attributes: [UInt8]

    public init() {
        self.pixels = [UInt8](repeating: 0, count: FistConstants.classicWidth * FistConstants.classicHeight * 4)
        self.bitmap = [UInt8](repeating: 0, count: 6144)
        self.attributes = [UInt8](repeating: 0x38, count: 768)
    }

    public func render(snapshot s: RenderSnapshot) {
        if s.overlay == .highScores {
            drawHighScoresScreen(s)
            flushULA(mono: s.classicPalette == .spectrumMono)
            return
        }
        if s.overlay == .controls {
            drawControlsScreen(s)
            flushULA(mono: s.classicPalette == .spectrumMono)
            return
        }
        if s.phase == .nameEntry {
            drawNameEntryScreen(s)
            flushULA(mono: s.classicPalette == .spectrumMono)
            return
        }

        // During Title/Attract, alternate between the authentic 1985 Loading Screen
        // (first 4.5s, then 4.5s every 18s) and live Spectrum DEMO combat.
        if s.phase == .titleAttract {
            let cycle = s.elapsedSeconds.truncatingRemainder(dividingBy: 18.0)
            if cycle < 9 {
                let scr = ZXSpectrumAssets.loadingScreen
                // Up one character row: only sky is lost, and the bottom two rows hold the scores and the prompt.
                bitmap = scr.bitmap
                for line in 0..<184 { for c in 0..<32 { bitmap[line * 32 + c] = scr.bitmap[(line + 8) * 32 + c] } }
                attributes = scr.attributes
                for row in 0..<23 { for c in 0..<32 { attributes[row * 32 + c] = scr.attributes[(row + 1) * 32 + c] } }
                drawTitleScores(s)
                flushULA(mono: s.classicPalette == .spectrumMono)
                return
            }
        }

        // Load exact ZX Spectrum background bitmap + attribute map
        let bgIdx = max(0, min(2, s.stage.zxBackgroundIndex))
        let bg = ZXSpectrumAssets.backgrounds[bgIdx]
        bitmap = bg.bitmap
        attributes = bg.attributes

        // Stamp top 4 character rows (HUD) directly onto the ULA screen
        drawTopHUD(s)

        if s.phase == .bullBonus && s.bull.active {
            // Player 1 fighter + Charging Bull
            let f0x = mapFighterX(s.fighter0.x, prevX: s.fighter0.prevX, alpha: s.alpha)
            let f0y = mapFighterY(s.fighter0.y, prevY: s.fighter0.prevY, alpha: s.alpha)
            stampFighter(frameIndex: s.fighter0.frame, xPx: f0x, baseY: f0y,
                         facingLeft: s.fighter0.facing == .left, isPlayer2: false)

            let bx = mapBullX(s.bull.x, prevX: s.bull.prevX, alpha: s.alpha)
            let by = 146 + (s.bull.y - FistConstants.floorY) * 2
            stampBull(frameIndex: s.bull.frame, xPx: bx, yPx: by)
        } else {
            let f0x = mapFighterX(s.fighter0.x, prevX: s.fighter0.prevX, alpha: s.alpha)
            let f0y = mapFighterY(s.fighter0.y, prevY: s.fighter0.prevY, alpha: s.alpha)
            let f1x = mapFighterX(s.fighter1.x, prevX: s.fighter1.prevX, alpha: s.alpha)
            let f1y = mapFighterY(s.fighter1.y, prevY: s.fighter1.prevY, alpha: s.alpha)

            // Draw non-attacking fighter first, attacker on top (matches Draw_Order $C427)
            if s.fighter0.isAttacking && !s.fighter1.isAttacking {
                stampFighter(frameIndex: s.fighter1.frame, xPx: f1x, baseY: f1y,
                             facingLeft: s.fighter1.facing == .left, isPlayer2: true)
                stampFighter(frameIndex: s.fighter0.frame, xPx: f0x, baseY: f0y,
                             facingLeft: s.fighter0.facing == .left, isPlayer2: false)
            } else {
                stampFighter(frameIndex: s.fighter0.frame, xPx: f0x, baseY: f0y,
                             facingLeft: s.fighter0.facing == .left, isPlayer2: false)
                stampFighter(frameIndex: s.fighter1.frame, xPx: f1x, baseY: f1y,
                             facingLeft: s.fighter1.facing == .left, isPlayer2: true)
            }
        }

        // Judge decision banner / Pause box
        if s.phase == .paused {
            drawPausedBanner()
        } else if let banner = s.bannerText, !banner.isEmpty, s.phase != .titleAttract {
            drawCenteredCallout(banner)
        } else if s.phase == .titleAttract {
            // Subtle mode hint inside open top HUD row so player sees 1P/2P toggle & PLAY
            let modeHint = s.isTwoPlayer ? "2P VS  F1:PLAY" : "PRESS F1: PLAY"
            printText(modeHint, col: 17, yPx: 24)
        }

        flushULA(mono: s.classicPalette == .spectrumMono)
    }

    // MARK: - Coordinate Mapping

    private func mapFighterX(_ x: Int, prevX: Int, alpha: Double) -> Int {
        let interp = Double(prevX) + Double(x - prevX) * alpha
        return max(0, min(198, Int((interp * 1.32).rounded())))
    }

    private func mapFighterY(_ y: Int, prevY: Int, alpha: Double) -> Int {
        let interp = Double(prevY) + Double(y - prevY) * alpha
        return 120 + Int(((interp - Double(FistConstants.floorY)) * 2.0).rounded())
    }

    private func mapBullX(_ x: Int, prevX: Int, alpha: Double) -> Int {
        let interp = Double(prevX) + Double(x - prevX) * alpha
        return max(-40, min(252, Int((interp * 1.32).rounded())))
    }

    // MARK: - Top HUD (`rows 0..3`)

    private func drawTopHUD(_ s: RenderSnapshot) {
        // P1 Score at $0100 (col 1, y 0, 6 chars right-aligned)
        printText(formatScore(s.scores[0]), col: 1, yPx: 0)

        // Time at $0B00 (col 11, y 0, 5 chars right-aligned -> digits at cols 14..15)
        let t = max(0, min(99, s.timeRemainingSeconds))
        let timeStr = String(format: "%5d", t)
        printText(timeStr, col: 11, yPx: 0)

        // P2 Score at $1600 (col 22, y 0) when 2-Player mode or demo
        if s.isTwoPlayer || s.isDemo {
            printText(formatScore(s.scores[1]), col: 22, yPx: 0)
        }

        // Yin-Yang UDGs (col 4 & col 1 for P1, col 26 & col 29 for P2, y = 8)
        let p1hp = max(0, min(4, s.halfPoints[0]))
        if p1hp >= 1 {
            drawYinYang(full: p1hp >= 2, col: 4, yPx: 8)
        }
        if p1hp >= 3 {
            drawYinYang(full: p1hp >= 4, col: 1, yPx: 8)
        }

        let p2hp = max(0, min(4, s.halfPoints[1]))
        if p2hp >= 1 {
            drawYinYang(full: p2hp >= 2, col: 26, yPx: 8)
        }
        if p2hp >= 3 {
            drawYinYang(full: p2hp >= 4, col: 29, yPx: 8)
        }

        // Player count at row 3 (y 24) and High Score (col 10, y 24)
        let pCount = s.isTwoPlayer ? "2 PLAYER" : "1 PLAYER"
        printText(pCount, col: 1, yPx: 24)
        printText(formatScore(s.highScore), col: 10, yPx: 24)

        // Rank / DEMO cleanly inside row 4 (y 32) above scenery spires
        if s.isDemo {
            printText("DEMO", col: 2, yPx: 32)
        } else if s.isTwoPlayer {
            printText("BOUT \(s.boutInStage) OF 4", col: 1, yPx: 32)
        } else {
            printText(s.rankTitle, col: 1, yPx: 32)
        }
    }

    private func formatScore(_ value: Int) -> String {
        let clamped = max(0, value % 1_000_000)
        return String(format: "%6d", clamped)
    }

    private func drawYinYang(full: Bool, col: Int, yPx: Int) {
        let src = full ? ZXSpectrumAssets.yinYangFull : ZXSpectrumAssets.yinYangHalf
        let cells = [(col, yPx), (col + 1, yPx), (col, yPx + 8), (col + 1, yPx + 8)]
        for (i, pos) in cells.enumerated() {
            let (cx, cy) = pos
            guard cx >= 0 && cx < 32 else { continue }
            for r in 0..<8 {
                let sy = cy + r
                if sy >= 0 && sy < 192 {
                    bitmap[sy * 32 + cx] = src[i * 8 + r]
                }
            }
        }
    }

    private func drawCenteredCallout(_ rawText: String) {
        let txt = String(rawText.prefix(28))
        let pad = txt.count + 2
        let startCol = max(0, (32 - pad) / 2)
        let boxRow = 2
        // Clean paper=yellow(6), ink=black(0), bright -> 0x70
        for c in startCol..<(startCol + pad) where c < 32 {
            attributes[boxRow * 32 + c] = 0x70
            for y in (boxRow * 8)..<((boxRow + 1) * 8) {
                bitmap[y * 32 + c] = 0x00
            }
        }
        printText(txt, col: startCol + 1, yPx: boxRow * 8)
    }

    private func drawPausedBanner() {
        clearRectCells(col: 7, row: 9, width: 18, height: 6, attr: 0x46) // Bright yellow on black
        drawBoxCells(col: 7, row: 9, width: 18, height: 6, attr: 0x45)
        printText("PAUSED", col: 13, yPx: 10 * 8)
        printText("F1/P TO RESUME", col: 9, yPx: 12 * 8)
        printText("F11 FOR TITLE", col: 9, yPx: 13 * 8)
    }

    // MARK: - Authentic ZX Spectrum Fighter Stamping ($C36E / $8803 / $B500-$B900)

    private func stampFighter(frameIndex: Int, xPx: Int, baseY: Int, facingLeft: Bool, isPlayer2: Bool) {
        let frames = ZXSpectrumAssets.fighterFrames
        guard frameIndex >= 0 && frameIndex < frames.count else { return }
        let frame = frames[frameIndex]
        let t = ZXSpectrumAssets.tables

        var sData = [UInt8](repeating: 0, count: 8)
        var sMask = [UInt8](repeating: 0xFF, count: 8)

        for piece in frame.pieces {
            let scCount = piece.scanlines.count
            let startY = (piece.pieceY == 0xFF) ? (190 - scCount) : (baseY + piece.pieceY)

            for (li, line) in piece.scanlines.enumerated() {
                let sy = startY + li
                guard sy >= 0 && sy < 192 else { continue }
                let data = line.bytes
                let len = data.count
                guard len > 0 else { continue }

                var rowBytes = [UInt8](repeating: 0, count: 7)
                var rowMask = [UInt8](repeating: 0xFF, count: 7)

                let useFirstTx = (li & 1) == 0
                if facingLeft {
                    let revIndent = 7 - line.indent - len
                    for k in 0..<len {
                        let raw = data[len - 1 - k]
                        let transformed: UInt8 = isPlayer2
                            ? (useFirstTx ? t.firstTransform[Int(raw)] : t.secondTransform[Int(raw)])
                            : raw
                        let rb = t.bitReverse[Int(transformed)]
                        let col = revIndent + k
                        guard col >= 0 && col < 7 else { continue }
                        rowBytes[col] = rb
                        if len == 1 {
                            rowMask[col] = t.leftMask[Int(rb)] | t.rightMask[Int(rb)]
                        } else if k == 0 {
                            rowMask[col] = t.leftMask[Int(rb)]
                        } else if k == len - 1 {
                            rowMask[col] = t.rightMask[Int(rb)]
                        } else {
                            rowMask[col] = 0x00
                        }
                    }
                } else {
                    for k in 0..<len {
                        let raw = data[k]
                        let rb: UInt8 = isPlayer2
                            ? (useFirstTx ? t.firstTransform[Int(raw)] : t.secondTransform[Int(raw)])
                            : raw
                        let col = line.indent + k
                        guard col >= 0 && col < 7 else { continue }
                        rowBytes[col] = rb
                        if len == 1 {
                            rowMask[col] = t.leftMask[Int(rb)] | t.rightMask[Int(rb)]
                        } else if k == 0 {
                            rowMask[col] = t.leftMask[Int(rb)]
                        } else if k == len - 1 {
                            rowMask[col] = t.rightMask[Int(rb)]
                        } else {
                            rowMask[col] = 0x00
                        }
                    }
                }

                stamp7ByteRow(rowBytes: rowBytes, rowMask: rowMask, xPx: xPx, sy: sy, sData: &sData, sMask: &sMask)
            }
        }
    }

    private func stampBull(frameIndex: Int, xPx: Int, yPx: Int) {
        let bullIdx = frameIndex - 0x3B
        let frames = ZXSpectrumAssets.bullFrames
        guard bullIdx >= 0 && bullIdx < frames.count else { return }
        let bf = frames[bullIdx]

        var sData = [UInt8](repeating: 0, count: 8)
        var sMask = [UInt8](repeating: 0xFF, count: 8)
        var rowBytes = [UInt8](repeating: 0, count: 7)
        var rowMask = [UInt8](repeating: 0xFF, count: 7)

        for y in 0..<42 {
            let sy = yPx + y
            guard sy >= 0 && sy < 192 else { continue }
            let rowOff = y * 7
            for c in 0..<7 {
                rowBytes[c] = bf.ink[rowOff + c]
                rowMask[c] = bf.mask[rowOff + c]
            }
            stamp7ByteRow(rowBytes: rowBytes, rowMask: rowMask, xPx: xPx, sy: sy, sData: &sData, sMask: &sMask)
        }
    }

    @inline(__always)
    private func stamp7ByteRow(rowBytes: [UInt8], rowMask: [UInt8], xPx: Int, sy: Int,
                               sData: inout [UInt8], sMask: inout [UInt8]) {
        for i in 0..<8 {
            sData[i] = 0
            sMask[i] = 0xFF
        }
        let byteX = xPx >= 0 ? (xPx >> 3) : ((xPx - 7) >> 3)
        let shift = xPx - (byteX << 3) // 0...7

        if shift == 0 {
            for c in 0..<7 {
                let cx = byteX + c
                if cx >= 0 && cx < 32 {
                    let pos = sy * 32 + cx
                    bitmap[pos] = (bitmap[pos] & rowMask[c]) | rowBytes[c]
                }
            }
            return
        }

        let rShift = shift
        let lShift = 8 - shift
        let hiPad = UInt8((0xFF << lShift) & 0xFF)
        let loPad = UInt8(0xFF >> rShift)
        for c in 0..<7 {
            let d = rowBytes[c]
            let m = rowMask[c]
            sData[c] |= (d >> rShift)
            sData[c + 1] |= UInt8((Int(d) << lShift) & 0xFF)

            let m16 = ((Int(m) << 8) | 0xFF) >> rShift
            sMask[c] &= UInt8((m16 >> 8) & 0xFF) | hiPad
            sMask[c + 1] &= UInt8(m16 & 0xFF) | loPad
        }

        for k in 0..<8 {
            let cx = byteX + k
            if cx >= 0 && cx < 32 {
                let pos = sy * 32 + cx
                bitmap[pos] = (bitmap[pos] & sMask[k]) | sData[k]
            }
        }
    }

    // MARK: - Sinclair 48K ROM Text & Menu Overlays

    private func printText(_ text: String, col: Int, yPx: Int, attr: UInt8? = nil) {
        let font = ZXSpectrumAssets.romFont
        let baseRow = yPx >> 3
        for (i, ch) in text.utf8.enumerated() {
            let cx = col + i
            guard cx >= 0 && cx < 32 else { continue }
            let code = Int(ch)
            let glyphIdx = (code >= 0x20 && code <= 0x7F) ? (code - 0x20) : 0
            let base = glyphIdx * 8
            for r in 0..<8 {
                let sy = yPx + r
                if sy >= 0 && sy < 192 {
                    bitmap[sy * 32 + cx] = font[base + r]
                }
            }
            if let attr {
                if baseRow >= 0 && baseRow < 24 { attributes[baseRow * 32 + cx] = attr }
                if (yPx & 7) != 0 && baseRow + 1 < 24 { attributes[(baseRow + 1) * 32 + cx] = attr }
            }
        }
    }

    private func fillScreen(attr: UInt8) {
        for i in 0..<6144 { bitmap[i] = 0 }
        for i in 0..<768 { attributes[i] = attr }
    }

    private func clearRectCells(col: Int, row: Int, width: Int, height: Int, attr: UInt8) {
        for r in max(0, row)..<min(24, row + height) {
            for c in max(0, col)..<min(32, col + width) {
                attributes[r * 32 + c] = attr
                for y in (r * 8)..<((r + 1) * 8) {
                    bitmap[y * 32 + c] = 0
                }
            }
        }
    }

    private func drawBoxCells(col: Int, row: Int, width: Int, height: Int, attr: UInt8) {
        let right = col + width - 1
        let bottom = row + height - 1
        for c in col...right where c >= 0 && c < 32 {
            if row >= 0 && row < 24 {
                attributes[row * 32 + c] = attr
                bitmap[(row * 8 + 2) * 32 + c] = (c == col) ? 0x3F : (c == right ? 0xFC : 0xFF)
                bitmap[(row * 8 + 4) * 32 + c] = (c == col) ? 0x0F : (c == right ? 0xF0 : 0xFF)
            }
            if bottom >= 0 && bottom < 24 {
                attributes[bottom * 32 + c] = attr
                bitmap[(bottom * 8 + 3) * 32 + c] = (c == col) ? 0x0F : (c == right ? 0xF0 : 0xFF)
                bitmap[(bottom * 8 + 5) * 32 + c] = (c == col) ? 0x3F : (c == right ? 0xFC : 0xFF)
            }
        }
        for r in (row + 1)..<bottom where r >= 0 && r < 24 {
            if col >= 0 && col < 32 {
                attributes[r * 32 + col] = attr
                for y in (r * 8)..<((r + 1) * 8) { bitmap[y * 32 + col] = 0x28 }
            }
            if right >= 0 && right < 32 {
                attributes[r * 32 + right] = attr
                for y in (r * 8)..<((r + 1) * 8) { bitmap[y * 32 + right] = 0x14 }
            }
        }
        // Corners
        for y in (row * 8 + 2)..<((row + 1) * 8) {
            if y < 192 && col >= 0 && col < 32 { bitmap[y * 32 + col] |= 0x28 }
            if y < 192 && right >= 0 && right < 32 { bitmap[y * 32 + right] |= 0x14 }
        }
        for y in (bottom * 8)..<(bottom * 8 + 6) {
            if y < 192 && col >= 0 && col < 32 { bitmap[y * 32 + col] |= 0x28 }
            if y < 192 && right >= 0 && right < 32 { bitmap[y * 32 + right] |= 0x14 }
        }
    }

    /// The bottom two rows of the title picture: the best three scores and how to start.
    private func drawTitleScores(_ s: RenderSnapshot) {
        clearRectCells(col: 0, row: 22, width: 32, height: 2, attr: 0x47)
        for (i, e) in s.highScores.prefix(3).enumerated() {
            let name = e.name.padding(toLength: 6, withPad: " ", startingAt: 0)
            printText("\(i + 1).\(name)" + String(format: "%6d", e.score), col: i == 1 ? 17 : 1, yPx: (i == 2 ? 23 : 22) * 8, attr: i == 0 ? 0x46 : 0x47)
        }
        printText("F1/SPACE: PLAY", col: 17, yPx: 23 * 8, attr: 0x45)
    }

    private func drawHighScoresScreen(_ s: RenderSnapshot) {
        fillScreen(attr: 0x47) // Black paper, bright white ink
        drawBoxCells(col: 0, row: 0, width: 32, height: 24, attr: 0x45) // Bright cyan frame
        printText("THE WAY OF THE EXPLODING FIST", col: 1, yPx: 12, attr: 0x46)
        printText("GRAND MASTER HIGH SCORES", col: 4, yPx: 26, attr: 0x42)

        for (i, e) in s.highScores.prefix(10).enumerated() {
            let y = 44 + i * 12
            let rowAttr: UInt8 = (i == 0) ? 0x46 : (i < 3 ? 0x45 : 0x47)
            let num = String(format: "%2d.", i + 1)
            let name = e.name.padding(toLength: 6, withPad: " ", startingAt: 0)
            let rank = e.rankTitle.padding(toLength: 8, withPad: " ", startingAt: 0)
            let sc = String(format: "%6d", e.score)
            printText("\(num) \(name)  \(rank)  \(sc)", col: 2, yPx: y, attr: rowAttr)
        }
        printText("PRESS F5 OR SPACE TO EXIT", col: 3, yPx: 174, attr: 0x44)
    }

    private func drawControlsScreen(_ s: RenderSnapshot) {
        fillScreen(attr: 0x47)
        drawBoxCells(col: 0, row: 0, width: 32, height: 24, attr: 0x45)
        printText("COMBAT CONTROLS (F8:\(s.controlScheme.title))", col: 2, yPx: 1 * 8, attr: 0x46)

        let fireName: String
        switch s.padGlyphStyle {
        case .playStation: fireName = "CROSS/SQ"
        case .xbox: fireName = "A / X"
        case .none: fireName = "SPACE/RET"
        }

        // Aligned strictly to 8x8 Spectrum character rows (rows 3..21) so attributes never bleed
        let rows: [(row: Int, text: String, attr: UInt8)] = [
            (3,  "P1:WASD/ARW FIRE:\(fireName)", 0x47),
            (4,  "Q=TURN   P2:IJKL + RSHIFT", 0x45),
            (6,  "---- WITHOUT FIRE HELD ----", 0x46),
            (7,  "FWD / BACK    : WALK / STEP", 0x47),
            (8,  "UP            : VERTICAL JUMP", 0x47),
            (9,  "UP+FWD        : HIGH PUNCH", 0x47),
            (10, "DOWN / DN+FWD : CROUCH / LOW", 0x47),
            (11, "UP+BK / DN+BK : SOMERSAULT", 0x47),
            (12, "HOLD BACK     : BLOCK HIGH/LO", 0x45),
            (14, "----- WITH FIRE HELD ------", 0x46),
            (15, "UP / UP+FWD   : FLY / HI KICK", 0x47),
            (16, "FWD / DN+FWD  : MID / LO KICK", 0x47),
            (17, "DOWN / DN+BK  : FOOT SWEEPS", 0x47),
            (18, "UP+BK / BACK  : RNDHSE / BACK", 0x47),
            (21, "PRESS F6 OR SPACE TO EXIT", 0x44)
        ]
        for item in rows {
            printText(String(item.text.prefix(30)), col: 1, yPx: item.row * 8, attr: item.attr)
        }
    }

    private func drawNameEntryScreen(_ s: RenderSnapshot) {
        fillScreen(attr: 0x47)
        drawBoxCells(col: 1, row: 2, width: 30, height: 20, attr: 0x46)
        printText("NEW MASTER RECORD!", col: 7, yPx: 32, attr: 0x42)
        printText("SCORE: \(s.scores[0])  (\(s.rankTitle))", col: 4, yPx: 54, attr: 0x45)
        printText("ENTER INITIALS (MAX 6):", col: 4, yPx: 82, attr: 0x47)

        let padded = (s.nameEntryBuffer + String(repeating: "_", count: 6)).prefix(6)
        printText("[  \(padded)  ]", col: 10, yPx: 104, attr: 0x46)
        printText("PRESS RETURN TO RECORD", col: 5, yPx: 138, attr: 0x44)
    }

    // MARK: - ULA Screen Rasterization

    private func flushULA(mono: Bool) {
        let pal = ZXSpectrumAssets.paletteRGBA
        pixels.withUnsafeMutableBufferPointer { dst in
            for y in 0..<192 {
                let cellRow = (y >> 3) * 32
                let bmRow = y * 32
                for col in 0..<32 {
                    let attr = attributes[cellRow + col]
                    let brightOffset = (attr & 0x40) != 0 ? 8 : 0
                    let inkColor = pal[brightOffset + Int(attr & 0x07)]
                    let paperColor = pal[brightOffset + Int((attr >> 3) & 0x07)]

                    let ir: UInt8, ig: UInt8, ib: UInt8
                    let pr: UInt8, pg: UInt8, pb: UInt8
                    if mono {
                        let il = UInt8((Int(inkColor.0) * 77 + Int(inkColor.1) * 150 + Int(inkColor.2) * 29) >> 8)
                        let pl = UInt8((Int(paperColor.0) * 77 + Int(paperColor.1) * 150 + Int(paperColor.2) * 29) >> 8)
                        ir = il; ig = il; ib = il
                        pr = pl; pg = pl; pb = pl
                    } else {
                        ir = inkColor.0; ig = inkColor.1; ib = inkColor.2
                        pr = paperColor.0; pg = paperColor.1; pb = paperColor.2
                    }

                    let bits = bitmap[bmRow + col]
                    let rowPxBase = (y * 256 + col * 8) * 4
                    for bit in 0..<8 {
                        let isInk = (bits & UInt8(0x80 >> bit)) != 0
                        let p = rowPxBase + bit * 4
                        dst[p] = isInk ? ir : pr
                        dst[p + 1] = isInk ? ig : pg
                        dst[p + 2] = isInk ? ib : pb
                        dst[p + 3] = 255
                    }
                }
            }
        }
    }
}
