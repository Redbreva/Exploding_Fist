import Foundation

public enum SessionPhase: Equatable, Sendable {
    case titleAttract
    case bowIn
    case fighting
    case pointAward
    case decisionBanner
    case timeBonus
    case boutTransition
    case bullBonus
    case nameEntry
    case paused
}

public enum OverlayPage: Equatable, Sendable {
    case none
    case highScores
    case controls
}

public struct RenderFighterSnapshot: Equatable, Sendable {
    public let index: Int
    public let x: Int
    public let y: Int
    public let prevX: Int
    public let prevY: Int
    public let facing: Facing
    public let move: Int
    public let frame: Int
    public let animReverse: Bool
    public let isAttacking: Bool
    public let hitReaction: Int
}

public struct RenderBullSnapshot: Equatable, Sendable {
    public let active: Bool
    public let x: Int
    public let prevX: Int
    public let y: Int
    public let frame: Int
    public let phase: BullBonusRound.Phase
}

public struct RenderSnapshot: Equatable, Sendable {
    public let phase: SessionPhase
    public let overlay: OverlayPage
    public let isTwoPlayer: Bool
    public let isDemo: Bool
    public let stage: StageID
    public let stageCounter: Int
    public let rankIndex: Int
    public let rankTitle: String
    public let boutInStage: Int
    public let scores: [Int]
    public let highScore: Int
    public let halfPoints: [Int]
    public let timeRemainingSeconds: Int
    public let judgeVisible: Bool
    public let judgeWinnerIndex: Int?
    public let bannerText: String?
    public let subBannerText: String?
    public let activeTuneID: Int
    public let controlScheme: ControlScheme
    public let padGlyphStyle: PadGlyphStyle
    public let displayMode: VisualDisplayMode
    public let classicPalette: ClassicPaletteMode
    public let hiresFXEnabled: Bool
    public let soundEnabled: Bool
    public let musicEnabled: Bool
    public let fighter0: RenderFighterSnapshot
    public let fighter1: RenderFighterSnapshot
    public let bull: RenderBullSnapshot
    public let highScores: [HighScoreEntry]
    public let nameEntryBuffer: String
    public let alpha: Double
    public let elapsedSeconds: Double
}

/// Top-level deterministic 50 Hz PAL coordinator for 1P Career, 2P Versus, Demo Attract,
/// Bull Bonus Round, High Scores, and Overlay Pages.
public final class MatchSession {
    public private(set) var phase: SessionPhase = .titleAttract
    public var overlay: OverlayPage = .none

    public var isTwoPlayer: Bool = false
    public private(set) var isDemo: Bool = true
    public private(set) var stageCounter: Int = 0
    public private(set) var rankIndex: Int = 0
    public private(set) var winsInStage: Int = 0
    public private(set) var twoPlayerBoutIndex: Int = 0

    public private(set) var scores: [Int] = [0, 0]
    public private(set) var scoring = ScoringAndJudgeState()
    public private(set) var fighter0 = FighterState(index: 0, x: FistConstants.startXPlayer0, facing: .right, cpuControlled: true)
    public private(set) var fighter1 = FighterState(index: 1, x: FistConstants.startXPlayer1, facing: .left, cpuControlled: true)
    public private(set) var ai = OpponentAI(seed: 0x53)
    public private(set) var bull = BullBonusRound()

    public let scoreStore: HighScoreStore
    public var padGlyphStyle: PadGlyphStyle = .none

    public private(set) var bannerText: String? = nil
    public private(set) var subBannerText: String? = nil
    public private(set) var tickCount: Int = 0
    public private(set) var frameRandom: UInt8 = 0x53

    public var nameEntryBuffer: String = ""

    private var phaseTimer: Int = 0
    private var pausedFromPhase: SessionPhase = .fighting
    private var pendingPostBonusAction: PostBonusAction = .nextBout
    private var eventQueue: [GameEvent] = []
    private var demoBoutCount: Int = 0

