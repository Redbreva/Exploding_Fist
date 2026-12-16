import ExplodingFistCore
import Foundation

/// 3-voice SID-inspired synthesizer playing Neil Brennan's *Dance of the Yao People* (Tunes 1–4)
/// plus authentic 1985 digitized/synthesized martial-arts sound effects.
final class ClassicAudioSynth {
    private let sampleRate: Float
    private var lock = os_unfair_lock_s()

    private var soundEnabled = true
    private var musicEnabled = true
    private var silenced = false

    // Music sequencer state (50 Hz PAL tick driver)
    private var currentTuneID = 1
    private var tuneSpec = MusicScoreData.tune(forID: 1)
    private var palFrameAccumulator: Float = 0
    private var tempoCounter = 0
    private var finishedOneShot = false

    private struct VoiceState {
        var eventIndex: Int = 0
        var ticksRemaining: Int = 0
        var phase: Float = 0
        var freqHz: Float = 0
        var envLevel: Float = 0
        var gateOpen: Bool = false
        var instrument: Int = 0
        var lfoPhase: Float = 0
    }

    private var voices: [VoiceState] = [VoiceState(), VoiceState(), VoiceState()]

    // Active SFX voices
    private struct SFXVoice {
        enum Kind {
            case swish
            case heavyHit
            case knockdown
            case floorThud
            case kiai
            case gong
            case chime
            case bullHoof
            case bullStop
        }
        var kind: Kind
        var elapsed: Float = 0
        var duration: Float
        var pan: Float
        var phaseA: Float = 0
        var phaseB: Float = 0
    }

    private var activeSFX: [SFXVoice] = []
    private var lfsr: UInt32 = 0xACE1

    init(sampleRate: Float) {
        self.sampleRate = sampleRate
        reloadTune(1)
    }

    func setOptions(sound: Bool, music: Bool, silenced: Bool) {
        os_unfair_lock_lock(&lock)
        soundEnabled = sound
        musicEnabled = music
        self.silenced = silenced
        os_unfair_lock_unlock(&lock)
    }

    func setTune(_ tuneID: Int) {
        os_unfair_lock_lock(&lock)
        if tuneID != currentTuneID {
            reloadTune(tuneID)
        }
        os_unfair_lock_unlock(&lock)
    }

    private func reloadTune(_ id: Int) {
        currentTuneID = id
        tuneSpec = MusicScoreData.tune(forID: id)
        tempoCounter = tuneSpec.framesPerTick
        finishedOneShot = false
        for i in 0..<3 {
            voices[i] = VoiceState()
            loadNextNote(voice: i)
        }
    }

    private func loadNextNote(voice v: Int) {
        guard v < tuneSpec.voices.count else { return }
        let list = tuneSpec.voices[v]
        guard !list.isEmpty else {
            voices[v].freqHz = 0
            voices[v].gateOpen = false
            return
        }
        if voices[v].eventIndex >= list.count {
            if tuneSpec.loops {
                voices[v].eventIndex = 0
            } else {
                voices[v].freqHz = 0
                voices[v].gateOpen = false
                finishedOneShot = true
                return
            }
        }
        let ev = list[voices[v].eventIndex]
        voices[v].eventIndex += 1
        voices[v].ticksRemaining = max(1, ev.durationTicks)
        voices[v].instrument = ev.instrument
        if let hz = ev.midiFrequencyHz {
            voices[v].freqHz = Float(hz)
            voices[v].gateOpen = true
            voices[v].envLevel = ev.legatohold ? max(voices[v].envLevel, 0.75) : 1.0
        } else {
            voices[v].gateOpen = false
        }
    }

