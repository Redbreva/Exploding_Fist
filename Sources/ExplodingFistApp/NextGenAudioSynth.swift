import Darwin
import ExplodingFistCore
import Foundation

/// Cinema-grade stereo orchestral & spatial Foley synthesizer for Hi-Res (`v1.0`) mode.
/// Driven lock-free on the CoreAudio render thread using the exact same `MusicScoreData`
/// patterns and `GameEvent` stream as `ClassicAudioSynth`.
final class NextGenAudioSynth {
    private enum Constants {
        static let maxFoleyVoices = 20
        static let eventQueueCapacity = 128
        static let twoPi: Float = .pi * 2.0
    }

    private enum FoleyKind {
        case swish
        case hit
        case block
        case floorThud
        case kiai
        case footstep
        case gong
        case judgeChime
        case bullHoof
        case bullCrash
        case bullStop
    }

    private struct FoleyVoice {
        var active = false
        var kind: FoleyKind = .swish
        var age: Float = 0
        var duration: Float = 0.2
        var pan: Float = 0
        var gain: Float = 0.5
        var baseFreq: Float = 200
        var endFreq: Float = 80
        var phase0: Float = 0
        var phase1: Float = 0
        var phase2: Float = 0
        var phase3: Float = 0
        var phase4: Float = 0
        var bpState0: Float = 0
        var bpState1: Float = 0
        var lpState: Float = 0
        var weight: Float = 1.0
    }

    private struct MusicVoiceState {
        var events: [MusicScoreData.TuneEvent] = []
        var eventIndex: Int = 0
        var ticksRemaining: Int = 0
        var activeFreq: Float = 0
        var phase: Float = 0
        var phase2: Float = 0
        var vibratoPhase: Float = 0
        var envAge: Float = 0
        var noteGain: Float = 0
        var instrument: Int = 0
        var pan: Float = 0
        var taikoAge: Float = 10
        var taikoPhase: Float = 0
    }

    private let sampleRate: Float
    private let invSampleRate: Float
    private let samplesPerPALFrame: Float

    private var stateLock = os_unfair_lock()
    private var soundEnabled = true
    private var musicEnabled = true
    private var silenced = false
    private var requestedTuneID = 1
    private var stageIndex = 0

    // Fixed-size ring buffer for GameEvent -> audio thread handoff (no audio-thread allocations).
    private var eventRing: [GameEvent?] = Array(repeating: nil, count: Constants.eventQueueCapacity)
    private var ringRead = 0
    private var ringWrite = 0

    // Audio-thread owned synthesis state
    private var currentTuneID = 0
    private var currentSpec: MusicScoreData.TuneSpec?
    private var frameAccumulator: Float = 0
    private var tickAccumulator: Int = 0
    private var musicVoices: [MusicVoiceState] = [
        MusicVoiceState(), MusicVoiceState(), MusicVoiceState()
    ]
    private var foleyVoices: [FoleyVoice] = Array(repeating: FoleyVoice(), count: Constants.maxFoleyVoices)
    private var rngState: UInt32 = 0x5A17_9C3B

    // Subtle spatial ambience filter states
    private var ambNoiseLP0: Float = 0
    private var ambNoiseLP1: Float = 0
    private var ambLfoPhase: Float = 0

    // Preallocated stereo early-reflection / hall tail delay lines
    private var delayBufL0: [Float]
    private var delayBufL1: [Float]
    private var delayBufR0: [Float]
    private var delayBufR1: [Float]
    private var delayIdxL0 = 0
    private var delayIdxL1 = 0
    private var delayIdxR0 = 0
    private var delayIdxR1 = 0
    private var revLP_L: Float = 0
    private var revLP_R: Float = 0

    init(sampleRate: Float) {
        self.sampleRate = sampleRate
        self.invSampleRate = 1.0 / sampleRate
        self.samplesPerPALFrame = sampleRate / 50.0

        self.delayBufL0 = Array(repeating: 0, count: max(64, Int(sampleRate * 0.023)))
        self.delayBufL1 = Array(repeating: 0, count: max(64, Int(sampleRate * 0.041)))
        self.delayBufR0 = Array(repeating: 0, count: max(64, Int(sampleRate * 0.029)))
        self.delayBufR1 = Array(repeating: 0, count: max(64, Int(sampleRate * 0.047)))

        musicVoices[0].pan = -0.18
        musicVoices[1].pan = 0.24
        musicVoices[2].pan = 0.0
    }