    private enum PostBonusAction {
        case nextBout
        case checkPromotion
        case gameOver
    }

    public init(store: HighScoreStore = HighScoreStore(loadFromDisk: true)) {
        self.scoreStore = store
        startDemoLoop()
    }

    public var stage: StageID {
        StageID(rawValue: stageCounter & 3) ?? .dojoCourtyard
    }

    public var rankTitle: String {
        FistConstants.rankTitle(for: rankIndex)
    }

    public var activeTuneID: Int {
        switch phase {
        case .titleAttract: return 1
        case .nameEntry: return 4
        default: return isTwoPlayer ? 3 : 2
        }
    }

    public var displayMode: VisualDisplayMode {
        get { scoreStore.preferences.displayMode }
        set { scoreStore.preferences.displayMode = newValue; scoreStore.save() }
    }

    public var classicPalette: ClassicPaletteMode {
        get { scoreStore.preferences.classicPalette }
        set { scoreStore.preferences.classicPalette = newValue; scoreStore.save() }
    }

    public var hiresFXEnabled: Bool {
        get { scoreStore.preferences.hiresFXEnabled }
        set { scoreStore.preferences.hiresFXEnabled = newValue; scoreStore.save() }
    }

    public var controlScheme: ControlScheme {
        get { scoreStore.preferences.controlScheme }
        set { scoreStore.preferences.controlScheme = newValue; scoreStore.save() }
    }

    public var soundEnabled: Bool {
        get { scoreStore.preferences.soundEnabled }
        set { scoreStore.preferences.soundEnabled = newValue; scoreStore.save() }
    }

    public var musicEnabled: Bool {
        get { scoreStore.preferences.musicEnabled }
        set { scoreStore.preferences.musicEnabled = newValue; scoreStore.save() }
    }

    // MARK: - Mode Transitions

    public func startDemoLoop() {
        phase = .titleAttract
        overlay = .none
        isDemo = true
        stageCounter = 0
        rankIndex = 0
        winsInStage = 0
        demoBoutCount = 0
        scores = [0, 0]
        bannerText = nil
        subBannerText = nil
        setupDemoBout()
    }

    private func setupDemoBout() {
        scoring.resetForBout()
        fighter0 = FighterState(index: 0, x: FistConstants.startXPlayer0, facing: .right, cpuControlled: true)
        fighter1 = FighterState(index: 1, x: FistConstants.startXPlayer1, facing: .left, cpuControlled: true)
        fighter0.resetForExchange(startX: FistConstants.startXPlayer0, facing: .right, startWithBow: true)
        fighter1.resetForExchange(startX: FistConstants.startXPlayer1, facing: .left, startWithBow: true)
        ai = OpponentAI(seed: frameRandom)
        let lvl0 = Int(ai.nextRandom() & 0x07) + 3
        let lvl1 = Int(ai.nextRandom() & 0x07) + 3
        ai.setupLevel(lvl0, forFighter: 0)
        ai.setupLevel(lvl1, forFighter: 1)
    }

    public func startNewGame() {
        overlay = .none
        isDemo = false
        stageCounter = 0
        rankIndex = 0
        winsInStage = 0
        twoPlayerBoutIndex = 0
        scores = [0, 0]
        ai = OpponentAI(seed: frameRandom)
        bannerText = nil
        subBannerText = nil
        startNextBout()
    }

    public func startBullBonusDirect(atRank rank: Int = 3) {
        overlay = .none
        isDemo = false
        rankIndex = rank
        stageCounter = 3
        fighter0 = FighterState(index: 0, x: FistConstants.startXPlayer0, facing: .right, cpuControlled: false)
        bull.reset(fighter: &fighter0)
        phase = .bullBonus
        bannerText = "BONUS ROUND"
        subBannerText = "STOP THE CHARGING BULL!"
        phaseTimer = 90
    }

    public func debugSelectStage(_ stage: StageID) {
        stageCounter = stage.rawValue
    }