    func trigger(_ event: GameEvent) {
        os_unfair_lock_lock(&lock)
        defer { os_unfair_lock_unlock(&lock) }
        guard soundEnabled && !silenced else { return }

        let pan = { (ax: Int) -> Float in
            max(-0.7, min(0.7, (Float(ax) - 75.0) / 75.0))
        }

        switch event {
        case .attackSwish(_, _, let x):
            activeSFX.append(SFXVoice(kind: .swish, duration: 0.14, pan: pan(x)))
        case .strikeLanded(_, _, let full, _, _, let x):
            activeSFX.append(SFXVoice(kind: full ? .heavyHit : .knockdown, duration: full ? 0.30 : 0.18, pan: pan(x)))
        case .blocked(_, let x):
            activeSFX.append(SFXVoice(kind: .knockdown, duration: 0.09, pan: pan(x)))
        case .floorImpact(_, let x):
            activeSFX.append(SFXVoice(kind: .floorThud, duration: 0.18, pan: pan(x)))
        case .kiaiShout(_, let x):
            activeSFX.append(SFXVoice(kind: .kiai, duration: 0.22, pan: pan(x)))
        case .footstep(_, _):
            activeSFX.append(SFXVoice(kind: .floorThud, duration: 0.06, pan: 0))
        case .boutGong:
            activeSFX.append(SFXVoice(kind: .gong, duration: 1.10, pan: 0))
        case .judgeCall(_, _):
            activeSFX.append(SFXVoice(kind: .chime, duration: 0.55, pan: 0))
        case .bullStep(let x):
            activeSFX.append(SFXVoice(kind: .bullHoof, duration: 0.16, pan: pan(x)))
        case .bullHitPlayer(let x):
            activeSFX.append(SFXVoice(kind: .heavyHit, duration: 0.36, pan: pan(x)))
        case .bullStopped(let x):
            activeSFX.append(SFXVoice(kind: .bullStop, duration: 0.50, pan: pan(x)))
        case .controllerRumble:
            break
        }
        if activeSFX.count > 12 { activeSFX.removeFirst(activeSFX.count - 12) }
    }

    private func nextNoise() -> Float {
        let bit = ((lfsr >> 0) ^ (lfsr >> 2) ^ (lfsr >> 3) ^ (lfsr >> 5)) & 1
        lfsr = (lfsr >> 1) | (bit << 15)
        return (Float(lfsr & 0xFFFF) / 32767.5) - 1.0
    }

