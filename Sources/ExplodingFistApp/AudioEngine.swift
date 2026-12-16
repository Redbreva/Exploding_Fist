import AVFoundation
import Darwin
import ExplodingFistCore

/// Lock-free `AVAudioEngine` stereo output hosting both `ClassicAudioSynth` (1985 ZX Beeper)
/// and `NextGenAudioSynth` (2027 Hi-Res Orchestral & Spatial Foley) with a smooth 50 ms
/// real-time crossfade on `F12` mode switches.
final class AudioEngine {
    private let engine = AVAudioEngine()
    private let classicSynth: ClassicAudioSynth
    private let nextGenSynth: NextGenAudioSynth
    private var sourceNode: AVAudioSourceNode?
    private var started = false

    private var mixLock = os_unfair_lock()
    private var targetMix: Float = 1.0 // Default .nextGen2027
    private var lastDisplayMode: VisualDisplayMode = .nextGen2027

    var masterMuted: Bool = false

    init() {
        let sampleRate: Float = 44_100
        let classic = ClassicAudioSynth(sampleRate: sampleRate)
        let nextGen = NextGenAudioSynth(sampleRate: sampleRate)
        self.classicSynth = classic
        self.nextGenSynth = nextGen

        let chunkCap = 4096
        let classicL = UnsafeMutablePointer<Float>.allocate(capacity: chunkCap)
        let classicR = UnsafeMutablePointer<Float>.allocate(capacity: chunkCap)
        let nextL = UnsafeMutablePointer<Float>.allocate(capacity: chunkCap)
        let nextR = UnsafeMutablePointer<Float>.allocate(capacity: chunkCap)
        classicL.initialize(repeating: 0, count: chunkCap)
        classicR.initialize(repeating: 0, count: chunkCap)
        nextL.initialize(repeating: 0, count: chunkCap)
        nextR.initialize(repeating: 0, count: chunkCap)

        var currentMix: Float = 1.0
        let mixStep: Float = 1.0 / (0.050 * sampleRate) // 50 ms linear crossfade

        let format = AVAudioFormat(standardFormatWithSampleRate: Double(sampleRate), channels: 2)!
        let node = AVAudioSourceNode(format: format) { [weak self] _, _, frameCount, audioBufferList -> OSStatus in
            let abl = UnsafeMutableAudioBufferListPointer(audioBufferList)
            guard abl.count >= 2,
                  let outL = abl[0].mData?.assumingMemoryBound(to: Float.self),
                  let outR = abl[1].mData?.assumingMemoryBound(to: Float.self) else {
                return noErr
            }

            var desiredMix: Float = currentMix
            if let self {
                os_unfair_lock_lock(&self.mixLock)
                desiredMix = self.targetMix
                os_unfair_lock_unlock(&self.mixLock)
            }

            let totalFrames = Int(frameCount)
            var offset = 0
            while offset < totalFrames {
                let n = min(chunkCap, totalFrames - offset)

                if currentMix <= 0.0001 && desiredMix <= 0.0001 {
                    classic.render(leftOut: outL + offset, rightOut: outR + offset, frameCount: n)
                    currentMix = 0.0
                } else if currentMix >= 0.9999 && desiredMix >= 0.9999 {
                    nextGen.renderFrames(frameCount: n, left: outL + offset, right: outR + offset)
                    currentMix = 1.0
                } else {
                    classic.render(leftOut: classicL, rightOut: classicR, frameCount: n)
                    nextGen.renderFrames(frameCount: n, left: nextL, right: nextR)
                    for i in 0..<n {
                        if currentMix < desiredMix {
                            currentMix = min(desiredMix, currentMix + mixStep)
                        } else if currentMix > desiredMix {
                            currentMix = max(desiredMix, currentMix - mixStep)
                        }
                        let a = currentMix
                        let b = 1.0 - a
                        outL[offset + i] = classicL[i] * b + nextL[i] * a
                        outR[offset + i] = classicR[i] * b + nextR[i] * a
                    }
                }

                offset += n
            }
            return noErr
        }
        self.sourceNode = node
        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: format)
        engine.mainMixerNode.outputVolume = 0.85
    }

    func start() {
        guard !started && !masterMuted else { return }
        started = true
        try? engine.start()
    }

    func update(snapshot: RenderSnapshot, silenced: Bool) {
        let mute = masterMuted || silenced
        lastDisplayMode = snapshot.displayMode

        os_unfair_lock_lock(&mixLock)
        targetMix = snapshot.displayMode == .nextGen2027 ? 1.0 : 0.0
        os_unfair_lock_unlock(&mixLock)

        classicSynth.setOptions(sound: snapshot.soundEnabled, music: snapshot.musicEnabled, silenced: mute)
        classicSynth.setTune(snapshot.activeTuneID)

        nextGenSynth.setOptions(
            sound: snapshot.soundEnabled,
            music: snapshot.musicEnabled,
            silenced: mute,
            stageIndex: snapshot.stage.rawValue
        )
        nextGenSynth.setTune(snapshot.activeTuneID)
    }

    func handleEvents(_ events: [GameEvent]) {
        guard !masterMuted else { return }
        for ev in events {
            if lastDisplayMode == .nextGen2027 {
                nextGenSynth.trigger(ev)
            } else {
                classicSynth.trigger(ev)
            }
        }
    }

    func silence() {
        classicSynth.setOptions(sound: false, music: false, silenced: true)
        nextGenSynth.setOptions(sound: false, music: false, silenced: true, stageIndex: 0)
    }
}