    private func startNextBout() {
        scoring.resetForBout()
        if isTwoPlayer {
            stageCounter = twoPlayerBoutIndex & 3
            fighter0 = FighterState(index: 0, x: FistConstants.startXPlayer0, facing: .right, cpuControlled: false)
            fighter1 = FighterState(index: 1, x: FistConstants.startXPlayer1, facing: .left, cpuControlled: false)
        } else {
            fighter0 = FighterState(index: 0, x: FistConstants.startXPlayer0, facing: .right, cpuControlled: false)
            fighter1 = FighterState(index: 1, x: FistConstants.startXPlayer1, facing: .left, cpuControlled: true)
            let cpuLvl: Int
            if stageCounter >= 0x20 {
                cpuLvl = 7 + Int(ai.nextRandom() & 0x03)
            } else {
                cpuLvl = min(10, rankIndex)
            }
            ai.setupLevel(cpuLvl, forFighter: 1)
        }
        setupExchange()
        eventQueue.append(.boutGong)
    }

    private func setupExchange() {
        fighter0.resetForExchange(startX: FistConstants.startXPlayer0, facing: .right, startWithBow: true)
        fighter1.resetForExchange(startX: FistConstants.startXPlayer1, facing: .left, startWithBow: true)
        phase = .bowIn
        phaseTimer = 72
        bannerText = isTwoPlayer ? "BOUT \(twoPlayerBoutIndex + 1) OF 4" : rankTitle
        subBannerText = stage.title.uppercased()
    }

    // MARK: - Strip / Hotkey Commands (`F1`–`F12`)

    /// Handles BBC strip button `f` (`1...12`). Returns `true` if caller should toggle fullscreen.
    @discardableResult
    public func handleFunctionKey(_ f: Int) -> Bool {
        switch f {
        case 1: // Play / Resume
            if phase == .paused {
                phase = pausedFromPhase
                overlay = .none
            } else if phase == .titleAttract {
                startNewGame()
            } else if overlay != .none {
                overlay = .none
            }
        case 2: // Pause
            if phase != .titleAttract && phase != .nameEntry {
                if phase == .paused {
                    phase = pausedFromPhase
                } else {
                    pausedFromPhase = phase
                    phase = .paused
                }
            }
        case 3: // Sound
            soundEnabled.toggle()
        case 4: // Music
            musicEnabled.toggle()
        case 5: // High Scores
            if phase == .titleAttract || phase == .paused {
                overlay = (overlay == .highScores) ? .none : .highScores
            }
        case 6: // Controls
            overlay = (overlay == .controls) ? .none : .controls
        case 7: // 1P / 2P toggle (title only)
            if phase == .titleAttract {
                isTwoPlayer.toggle()
            }
        case 8: // Control scheme
            let all = ControlScheme.allCases
            let idx = all.firstIndex(of: controlScheme) ?? 0
            controlScheme = all[(idx + 1) % all.count]
        case 9: // Classic ZX Color/B&W toggle OR Hi-Res Atmosphere/Pure toggle
            if displayMode == .nextGen2027 {
                hiresFXEnabled.toggle()
            } else {
                classicPalette = (classicPalette == .spectrumColor) ? .spectrumMono : .spectrumColor
            }
        case 10: // Fullscreen
            return true
        case 11: // Title
            startDemoLoop()
        case 12: // Instant v0.5 Classic 1985 ZX Spectrum <-> v1.0 Hi-Res Remaster toggle
            displayMode = (displayMode == .classic1985) ? .nextGen2027 : .classic1985
        default:
            break
        }
        return false
    }

    public func togglePause() {
        _ = handleFunctionKey(2)
    }

    public func toggleTitleStart() -> Bool {
        if phase == .titleAttract && overlay == .none {
            startNewGame()
            return true
        }
        if overlay != .none {
            overlay = .none
            return true
        }
        if phase == .paused {
            phase = pausedFromPhase
            return true
        }
        return false
    }