    func setOptions(sound: Bool, music: Bool, silenced: Bool, stageIndex: Int) {
        os_unfair_lock_lock(&stateLock)
        self.soundEnabled = sound
        self.musicEnabled = music
        self.silenced = silenced
        self.stageIndex = stageIndex
        os_unfair_lock_unlock(&stateLock)
    }

    func setTune(_ tuneID: Int) {
        os_unfair_lock_lock(&stateLock)
        self.requestedTuneID = tuneID
        os_unfair_lock_unlock(&stateLock)
    }

    func trigger(_ event: GameEvent) {
        os_unfair_lock_lock(&stateLock)
        let nextWrite = (ringWrite + 1) % Constants.eventQueueCapacity
        if nextWrite != ringRead {
            eventRing[ringWrite] = event
            ringWrite = nextWrite
        }
        os_unfair_lock_unlock(&stateLock)
    }

    func renderFrames(frameCount: Int, left: UnsafeMutablePointer<Float>, right: UnsafeMutablePointer<Float>) {
        var sEnabled = false
        var mEnabled = false
        var isSilenced = true
        var reqTune = 1
        var stage = 0

        os_unfair_lock_lock(&stateLock)
        sEnabled = soundEnabled
        mEnabled = musicEnabled
        isSilenced = silenced
        reqTune = requestedTuneID
        stage = stageIndex

        while ringRead != ringWrite {
            if let ev = eventRing[ringRead] {
                eventRing[ringRead] = nil
                if sEnabled && !isSilenced {
                    spawnFoley(for: ev)
                }
            }
            ringRead = (ringRead + 1) % Constants.eventQueueCapacity
        }
        os_unfair_lock_unlock(&stateLock)

        if reqTune != currentTuneID {
            loadTune(id: reqTune)
        }

        if isSilenced {
            for i in 0..<frameCount {
                left[i] = 0
                right[i] = 0
            }
            return
        }

        let playMusic = mEnabled && currentSpec != nil

        for i in 0..<frameCount {
            var dryL: Float = 0
            var dryR: Float = 0

            // 1. Step 50 Hz PAL music sequencer
            if playMusic {
                frameAccumulator += 1.0
                if frameAccumulator >= samplesPerPALFrame {
                    frameAccumulator -= samplesPerPALFrame
                    stepPALMusicTick()
                }
                let (mL, mR) = sampleMusic()
                dryL += mL
                dryR += mR
            }

            // 2. Spatial Foley voices
            if sEnabled {
                let (fL, fR) = sampleFoley()
                dryL += fL
                dryR += fR

                // Subtle acoustic outdoor/dojo air bed
                let (aL, aR) = sampleStageAmbience(stage: stage)
                dryL += aL
                dryR += aR
            }

            // 3. Stereo hall early-reflections / subtle room tail
            let (wetL, wetR) = processHallReverb(inL: dryL, inR: dryR)
            let outL = tanhf((dryL * 0.86 + wetL * 0.24))
            let outR = tanhf((dryR * 0.86 + wetR * 0.24))
            left[i] = outL
            right[i] = outR
        }
    }

    // MARK: - Music Sequencer (MusicScoreData)

    private func loadTune(id: Int) {
        currentTuneID = id
        let spec = MusicScoreData.tune(forID: id)
        currentSpec = spec
        frameAccumulator = 0
        tickAccumulator = 0
        for v in 0..<3 {
            musicVoices[v].events = v < spec.voices.count ? spec.voices[v] : []
            musicVoices[v].eventIndex = 0
            musicVoices[v].ticksRemaining = 0
            musicVoices[v].activeFreq = 0
            musicVoices[v].envAge = 0
            musicVoices[v].noteGain = 0
            musicVoices[v].taikoAge = 10
        }
    }

