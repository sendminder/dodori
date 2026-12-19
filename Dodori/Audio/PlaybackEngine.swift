import AVFoundation

/// All transport changes happen on the main actor. The audio thread owns the
/// scheduled segments, so a busy UI or a timer never decides when B wraps to A.
@MainActor
final class PlaybackEngine {
    static var isAvailable: Bool {
        var description = AudioComponentDescription()
        return AudioComponentCount(&description) > 0
    }

    private let engine = AVAudioEngine()
    private let node = AVAudioPlayerNode()
    private let converter = AVAudioMixerNode()
    private let eq = AVAudioUnitEQ(numberOfBands: EQCurve.frequencies.count)
    private var eqState = EQState()
    private var file: AVAudioFile?
    private var totalFrames: Int64 = 0
    private var sampleRate: Double = 1
    private var generation = 0
    private var startFrame: Int64 = 0
    private var loopFrames: Range<Int64>?
    private var notification: NSObjectProtocol?
    private(set) var isPlaying = false
    var onFinish: (() -> Void)?
    var onDeviceChange: (() -> Void)?

    init() {
        engine.attach(node)
        engine.attach(converter)
        engine.attach(eq)
        eq.bypass = true
        notification = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                if let self, self.isPlaying, !self.engine.isRunning { self.onDeviceChange?() }
            }
        }
    }

    deinit {
        if let notification { NotificationCenter.default.removeObserver(notification) }
    }

    var volume: Float {
        get { node.volume }
        set { node.volume = max(0, min(newValue, 1)) }
    }

    var url: URL? { file?.url }
    var duration: Double { Double(totalFrames) / sampleRate }

    var position: Double {
        var frame = startFrame
        // A manual graph has no valid player timeline before its first render.
        // Avoid querying the node while the graph is starting or changing devices.
        if isPlaying, engine.isRunning,
           !engine.isInManualRenderingMode || engine.manualRenderingSampleTime > 0,
           let time = node.lastRenderTime, time.isSampleTimeValid,
           let elapsed = node.playerTime(forNodeTime: time), elapsed.isSampleTimeValid {
            frame += max(0, elapsed.sampleTime)
        }
        if let loopFrames, frame >= loopFrames.upperBound {
            frame = loopFrames.lowerBound + (frame - loopFrames.lowerBound) % Int64(loopFrames.count)
        }
        return Double(min(totalFrames, frame)) / sampleRate
    }

    func open(_ url: URL) throws {
        let source = try AVAudioFile(forReading: url)
        guard source.length > 0, source.processingFormat.sampleRate > 0,
              source.processingFormat.channelCount > 0 else { throw CocoaError(.fileReadCorruptFile) }
        close()
        file = source
        totalFrames = source.length
        sampleRate = source.processingFormat.sampleRate
        // The output sample rate keeps the EQ response consistent across source formats.
        let output = engine.isInManualRenderingMode ? engine.manualRenderingFormat
            : engine.mainMixerNode.outputFormat(forBus: 0)
        let outputRate = output.sampleRate > 0 ? output.sampleRate : sampleRate
        let channels = min(source.processingFormat.channelCount, max(2, output.channelCount))
        guard let format = AVAudioFormat(standardFormatWithSampleRate: outputRate, channels: channels)
        else { throw CocoaError(.fileReadCorruptFile) }
        engine.connect(node, to: converter, format: source.processingFormat)
        engine.connect(converter, to: eq, format: format)
        engine.connect(eq, to: engine.mainMixerNode, format: format)
        configureEQ(rate: min(outputRate, sampleRate))
    }

    private func configureEQ(rate: Double) {
        for (index, band) in eq.bands.enumerated() {
            let center = EQCurve.frequencies[index]
            // Never move an ultrasonic band onto a lower frequency in low-rate files.
            guard Double(center) < rate / 2 else { band.bypass = true; continue }
            band.filterType = .parametric
            band.frequency = Float(center)
            band.bandwidth = index < 8 ? 0.88 : 0.60
            band.gain = eqState.curve.gains[index]
            band.bypass = false
        }
        eq.globalGain = eqState.curve.preamp
        eq.bypass = !eqState.enabled
    }

    /// Parameter updates do not touch the scheduled audio, even during an A–B repeat.
    func setEqualizer(_ next: EQState) {
        let old = eqState
        eqState = next
        guard file != nil else { return }
        for (i, gain) in next.curve.gains.enumerated() where old.curve.gains[i] != gain {
            eq.bands[i].gain = gain
        }
        if old.curve.preamp != next.curve.preamp { eq.globalGain = next.curve.preamp }
        if old.enabled != next.enabled { eq.bypass = !next.enabled }
    }

    func close() {
        pause()
        engine.stop()
        if file != nil {
            // Clear the previous file's render timeline before changing sample rates.
            engine.reset()
            engine.disconnectNodeOutput(node)
            engine.disconnectNodeOutput(converter)
            engine.disconnectNodeOutput(eq)
        }
        file = nil
        totalFrames = 0
        startFrame = 0
        loopFrames = nil
    }

    func pause() {
        if isPlaying {
            startFrame = Int64((position * sampleRate).rounded())
        }
        generation &+= 1
        isPlaying = false
        node.stop()
        if engine.isRunning { engine.pause() }
    }

    @discardableResult
    func play(from seconds: Double, loop: Range<Double>?) throws -> Double {
        guard let file else { throw CocoaError(.fileReadNoSuchFile) }
        generation &+= 1
        isPlaying = false
        node.stop()
        let rate = sampleRate
        let end = totalFrames
        func frame(_ time: Double) -> Int64 {
            min(end, max(0, Int64((time * rate).rounded())))
        }
        let range = loop.map { frame($0.lowerBound)..<frame($0.upperBound) }
        loopFrames = range.flatMap { $0.isEmpty ? nil : $0 }
        startFrame = frame(seconds)
        if let loopFrames, !loopFrames.contains(startFrame) {
            startFrame = loopFrames.lowerBound
        } else if startFrame >= end {
            startFrame = 0
        }

        if !engine.isRunning { try engine.start() }
        if let loopFrames {
            // Short loops fit in one native looping buffer. For longer selections
            // stream two segments ahead to keep memory use independent of song length.
            if let buffer = loopBuffer(file, frames: loopFrames) {
                if startFrame != loopFrames.lowerBound {
                    schedule(file, frames: startFrame..<loopFrames.upperBound)
                }
                node.scheduleBuffer(buffer, at: nil, options: .loops)
            } else {
                schedulePass(file, frames: startFrame..<loopFrames.upperBound)
                schedulePass(file, frames: loopFrames)
            }
        } else {
            schedulePass(file, frames: startFrame..<end)
        }
        isPlaying = true
        node.play()
        return Double(startFrame) / rate
    }

    private func loopBuffer(_ file: AVAudioFile, frames: Range<Int64>) -> AVAudioPCMBuffer? {
        let format = file.processingFormat
        let byteCount = frames.count * Int(format.channelCount) * MemoryLayout<Float>.size
        guard byteCount <= 4 * 1024 * 1024,
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(frames.count))
        else { return nil }
        file.framePosition = frames.lowerBound
        do {
            try file.read(into: buffer)
            return buffer.frameLength == buffer.frameCapacity ? buffer : nil
        } catch { return nil }
    }

    private func schedulePass(_ source: AVAudioFile, frames: Range<Int64>) {
        let ticket = generation
        schedule(source, frames: frames) { [weak self] _ in
            // stop() also triggers completions, including those from old seeks.
            DispatchQueue.main.async { [weak self] in
                guard let self, self.generation == ticket, self.isPlaying, let file = self.file else { return }
                if let loop = self.loopFrames {
                    self.schedulePass(file, frames: loop)
                } else {
                    self.pause()
                    self.onFinish?()
                }
            }
        }
    }

    private func schedule(_ file: AVAudioFile, frames: Range<Int64>,
                          completion: AVAudioPlayerNodeCompletionHandler? = nil) {
        let callback: AVAudioPlayerNodeCompletionCallbackType =
            loopFrames != nil || engine.isInManualRenderingMode ? .dataRendered : .dataPlayedBack
        var index = frames.lowerBound
        while index < frames.upperBound {
            let count = min(Int64(UInt32.max), frames.upperBound - index)
            let last = index + count == frames.upperBound
            node.scheduleSegment(file, startingFrame: index, frameCount: AVAudioFrameCount(count),
                                 at: nil, completionCallbackType: callback, completionHandler: last ? completion : nil)
            index += count
        }
    }

    #if DODORI_TESTS
    func useOfflineOutput(_ format: AVAudioFormat) throws {
        try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: 4096)
    }

    func render(_ frames: AVAudioFrameCount) throws -> [Float] {
        let buffer = AVAudioPCMBuffer(pcmFormat: engine.manualRenderingFormat, frameCapacity: frames)!
        let status = try engine.renderOffline(frames, to: buffer)
        guard status == .success else { throw CocoaError(.fileReadUnknown) }
        return Array(UnsafeBufferPointer(start: buffer.floatChannelData![0], count: Int(buffer.frameLength)))
    }
    #endif
}