    // MARK: - High Score Name Entry

    public func appendNameCharacter(_ ch: Character) {
        guard phase == .nameEntry else { return }
        if nameEntryBuffer.count >= 6 { return }
        let up = String(ch).uppercased()
        if let first = up.first, (first.isLetter || first.isNumber || first == " ") && first.isASCII {
            nameEntryBuffer.append(first)
        }
    }

    public func backspaceNameEntry() {
        guard phase == .nameEntry, !nameEntryBuffer.isEmpty else { return }
        nameEntryBuffer.removeLast()
    }

    public func commitNameEntry() {
        guard phase == .nameEntry else { return }
        _ = scoreStore.insert(name: nameEntryBuffer, score: scores[0], rankTitle: rankTitle)
        startDemoLoop()
    }

    // MARK: - 50 Hz PAL Tick Step

    public func step(p1: FighterControlInput, p2: FighterControlInput) {
        tickCount += 1
        let bit0 = ((frameRandom >> 7) ^ (frameRandom >> 5)) & 1
        frameRandom = (frameRandom &<< 1) | bit0
        if frameRandom == 0 { frameRandom = 0x53 }

        guard overlay == .none && phase != .paused && phase != .nameEntry else { return }

        switch phase {
        case .titleAttract:
            stepBoutTick(p1: .neutral, p2: .neutral)
        case .bowIn:
            stepBowIn()
        case .fighting:
            stepBoutTick(p1: p1, p2: p2)
        case .pointAward, .decisionBanner:
            phaseTimer -= 1
            if phaseTimer <= 0 {
                advanceAfterAward()
            }
        case .timeBonus:
            stepTimeBonus()
        case .boutTransition:
            phaseTimer -= 1
            if phaseTimer <= 0 {
                switch pendingPostBonusAction {
                case .nextBout:
                    startNextBout()
                case .checkPromotion:
                    advanceStageOrBull()
                case .gameOver:
                    finishOnePlayerCareer()
                }
            }
        case .bullBonus:
            if phaseTimer > 0 { phaseTimer -= 1; if phaseTimer == 0 { bannerText = nil; subBannerText = nil } }
            bull.step(fighter: &fighter0, control: p1, scores: &scores, emitEvents: &eventQueue)
            if bull.finished {
                bannerText = bull.awardPoints == 3000 ? "BULL STOPPED! +3000" : (bull.awardPoints == 500 ? "BULL EVADED! +500" : "GORED BY THE BULL")
                subBannerText = nil
                promoteAfterStage()
                pendingPostBonusAction = .nextBout
                phase = .boutTransition
                phaseTimer = 95
            }
        case .nameEntry, .paused:
            break
        }
    }

    private func stepBowIn() {
        // Bow runs automatically; fighters start stance when script completes
        fighter0.startAndStepAnimation(emitEvents: &eventQueue)
        fighter1.startAndStepAnimation(emitEvents: &eventQueue)
        var kd = 0
        fighter0.handleAnimationEnd(boutKnockdown: &kd)
        fighter1.handleAnimationEnd(boutKnockdown: &kd)
        phaseTimer -= 1
        if phaseTimer <= 0 {
            fighter0.move = MoveTable.stance
            fighter0.frame = 0x00
            fighter0.animStarted = 0
            fighter1.move = MoveTable.stance
            fighter1.frame = 0x00
            fighter1.animStarted = 0
            bannerText = nil
            subBannerText = nil
            phase = .fighting
        }
    }