    private func stepPALMusicTick() {
        guard let spec = currentSpec else { return }
        tickAccumulator += 1
        if tickAccumulator < spec.framesPerTick { return }
        tickAccumulator = 0

        for v in 0..<3 {
            if musicVoices[v].events.isEmpty { continue }
            if musicVoices[v].ticksRemaining > 0 {
                musicVoices[v].ticksRemaining -= 1
            }
            if musicVoices[v].ticksRemaining <= 0 {
                if musicVoices[v].eventIndex >= musicVoices[v].events.count {
                    if spec.loops {
                        musicVoices[v].eventIndex = 0
                    } else {
                        musicVoices[v].noteGain = 0
                        musicVoices[v].activeFreq = 0
                        continue
                    }
                }
                let ev = musicVoices[v].events[musicVoices[v].eventIndex]
                musicVoices[v].eventIndex += 1
                musicVoices[v].ticksRemaining = max(1, ev.durationTicks)
                musicVoices[v].instrument = ev.instrument

                if let hz = ev.midiFrequencyHz {
                    let f = Float(hz)
                    let isNewAttack = !ev.legatohold || abs(f - musicVoices[v].activeFreq) > 0.5
                    musicVoices[v].activeFreq = f
                    if isNewAttack {
                        musicVoices[v].envAge = 0
                        musicVoices[v].noteGain = 1.0
                        if v == 2 && (ev.instrument == 1 || ev.durationTicks >= 12) {
                            musicVoices[v].taikoAge = 0
                            musicVoices[v].taikoPhase = 0
                        }
                    }
                } else {
                    musicVoices[v].activeFreq = 0
                    musicVoices[v].noteGain = 0
                }
            }
        }
    }

    private func sampleMusic() -> (Float, Float) {
        var sumL: Float = 0
        var sumR: Float = 0

        for v in 0..<3 {
            let freq = musicVoices[v].activeFreq
            let voice = musicVoices[v]
            if freq <= 15 || voice.noteGain <= 0.0005 { continue }

            musicVoices[v].envAge += invSampleRate
            let t = musicVoices[v].envAge

            var sample: Float = 0
            switch v {
            case 0:
                // Expressive Bamboo Flute (Dizi) / Plucked Guzheng lead depending on instrument
                musicVoices[v].vibratoPhase += Constants.twoPi * 5.2 * invSampleRate
                if musicVoices[v].vibratoPhase > Constants.twoPi { musicVoices[v].vibratoPhase -= Constants.twoPi }
                let vibDepth: Float = t > 0.08 ? 0.0042 * min(1.0, (t - 0.08) * 5.0) : 0
                let f = freq * (1.0 + vibDepth * sinf(musicVoices[v].vibratoPhase))

                musicVoices[v].phase += Constants.twoPi * f * invSampleRate
                if musicVoices[v].phase > Constants.twoPi { musicVoices[v].phase -= Constants.twoPi }
                let p = musicVoices[v].phase

                if voice.instrument == 1 || voice.instrument == 3 {
                    // Bright plucked guzheng/shamisen accent
                    let env = min(1.0, t / 0.004) * expf(-t * 4.8)
                    let brightness = expf(-t * 9.0)
                    let raw = sinf(p) + 0.55 * brightness * sinf(p * 2.0) + 0.28 * brightness * sinf(p * 3.0)
                    sample = raw * env * 0.145
                } else {
                    // Warm bamboo flute / bowed erhu singing lead
                    let atk = min(1.0, t / 0.028)
                    let rel = expf(-t * 1.45)
                    let breath = (nextNoise() * 0.035) * expf(-t * 14.0)
                    let body = sinf(p) + 0.30 * sinf(p * 2.0) + 0.14 * sinf(p * 3.0) + 0.06 * sinf(p * 4.0)
                    sample = (body * 0.75 + breath) * atk * rel * 0.155
                }

            case 1:
                // Counter-melody Koto / Guzheng string ensemble
                musicVoices[v].phase += Constants.twoPi * freq * invSampleRate
                if musicVoices[v].phase > Constants.twoPi { musicVoices[v].phase -= Constants.twoPi }
                let p = musicVoices[v].phase
                let atk = min(1.0, t / 0.006)
                let decayRate: Float = (voice.instrument == 2) ? 2.4 : 4.2
                let env = atk * expf(-t * decayRate)
                let harmDamp = expf(-t * 7.5)
                let raw = sinf(p) + 0.44 * harmDamp * sinf(p * 2.0) + 0.22 * harmDamp * sinf(p * 3.0) + 0.09 * harmDamp * sinf(p * 4.0)
                sample = raw * env * 0.125

            default:
                // Deep Low Strings + Sub + Soft Taiko beat
                musicVoices[v].phase += Constants.twoPi * freq * invSampleRate
                if musicVoices[v].phase > Constants.twoPi { musicVoices[v].phase -= Constants.twoPi }
                musicVoices[v].phase2 += Constants.twoPi * (freq * 0.5) * invSampleRate
                if musicVoices[v].phase2 > Constants.twoPi { musicVoices[v].phase2 -= Constants.twoPi }

                let p = musicVoices[v].phase
                let pSub = musicVoices[v].phase2
                let atk = min(1.0, t / 0.014)
                let env = atk * expf(-t * 2.3)
                var raw = (sinf(p) + 0.36 * sinf(p * 2.0) + 0.14 * sinf(p * 3.0)) * env * 0.13
                if freq > 95 {
                    raw += sinf(pSub) * env * 0.055
                }

                // Taiko accent thump
                if voice.taikoAge < 0.24 {
                    musicVoices[v].taikoAge += invSampleRate
                    let tt = musicVoices[v].taikoAge
                    let taikoFreq = 48.0 + 62.0 * expf(-tt * 34.0)
                    musicVoices[v].taikoPhase += Constants.twoPi * taikoFreq * invSampleRate
                    if musicVoices[v].taikoPhase > Constants.twoPi { musicVoices[v].taikoPhase -= Constants.twoPi }
                    raw += sinf(musicVoices[v].taikoPhase) * expf(-tt * 15.0) * 0.11
                }
                sample = raw
            }

            let (gL, gR) = panGains(voice.pan)
            sumL += sample * gL
            sumR += sample * gR
        }

        return (sumL, sumR)
    }

