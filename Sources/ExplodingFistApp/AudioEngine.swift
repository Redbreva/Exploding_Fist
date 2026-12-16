import AVFoundation
import ExplodingFistCore

/// Lock-free `AVAudioEngine` stereo output driving `ClassicAudioSynth` (v0.5)
/// with clean silence/resume handling.
final class AudioEngine {
    private let engine = AVAudioEngine()
    private let synth: ClassicAudioSynth
    private var sourceNode: AVAudioSourceNode?
    private var started = false

    var masterMuted: Bool = false

    init() {
        let sampleRate: Float = 44_100
        self.synth = ClassicAudioSynth(sampleRate: sampleRate)

        let format = AVAudioFormat(standardFormatWithSampleRate: Double(sampleRate), channels: 2)!
        let sRef = self.synth
        let node = AVAudioSourceNode(format: format) { _, _, frameCount, audioBufferList -> OSStatus in
            let abl = UnsafeMutableAudioBufferListPointer(audioBufferList)
            guard abl.count >= 2,
                  let left = abl[0].mData?.assumingMemoryBound(to: Float.self),
                  let right = abl[1].mData?.assumingMemoryBound(to: Float.self) else {
                return noErr
            }
            sRef.render(leftOut: left, rightOut: right, frameCount: Int(frameCount))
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
        synth.setOptions(sound: snapshot.soundEnabled, music: snapshot.musicEnabled, silenced: mute)
        synth.setTune(snapshot.activeTuneID)
    }

    func handleEvents(_ events: [GameEvent]) {
        guard !masterMuted else { return }
        for ev in events {
            synth.trigger(ev)
        }
    }

    func silence() {
        synth.setOptions(sound: false, music: false, silenced: true)
    }
}