    private func stepBoutTick(p1: FighterControlInput, p2: FighterControlInput) {
        // Check quick about-face key for human fighters
        if !fighter0.cpuControlled && p1.aboutFacePressed && fighter0.move == MoveTable.stance {
            fighter0.facing = fighter0.facing.toggled
        }
        if !fighter1.cpuControlled && p2.aboutFacePressed && fighter1.move == MoveTable.stance {
            fighter1.facing = fighter1.facing.toggled
        }

        // Update Fighter 1 first (exact 6502 order: `$1aa3`), then Fighter 0 (`$1aaa`)
        CombatResolver.evaluateHit(attacker: &fighter1, defender: &fighter0, emitEvents: &eventQueue)
        if fighter1.hitReaction != 0 {
            fighter1.inputMove = fighter1.hitReaction
        } else if fighter1.cpuControlled {
            fighter1.inputMove = ai.chooseInput(for: &fighter1, opponent: fighter0)
        } else {
            fighter1.inputMove = MoveTable.mapControlInput(p2, facing: fighter1.facing)
            fighter1.fixInput(against: fighter0)
        }
        fighter1.updateMoveState(emitEvents: &eventQueue)
        fighter1.startAndStepAnimation(emitEvents: &eventQueue)
        var boutKnockdown = 0
        fighter1.handleAnimationEnd(boutKnockdown: &boutKnockdown) { [weak self] in
            self?.ai.aiCommand[1] = MoveTable.stance
        }

        // Now Fighter 0
        CombatResolver.evaluateHit(attacker: &fighter0, defender: &fighter1, emitEvents: &eventQueue)
        if fighter0.hitReaction != 0 {
            fighter0.inputMove = fighter0.hitReaction
        } else if fighter0.cpuControlled {
            fighter0.inputMove = ai.chooseInput(for: &fighter0, opponent: fighter1)
        } else {
            fighter0.inputMove = MoveTable.mapControlInput(p1, facing: fighter0.facing)
            fighter0.fixInput(against: fighter1)
        }
        fighter0.updateMoveState(emitEvents: &eventQueue)
        fighter0.startAndStepAnimation(emitEvents: &eventQueue)
        fighter0.handleAnimationEnd(boutKnockdown: &boutKnockdown) { [weak self] in
            self?.ai.aiCommand[0] = MoveTable.stance
        }

        if boutKnockdown != 0 {
            handleKnockdown()
            return
        }

        scoring.tickClock(f0: fighter0, f1: fighter1)
        if scoring.timeUp {
            handleTimeUp()
        }
    }

    private func handleKnockdown() {
        let winnerByPoints = scoring.applyExchangeResult(
            f0: fighter0, f1: fighter1,
            isTwoPlayer: isTwoPlayer, isDemo: isDemo,
            scores: &scores
        )

        if isDemo {
            if winnerByPoints != nil {
                demoBoutCount += 1
                if demoBoutCount >= 4 {
                    demoBoutCount = 0
                    stageCounter = 0
                } else {
                    stageCounter = (stageCounter + 1) & 3
                }
                setupDemoBout()
            } else {
                fighter0.resetForExchange(startX: FistConstants.startXPlayer0, facing: .right, startWithBow: false)
                fighter1.resetForExchange(startX: FistConstants.startXPlayer1, facing: .left, startWithBow: false)
            }
            return
        }

        if !isTwoPlayer, let winner = winnerByPoints {
            if winner == 0 {
                bannerText = "BOUT WON!"
                subBannerText = scoring.timeRemainingSeconds > 0 ? "TIME BONUS" : nil
                phase = .timeBonus
                phaseTimer = 4
            } else {
                bannerText = "DEFEATED"
                subBannerText = rankTitle
                pendingPostBonusAction = .gameOver
                phase = .pointAward
                phaseTimer = 75
            }
            return
        }

        // Next exchange after brief pause
        let f0Hit = fighter0.hitReaction != 0
        let f1Hit = fighter1.hitReaction != 0
        if f0Hit != f1Hit {
            let attacker = f1Hit ? fighter0 : fighter1
            bannerText = attacker.hitPointsScored == 2 ? "FULL POINT!" : "HALF POINT!"
        } else {
            bannerText = "CLASH!"
        }
        subBannerText = nil
        pendingPostBonusAction = .nextBout
        phase = .pointAward
        phaseTimer = 45
    }