    // MARK: - Spatial Foley Triggers & Rendering

    private func panFromX(_ x: Int) -> Float {
        let norm = (Float(x) - 80.0) / 80.0
        return max(-0.78, min(0.78, norm))
    }

    private func allocVoice() -> Int {
        for i in 0..<Constants.maxFoleyVoices where !foleyVoices[i].active {
            return i
        }
        // Steal oldest voice
        var oldest = 0
        var maxAge: Float = -1
        for i in 0..<Constants.maxFoleyVoices {
            if foleyVoices[i].age > maxAge {
                maxAge = foleyVoices[i].age
                oldest = i
            }
        }
        return oldest
    }

    private func spawnFoley(for event: GameEvent) {
        let idx = allocVoice()
        var v = FoleyVoice()
        v.active = true
        v.age = 0

        switch event {
        case let .attackSwish(fighterIdx, move, x):
            v.kind = .swish
            v.pan = panFromX(x)
            let isKick = move >= 0x09 && move <= 0x10
            v.duration = isKick ? 0.20 : 0.14
            v.baseFreq = isKick ? 560 : 780
            v.endFreq = isKick ? 210 : 310
            v.gain = (fighterIdx == 0 ? 0.34 : 0.30)

        case let .strikeLanded(_, move, isFullPoint, _, _, x):
            v.kind = .hit
            v.pan = panFromX(x)
            v.duration = isFullPoint ? 0.42 : 0.28
            v.baseFreq = isFullPoint ? 155 : 175
            v.endFreq = isFullPoint ? 34 : 44
            v.weight = isFullPoint ? 1.35 : (move >= 0x0A ? 1.15 : 0.95)
            v.gain = isFullPoint ? 0.62 : 0.48

        case let .blocked(_, x):
            v.kind = .block
            v.pan = panFromX(x)
            v.duration = 0.14
            v.baseFreq = 760
            v.endFreq = 1240
            v.gain = 0.40

        case let .floorImpact(_, x):
            v.kind = .floorThud
            v.pan = panFromX(x)
            v.duration = 0.26
            v.baseFreq = 98
            v.endFreq = 30
            v.gain = 0.48

        case let .kiaiShout(fighterIdx, x):
            v.kind = .kiai
            v.pan = panFromX(x)
            v.duration = 0.30
            v.baseFreq = fighterIdx == 0 ? 186 : 214
            v.endFreq = fighterIdx == 0 ? 136 : 158
            v.gain = 0.36

        case let .footstep(_, x):
            v.kind = .footstep
            v.pan = panFromX(x)
            v.duration = 0.065
            v.baseFreq = 145
            v.endFreq = 65
            v.gain = 0.16

        case .boutGong:
            v.kind = .gong
            v.pan = 0
            v.duration = 2.45
            v.baseFreq = 132
            v.gain = 0.46

        case let .judgeCall(winnerIndex, isDraw):
            v.kind = .judgeChime
            v.pan = 0
            v.duration = 0.85
            if isDraw || winnerIndex == nil {
                v.baseFreq = 880
                v.endFreq = 660
            } else {
                v.baseFreq = winnerIndex == 0 ? 1046.5 : 987.77
                v.endFreq = winnerIndex == 0 ? 1318.5 : 1174.66
            }
            v.gain = 0.34

        case let .bullStep(x):
            v.kind = .bullHoof
            v.pan = panFromX(x)
            v.duration = 0.12
            v.baseFreq = 88
            v.endFreq = 32
            v.gain = 0.32

        case let .bullHitPlayer(x):
            v.kind = .bullCrash
            v.pan = panFromX(x)
            v.duration = 0.46
            v.baseFreq = 122
            v.endFreq = 28
            v.gain = 0.60

        case let .bullStopped(x):
            v.kind = .bullStop
            v.pan = panFromX(x)
            v.duration = 0.90
            v.baseFreq = 115
            v.endFreq = 46
            v.gain = 0.52

        case .controllerRumble:
            return
        }

        foleyVoices[idx] = v
    }

