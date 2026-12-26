import AVFoundation

/// How loud you are, for the wave. It keeps one number per fiftieth of a second and never the sound itself.
final class Loudness {
    private var engine: AVAudioEngine?
    private let queue = DispatchQueue(label: "loudness")    // starting the microphone takes a moment
    private var waiting: [Float] = []                       // main thread only
    private var measured = 0, loud = 0

    /// False when nothing louder than a quiet room (0.06 at most) came in; speech is around 0.5.
    /// Nil when the microphone gave too little to tell.
    var heardSound: Bool? { measured < 10 ? nil : loud >= 3 }

    private var on = false                                  // main thread only

    /// Does nothing when it is on already.
    func start() {
        guard !on else { return }
        on = true
        waiting = []; measured = 0; loud = 0
        queue.async { [self] in
            let e = AVAudioEngine(), input = e.inputNode, format = input.outputFormat(forBus: 0)
            guard format.channelCount > 0, format.sampleRate > 0 else { return }
            input.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, _ in
                let levels = Self.levels(buffer)
                DispatchQueue.main.async { self?.add(levels) }
            }
            do { try e.start(); engine = e } catch { input.removeTap(onBus: 0); Log.write("no wave: \(error.localizedDescription)") }
        }
    }

    func stop() {
        guard on else { return }
        on = false
        queue.async { [self] in
            engine?.inputNode.removeTap(onBus: 0)
            engine?.stop()
            engine = nil
        }
    }

    private func add(_ levels: [Float]) {
        waiting += levels
        measured += levels.count
        loud += levels.filter { $0 > 0.15 }.count
        if waiting.count > 8 { waiting.removeFirst(waiting.count - 8) }     // never lag behind the voice
    }

    /// The next fiftieth of a second, 0 (quiet) to 1 (loud). Nil when there's nothing new.
    func next() -> Float? { waiting.isEmpty ? nil : waiting.removeFirst() }

    /// macOS hands over a tenth of a second at a time; cut up, the wave moves smoothly.
    static func levels(_ buffer: AVAudioPCMBuffer) -> [Float] {
        guard let sound = buffer.floatChannelData?[0] else { return [] }
        let total = Int(buffer.frameLength), slice = max(1, Int(buffer.format.sampleRate / 50)), step = buffer.stride
        return stride(from: 0, to: total, by: slice).map { start in
            let end = min(start + slice, total)
            var sum: Float = 0
            for i in start..<end { let v = sound[i * step]; sum += v * v }
            let decibels = 10 * log10(max(sum / Float(end - start), 1e-10))
            return min(max((decibels + 50) / 36, 0), 1)     // -50 dB is a quiet room, -14 dB a raised voice
        }
    }
}