    private func handleTimeUp() {
        eventQueue.append(.boutGong)
        if isDemo {
            demoBoutCount += 1
            stageCounter = (demoBoutCount >= 4) ? 0 : ((stageCounter + 1) & 3)
            if demoBoutCount >= 4 { demoBoutCount = 0 }
            setupDemoBout()
            return
        }

        if isTwoPlayer {
            twoPlayerBoutIndex += 1
            if twoPlayerBoutIndex < 4 {
                bannerText = "TIME UP!"
                subBannerText = "NEXT STAGE"
                pendingPostBonusAction = .nextBout
                phase = .decisionBanner
                phaseTimer = 90
            } else {
                let win = scores[0] > scores[1] ? 0 : (scores[1] > scores[0] ? 1 : nil)
                scoring.judgeVisible = (win != nil)
                scoring.judgeWinnerIndex = win
                if let w = win {
                    scoreStore.recordTwoPlayerHigh(score: scores[w])
                    bannerText = "PLAYER \(w + 1) WINS!"
                } else {
                    bannerText = "DRAW!"
                }
                subBannerText = "FINAL SCORE \(max(scores[0], scores[1]))"
                pendingPostBonusAction = .gameOver
                phase = .decisionBanner
                phaseTimer = 120
            }
            return
        }

        if let winner = scoring.resolveTimeUpDecision(emitEvents: &eventQueue) {
            if winner == 0 {
                bannerText = "JUDGE DECISION: PLAYER 1"
                subBannerText = nil
                pendingPostBonusAction = .checkPromotion
                phase = .decisionBanner
                phaseTimer = 75
            } else {
                bannerText = "JUDGE DECISION: CPU"
                subBannerText = nil
                pendingPostBonusAction = .gameOver
                phase = .decisionBanner
                phaseTimer = 75
            }
        } else {
            bannerText = "DRAW - FIGHT AGAIN!"
            subBannerText = nil
            pendingPostBonusAction = .nextBout
            phase = .decisionBanner
            phaseTimer = 75
        }
    }

    private func advanceAfterAward() {
        switch pendingPostBonusAction {
        case .nextBout:
            if isTwoPlayer && phase == .decisionBanner {
                startNextBout()
            } else if !isTwoPlayer && !scoring.timeUp && scoring.halfPoints[0] < 4 && scoring.halfPoints[1] < 4 {
                // Start next exchange keeping bout score/clock
                fighter0.resetForExchange(startX: FistConstants.startXPlayer0, facing: .right, startWithBow: false)
                fighter1.resetForExchange(startX: FistConstants.startXPlayer1, facing: .left, startWithBow: false)
                bannerText = nil
                subBannerText = nil
                phase = .fighting
            } else {
                startNextBout()
            }
        case .checkPromotion:
            advanceStageOrBull()
        case .gameOver:
            if isTwoPlayer {
                startDemoLoop()
            } else {
                finishOnePlayerCareer()
            }
        }
    }

    private func stepTimeBonus() {
        phaseTimer -= 1
        if phaseTimer > 0 { return }
        phaseTimer = 4
        if scoring.timeRemainingSeconds > 0 {
            scoring.timeRemainingSeconds -= 1
            scores[0] = (scores[0] + 100) % 1_000_000
            eventQueue.append(.footstep(fighterIndex: 0, x: fighter0.x))
        } else {
            advanceStageOrBull()
        }
    }

    private func advanceStageOrBull() {
        winsInStage += 1
        if winsInStage < 2 {
            bannerText = "1 MORE WIN TO ADVANCE"
            subBannerText = rankTitle
            pendingPostBonusAction = .nextBout
            phase = .boutTransition
            phaseTimer = 70
            return
        }

        winsInStage = 0
        if (stageCounter & 3) == 3 {
            // Charging Bull bonus round after clearing Stage 3 (Great Buddha Temple)!
            fighter0 = FighterState(index: 0, x: FistConstants.startXPlayer0, facing: .right, cpuControlled: false)
            bull.reset(fighter: &fighter0)
            phase = .bullBonus
            bannerText = "BONUS ROUND"
            subBannerText = "STOP THE CHARGING BULL!"
            phaseTimer = 90
            return
        }

        promoteAfterStage()
        pendingPostBonusAction = .nextBout
        phase = .boutTransition
        phaseTimer = 75
    }