    private func sampleFoley() -> (Float, Float) {
        var sumL: Float = 0
        var sumR: Float = 0

        for i in 0..<Constants.maxFoleyVoices where foleyVoices[i].active {
            var v = foleyVoices[i]
            v.age += invSampleRate
            if v.age >= v.duration {
                foleyVoices[i].active = false
                continue
            }

            let t = v.age
            let progress = t / v.duration
            var sL: Float = 0
            var sR: Float = 0

            switch v.kind {
            case .swish:
                let env = sinf(.pi * progress) * expf(-progress * 1.4)
                let cutoff = v.baseFreq + (v.endFreq - v.baseFreq) * progress
                let alpha = min(0.95, Constants.twoPi * cutoff * invSampleRate)
                let noise = nextNoise()
                v.lpState += alpha * (noise - v.lpState)
                let hp = noise - v.lpState
                v.bpState0 += (alpha * 0.8) * (hp - v.bpState0)
                let mono = (v.bpState0 * 1.6) * env * v.gain
                let (gL, gR) = panGains(v.pan)
                sL = mono * gL
                sR = mono * gR

            case .hit:
                // Low chest/body punch drop + crisp cloth/leather transient snap
                let f = v.endFreq + (v.baseFreq - v.endFreq) * expf(-t * 32.0)
                v.phase0 += Constants.twoPi * f * invSampleRate
                let bodyEnv = expf(-t * 14.0)
                let body = sinf(v.phase0) * bodyEnv * 0.78 * v.weight
                let noise = nextNoise()
                v.lpState += 0.34 * (noise - v.lpState)
                let snap = (noise * 0.45 + v.lpState * 0.55) * expf(-t * 38.0) * 0.75
                let mono = (body + snap) * v.gain
                let (gL, gR) = panGains(v.pan)
                sL = mono * gL
                sR = mono * gR

            case .block:
                // Double forearm wooden clack
                v.phase0 += Constants.twoPi * v.baseFreq * invSampleRate
                v.phase1 += Constants.twoPi * v.endFreq * invSampleRate
                let env = expf(-t * 36.0)
                let clack = (sinf(v.phase0) * 0.65 + sinf(v.phase1) * 0.45 + nextNoise() * 0.35) * env
                let mono = clack * v.gain
                let (gL, gR) = panGains(v.pan)
                sL = mono * gL
                sR = mono * gR

            case .floorThud:
                let f = v.endFreq + (v.baseFreq - v.endFreq) * expf(-t * 26.0)
                v.phase0 += Constants.twoPi * f * invSampleRate
                let noise = nextNoise()
                v.lpState += 0.14 * (noise - v.lpState)
                let thump = sinf(v.phase0) * expf(-t * 13.0) * 0.85 + v.lpState * expf(-t * 22.0) * 0.55
                let mono = thump * v.gain
                let (gL, gR) = panGains(v.pan)
                sL = mono * gL
                sR = mono * gR

            case .kiai:
                // Vocal Kiai: pitched glottal sawtooth shaped through 2 vocal formants + breath
                let f = v.endFreq + (v.baseFreq - v.endFreq) * expf(-t * 6.5)
                v.phase0 += f * invSampleRate
                if v.phase0 >= 1.0 { v.phase0 -= 1.0 }
                let glottal = (v.phase0 * 2.0 - 1.0) * 0.65 + nextNoise() * 0.35

                // Resonant formant approximations (sinusoidal sweep harmonics + filtered noise)
                v.phase1 += Constants.twoPi * 690.0 * invSampleRate
                v.phase2 += Constants.twoPi * 1240.0 * invSampleRate
                v.lpState += 0.18 * (glottal - v.lpState)
                let atk = min(1.0, t / 0.015)
                let rel = expf(-t * 6.0)
                let formant = (v.lpState * 0.55 + sinf(v.phase1) * 0.24 * v.lpState + sinf(v.phase2) * 0.16 * v.lpState)
                let mono = formant * atk * rel * v.gain * 1.45
                let (gL, gR) = panGains(v.pan)
                sL = mono * gL
                sR = mono * gR

            case .footstep:
                let f = v.endFreq + (v.baseFreq - v.endFreq) * expf(-t * 48.0)
                v.phase0 += Constants.twoPi * f * invSampleRate
                let noise = nextNoise()
                v.lpState += 0.22 * (noise - v.lpState)
                let tap = (sinf(v.phase0) * 0.6 + v.lpState * 0.5) * expf(-t * 46.0)
                let mono = tap * v.gain
                let (gL, gR) = panGains(v.pan)
                sL = mono * gL
                sR = mono * gR

            case .gong:
                // Multi-partial bronze temple gong with stereo shimmer beating
                let f0 = v.baseFreq
                v.phase0 += Constants.twoPi * f0 * invSampleRate
                v.phase1 += Constants.twoPi * (f0 * 1.49) * invSampleRate
                v.phase2 += Constants.twoPi * (f0 * 2.13) * invSampleRate
                v.phase3 += Constants.twoPi * (f0 * 2.86) * invSampleRate
                v.phase4 += Constants.twoPi * (f0 * 3.74 + 1.1) * invSampleRate

                let bloom = min(1.0, t / 0.022)
                let lowTail = expf(-t * 0.85)
                let midTail = expf(-t * 1.45)
                let highTail = expf(-t * 2.7)

                let pL = sinf(v.phase0) * lowTail * 0.52
                    + sinf(v.phase1) * midTail * 0.34
                    + sinf(v.phase2) * midTail * 0.24
                    + sinf(v.phase3) * highTail * 0.18
                    + sinf(v.phase4) * highTail * 0.12
                let pR = sinf(v.phase0 + 0.15) * lowTail * 0.52
                    + sinf(v.phase1 - 0.20) * midTail * 0.34
                    + sinf(v.phase2 + 0.35) * midTail * 0.24
                    + sinf(v.phase3 - 0.18) * highTail * 0.18
                    + sinf(v.phase4 + 0.9) * highTail * 0.12
                let strikeBurst = nextNoise() * expf(-t * 45.0) * 0.18
                sL = (pL * bloom + strikeBurst) * v.gain
                sR = (pR * bloom + strikeBurst) * v.gain

            case .judgeChime:
                // Wooden hyoshigi clapper + bell chime interval
                v.phase0 += Constants.twoPi * v.baseFreq * invSampleRate
                v.phase1 += Constants.twoPi * v.endFreq * invSampleRate
                v.phase2 += Constants.twoPi * 1580.0 * invSampleRate
                let clapper = sinf(v.phase2) * expf(-t * 42.0) * 0.28
                let chime1 = sinf(v.phase0) * expf(-t * 4.5) * 0.45
                let chime2 = t > 0.11 ? sinf(v.phase1) * expf(-(t - 0.11) * 3.6) * 0.48 : 0
                let mono = (clapper + chime1 + chime2) * v.gain
                sL = mono * 0.72
                sR = mono * 0.72

            case .bullHoof:
                let f = v.endFreq + (v.baseFreq - v.endFreq) * expf(-t * 36.0)
                v.phase0 += Constants.twoPi * f * invSampleRate
                let noise = nextNoise()
                v.lpState += 0.20 * (noise - v.lpState)
                let mono = (sinf(v.phase0) * 0.82 + v.lpState * 0.42) * expf(-t * 22.0) * v.gain
                let (gL, gR) = panGains(v.pan)
                sL = mono * gL
                sR = mono * gR

            case .bullCrash:
                let f = v.endFreq + (v.baseFreq - v.endFreq) * expf(-t * 20.0)
                v.phase0 += Constants.twoPi * f * invSampleRate
                let noise = nextNoise()
                v.lpState += 0.28 * (noise - v.lpState)
                let mono = (sinf(v.phase0) * 0.90 + v.lpState * 0.65) * expf(-t * 8.5) * v.gain
                let (gL, gR) = panGains(v.pan)
                sL = mono * gL
                sR = mono * gR

            case .bullStop:
                let f = v.endFreq + (v.baseFreq - v.endFreq) * expf(-t * 22.0)
                v.phase0 += Constants.twoPi * f * invSampleRate
                v.phase1 += Constants.twoPi * 784.0 * invSampleRate
                let taiko = sinf(v.phase0) * expf(-t * 9.5) * 0.72
                let chime = sinf(v.phase1) * expf(-t * 2.8) * 0.35
                let mono = (taiko + chime) * v.gain
                let (gL, gR) = panGains(v.pan)
                sL = mono * gL
                sR = mono * gR
            }

            foleyVoices[i] = v
            sumL += sL
            sumR += sR
        }

        return (sumL, sumR)
    }