    func render(leftOut: UnsafeMutablePointer<Float>, rightOut: UnsafeMutablePointer<Float>, frameCount: Int) {
        os_unfair_lock_lock(&lock)
        defer { os_unfair_lock_unlock(&lock) }

        if silenced {
            for i in 0..<frameCount {
                leftOut[i] = 0
                rightOut[i] = 0
            }
            return
        }

        let dt = 1.0 / sampleRate
        let palStep = 50.0 / sampleRate

        for i in 0..<frameCount {
            // Advance 50 Hz music sequencer
            if musicEnabled && !finishedOneShot {
                palFrameAccumulator += palStep
                while palFrameAccumulator >= 1.0 {
                    palFrameAccumulator -= 1.0
                    tempoCounter -= 1
                    if tempoCounter <= 0 {
                        tempoCounter = tuneSpec.framesPerTick
                        for v in 0..<3 {
                            voices[v].ticksRemaining -= 1
                            if voices[v].ticksRemaining <= 0 {
                                loadNextNote(voice: v)
                            }
                        }
                    }
                }
            }

            var mixL: Float = 0
            var mixR: Float = 0

            // 1. Mix 3 SID-inspired voices
            if musicEnabled {
                for v in 0..<3 {
                    let decay = voices[v].gateOpen ? (1.0 - 1.8 * dt) : (1.0 - 12.0 * dt)
                    voices[v].envLevel = max(0, voices[v].envLevel * decay)
                    let f = voices[v].freqHz
                    guard f > 20 && voices[v].envLevel > 0.001 else { continue }

                    voices[v].phase += f * dt
                    if voices[v].phase >= 1.0 { voices[v].phase -= 1.0 }
                    voices[v].lfoPhase += 3.2 * dt
                    if voices[v].lfoPhase >= 1.0 { voices[v].lfoPhase -= 1.0 }

                    let p = voices[v].phase
                    let raw: Float
                    switch v {
                    case 0: // Pulse wave with subtle PWM sweep (rich C64 lead)
                        let width = 0.42 + 0.18 * sinf(voices[v].lfoPhase * 2.0 * .pi)
                        raw = p < width ? 1.0 : -1.0
                    case 1: // Triangle / bass-mid body
                        raw = 4.0 * fabsf(p - 0.5) - 1.0
                    default: // Filtered pulse / percussion voice
                        if voices[v].instrument == 10 || voices[v].instrument == 11 || voices[v].instrument == 14 || voices[v].instrument == 15 {
                            raw = nextNoise() * 0.7
                        } else {
                            let width: Float = 0.35
                            raw = (p < width ? 0.8 : -0.8) * 0.6 + (2.0 * p - 1.0) * 0.4
                        }
                    }
                    let amp = raw * voices[v].envLevel * (v == 1 ? 0.11 : 0.085)
                    let pan: Float = (v == 0) ? -0.18 : (v == 1 ? 0.0 : 0.18)
                    mixL += amp * (1.0 - max(0, pan))
                    mixR += amp * (1.0 + min(0, pan))
                }
            }

            // 2. Mix 1985 SFX
            if soundEnabled && !activeSFX.isEmpty {
                let n = nextNoise()
                for si in activeSFX.indices.reversed() {
                    var s = activeSFX[si]
                    s.elapsed += dt
                    if s.elapsed >= s.duration {
                        activeSFX.remove(at: si)
                        continue
                    }
                    let u = s.elapsed / s.duration
                    let sample: Float
                    switch s.kind {
                    case .swish:
                        let mod = sinf(u * .pi)
                        let f = 1400.0 - 950.0 * u
                        s.phaseA += f * dt
                        sample = (n * 0.65 + (sinf(s.phaseA * 2 * .pi) * 0.35)) * mod * 0.25
                    case .heavyHit:
                        let f = 220.0 * expf(-9.0 * u) + 55.0
                        s.phaseA += f * dt
                        let sq: Float = (s.phaseA.truncatingRemainder(dividingBy: 1.0)) < 0.5 ? 1 : -1
                        sample = (n * expf(-12.0 * u) * 0.8 + sq * expf(-7.0 * u) * 0.6) * 0.45
                    case .knockdown:
                        let f = 180.0 - 110.0 * u
                        s.phaseA += f * dt
                        sample = (n * 0.55 + sinf(s.phaseA * 2 * .pi) * 0.45) * expf(-10.0 * u) * 0.35
                    case .floorThud:
                        let f = 92.0 - 48.0 * u
                        s.phaseA += f * dt
                        sample = (sinf(s.phaseA * 2 * .pi) * 0.7 + n * 0.3) * expf(-14.0 * u) * 0.42
                    case .kiai:
                        // Classic gritty 1985 synthesized shout ("KIAI!")
                        let f1 = 380.0 + 140.0 * sinf(u * .pi)
                        let f2 = 980.0 - 300.0 * u
                        s.phaseA += f1 * dt
                        s.phaseB += f2 * dt
                        let grit: Float = (s.phaseA.truncatingRemainder(dividingBy: 1.0) < 0.45) ? 0.8 : -0.8
                        sample = (grit * 0.6 + sinf(s.phaseB * 2 * .pi) * 0.3 + n * 0.2) * sinf(u * .pi) * 0.32
                    case .gong:
                        s.phaseA += 146.8 * dt
                        s.phaseB += 223.5 * dt
                        let gWave = sinf(s.phaseA * 2 * .pi) * 0.6 + sinf(s.phaseB * 2 * .pi) * 0.35 + n * expf(-14.0 * u) * 0.2
                        sample = gWave * expf(-2.6 * u) * 0.45
                    case .chime:
                        s.phaseA += 587.3 * dt
                        s.phaseB += 880.0 * dt
                        sample = (sinf(s.phaseA * 2 * .pi) + 0.5 * sinf(s.phaseB * 2 * .pi)) * expf(-5.0 * u) * 0.28
                    case .bullHoof:
                        s.phaseA += 110.0 * dt
                        sample = (n * 0.6 + sinf(s.phaseA * 2 * .pi) * 0.4) * expf(-15.0 * u) * 0.36
                    case .bullStop:
                        s.phaseA += (260.0 * expf(-5.0 * u) + 60.0) * dt
                        sample = (n * expf(-6.0 * u) * 0.6 + sinf(s.phaseA * 2 * .pi) * 0.7) * 0.50
                    }
                    activeSFX[si] = s
                    let pan = s.pan
                    mixL += sample * (1.0 - max(0, pan))
                    mixR += sample * (1.0 + min(0, pan))
                }
            }

            leftOut[i] = tanhf(mixL)
            rightOut[i] = tanhf(mixR)
        }
    }
}