    private func promoteAfterStage() {
        if stageCounter >= 10 {
            stageCounter = 0x20 + ((stageCounter + 1) & 3)
            rankIndex = FistConstants.maxDanRank
        } else {
            stageCounter += 1
            rankIndex = min(FistConstants.maxDanRank, rankIndex + 1)
        }
        bannerText = "PROMOTED TO \(rankTitle)!"
        subBannerText = stage.title.uppercased()
    }

    private func finishOnePlayerCareer() {
        if scoreStore.qualifiesForTable(score: scores[0]) {
            nameEntryBuffer = ""
            bannerText = "NEW HIGH SCORE: \(scores[0])"
            subBannerText = "ENTER INITIALS (MAX 6)"
            phase = .nameEntry
        } else {
            startDemoLoop()
        }
    }

    public func drainEvents() -> [GameEvent] {
        defer { eventQueue.removeAll(keepingCapacity: true) }
        return eventQueue
    }

    public func snapshot(alpha: Double) -> RenderSnapshot {
        let hi = isTwoPlayer ? max(scores[0], max(scores[1], scoreStore.highScore2P)) : max(scores[0], scoreStore.highScore1P)
        return RenderSnapshot(
            phase: phase,
            overlay: overlay,
            isTwoPlayer: isTwoPlayer,
            isDemo: isDemo,
            stage: stage,
            stageCounter: stageCounter,
            rankIndex: rankIndex,
            rankTitle: rankTitle,
            boutInStage: winsInStage + 1,
            scores: scores,
            highScore: hi,
            halfPoints: scoring.halfPoints,
            timeRemainingSeconds: scoring.timeRemainingSeconds,
            judgeVisible: scoring.judgeVisible,
            judgeWinnerIndex: scoring.judgeWinnerIndex,
            bannerText: bannerText,
            subBannerText: subBannerText,
            activeTuneID: activeTuneID,
            controlScheme: controlScheme,
            padGlyphStyle: padGlyphStyle,
            displayMode: displayMode,
            classicPalette: classicPalette,
            hiresFXEnabled: hiresFXEnabled,
            soundEnabled: soundEnabled,
            musicEnabled: musicEnabled,
            fighter0: RenderFighterSnapshot(
                index: 0, x: fighter0.x, y: fighter0.y, prevX: fighter0.prevX, prevY: fighter0.prevY,
                facing: fighter0.facing, move: fighter0.move, frame: fighter0.frame,
                animReverse: fighter0.animReverse, isAttacking: MoveTable.isAttackMove(fighter0.move),
                hitReaction: fighter0.hitReaction
            ),
            fighter1: RenderFighterSnapshot(
                index: 1, x: fighter1.x, y: fighter1.y, prevX: fighter1.prevX, prevY: fighter1.prevY,
                facing: fighter1.facing, move: fighter1.move, frame: fighter1.frame,
                animReverse: fighter1.animReverse, isAttacking: MoveTable.isAttackMove(fighter1.move),
                hitReaction: fighter1.hitReaction
            ),
            bull: RenderBullSnapshot(
                active: phase == .bullBonus, x: bull.bullX, prevX: bull.prevBullX, y: bull.bullY,
                frame: bull.bullFrame, phase: bull.phase
            ),
            highScores: scoreStore.entries,
            nameEntryBuffer: nameEntryBuffer,
            alpha: alpha,
            elapsedSeconds: Double(tickCount) * FistConstants.palTickDuration
        )
    }
}