    private func sampleStageAmbience(stage: Int) -> (Float, Float) {
        ambLfoPhase += Constants.twoPi * 0.14 * invSampleRate
        if ambLfoPhase > Constants.twoPi { ambLfoPhase -= Constants.twoPi }
        let mod = 0.65 + 0.35 * sinf(ambLfoPhase)

        let n0 = nextNoise()
        let n1 = nextNoise()
        // Outdoor stages have gentle warm breeze; indoor dojo is quieter
        let cutoff: Float = (stage == 0) ? 0.015 : 0.030
        let level: Float = (stage == 0) ? 0.008 : 0.014
        ambNoiseLP0 += cutoff * (n0 - ambNoiseLP0)
        ambNoiseLP1 += cutoff * (n1 - ambNoiseLP1)
        return (ambNoiseLP0 * level * mod, ambNoiseLP1 * level * mod)
    }

    // MARK: - Stereo Hall Reverb & Helpers

    private func processHallReverb(inL: Float, inR: Float) -> (Float, Float) {
        let tapL0 = delayBufL0[delayIdxL0]
        let tapL1 = delayBufL1[delayIdxL1]
        let tapR0 = delayBufR0[delayIdxR0]
        let tapR1 = delayBufR1[delayIdxR1]

        let fbL = revLP_L * 0.34
        let fbR = revLP_R * 0.34

        delayBufL0[delayIdxL0] = inL + fbR * 0.55
        delayBufL1[delayIdxL1] = inL * 0.75 + tapR0 * 0.42
        delayBufR0[delayIdxR0] = inR + fbL * 0.55
        delayBufR1[delayIdxR1] = inR * 0.75 + tapL0 * 0.42

        delayIdxL0 = (delayIdxL0 + 1) % delayBufL0.count
        delayIdxL1 = (delayIdxL1 + 1) % delayBufL1.count
        delayIdxR0 = (delayIdxR0 + 1) % delayBufR0.count
        delayIdxR1 = (delayIdxR1 + 1) % delayBufR1.count

        let mixL = (tapL0 + tapL1) * 0.5
        let mixR = (tapR0 + tapR1) * 0.5
        revLP_L += 0.25 * (mixL - revLP_L)
        revLP_R += 0.25 * (mixR - revLP_R)
        return (revLP_L, revLP_R)
    }

    @inline(__always)
    private func panGains(_ pan: Float) -> (Float, Float) {
        let theta = (pan + 1.0) * 0.25 * .pi
        return (cosf(theta), sinf(theta))
    }

    @inline(__always)
    private func nextNoise() -> Float {
        var x = rngState
        x ^= x << 13
        x ^= x >> 17
        x ^= x << 5
        rngState = x
        return Float(Int32(bitPattern: x)) * (1.0 / 2147483648.0)
    }
}
