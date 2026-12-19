import AVFoundation

extension Tests {
    static func testEQControls() throws {
        let suite = "local.dodori.eq.test.\(UUID())"
        guard let defaults = UserDefaults(suiteName: suite) else { throw CheckError("EQ defaults unavailable") }
        defer { defaults.removePersistentDomain(forName: suite) }
        let eq = Equalizer(defaults: defaults)
        let frequencies = EQCurve.frequencies
        try check(eq.state == EQState() && !eq.state.enabled && eq.presets.isEmpty, "no EQ by default")
        try check(frequencies.count == 12 && frequencies.first == 20 && frequencies.last == 20000 &&
                  frequencies == frequencies.sorted() && Set(frequencies).count == 12, "twelve bands")
        try check(EQCurve([1]).gains == EQCurve.flat.gains && EQCurve.level(.nan) == 0, "reject invalid levels")
        var changes = 0
        eq.onChange = { _ in changes += 1 }
        eq.setBand(-1, to: 9)
        eq.setBand(12, to: 1)
        eq.setBand(0, to: .infinity)
        eq.setPreamp(.nan)
        try check(changes == 0, "invalid adjustments ignored")
        eq.setBand(2, to: 20)
        eq.setBand(2, to: 12)
        try check(changes == 1 && eq.state.enabled && eq.state.curve.gains[2] == 12, "clamp and turn on")
        eq.setBand(6, to: -14, from: 2)
        try check(Array(eq.state.curve.gains[2...6]) == [12, 6, 0, -6, -12], "left-to-right sweep")
        eq.setBand(2, to: 4, from: 6)
        try check(Array(eq.state.curve.gains[2...6]) == [4, 0, -4, -8, -12], "right-to-left sweep")
        eq.setBand(8, to: -2.31)
        eq.setPreamp(-2.24)
        try check(eq.state.curve.gains[8] == -2.5 && eq.state.curve.preamp == -2, "half-decibel steps")
        let custom = eq.state.curve
        eq.setEnabled(false)
        try check(!eq.state.enabled && eq.state.curve == custom, "bypass preserves levels")
        eq.savePreset("   ")
        eq.savePreset("   봄 Night 🎻   ")
        eq.savePreset("봄 night 🎻")
        try check(eq.presets.count == 1 && eq.presets[0].name == "봄 Night 🎻", "trim, reject empty and duplicate")
        eq.flush()
        let restored = Equalizer(defaults: defaults)
        try check(restored.state == eq.state && restored.presets == eq.presets, "save and restore EQ")
        for preset in EQPreset.allCases {
            restored.select(preset.curve)
            try check(restored.state.enabled && restored.state.curve == preset.curve, "preset \(preset)")
            try check(preset == .flat || preset.curve != .flat, "nonempty preset \(preset)")
        }
        restored.setPreamp(100)
        try check(restored.state.curve.preamp == 12, "preamp limit")
        restored.reset()
        try check(restored.state.enabled && restored.state.curve == .flat, "reset all gains")
        restored.select(restored.presets[0].curve)
        restored.deletePreset(restored.presets[0].id)
        try check(restored.state.curve == custom && Equalizer(defaults: defaults).presets.isEmpty,
                  "remove only the saved copy")
        defaults.set(Data("invalid".utf8), forKey: "equalizer.v1")
        try check(Equalizer(defaults: defaults).state == EQState(), "invalid EQ recovery")
    }

    /// Separate the twelve test tones by correlating a whole second with sine and cosine.
    /// This measures the rendered audio, independent of phase and of the UI's slider values.
    static func testEQAudio(_ root: URL) throws {
        let url = root.appendingPathComponent("TwelveTones.caf")
        let tones = EQCurve.frequencies
        let level = 0.012
        let angular = 2 * Double.pi / Double(rate)
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(rate))!
        buffer.frameLength = buffer.frameCapacity
        for frame in 0..<rate {
            let time = Double(frame) * angular
            let value = tones.reduce(0.0) { $0 + sin(Double($1) * time) } * level
            for ch in 0..<2 { buffer.floatChannelData![ch][frame] = Float(value) }
        }
        do {
            var settings = format.settings
            settings[AVLinearPCMIsNonInterleaved] = false
            let out = try AVAudioFile(forWriting: url, settings: settings)
            try out.write(from: buffer)
        }
        let audio = PlaybackEngine()
        try audio.useOfflineOutput(format)
        let song = Song(url: url, duration: 1)
        var state = SavedState(current: song.id, volume: 1)
        state.library.insert([song], into: .library)
        let model = DodoriModel(storage: nil, state: state, player: audio)
        defer { model.shutdown() }
        let eq = model.equalizer
        model.setLoop(from: 0, to: 1)
        model.togglePlay()
        try check(model.isPlaying, "EQ reference started")

        func frames(_ count: Int) throws -> [Float] {
            var result = [Float]()
            result.reserveCapacity(count)
            while result.count < count {
                let block = try audio.render(AVAudioFrameCount(min(4096, count - result.count)))
                guard !block.isEmpty else { throw CheckError("silent EQ graph") }
                result += block
            }
            return result
        }

        func response(_ samples: [Float], at frequency: Int) -> Double {
            let omega = angular * Double(frequency)
            var x = 0.0, y = 0.0
            for (frame, value) in samples.enumerated() {
                x += Double(value) * cos(omega * Double(frame))
                y += Double(value) * sin(omega * Double(frame))
            }
            return 20 * log10(2 * hypot(x, y) / Double(samples.count) / level)
        }

        for (index, center) in tones.enumerated() {
            let before = audio.position
            eq.select(.flat)
            eq.setBand(index, to: 6)
            try check(audio.position == before && model.isPlaying && model.markers.range == 0..<1,
                      "live EQ change preserves the loop and its position")
            _ = try frames(rate / 2)
            let signal = try frames(rate)
            let atCenter = response(signal, at: center)
            let far = response(signal, at: index < 6 ? 12500 : 40)
            print(String(format: "  %5d Hz  %+.3f dB    distant band %+.3f dB", center, atCenter, far))
            try check(abs(atCenter - 6) < 0.30, "unexpected boost at \(center) Hz: \(atCenter) dB")
            try check(abs(far) < 0.25, "band \(center) altered distant frequencies")
        }
        eq.reset()
        eq.setBand(6, to: -9)
        eq.setPreamp(-3)
        _ = try frames(rate / 2)
        let cut = try frames(rate)
        try check(abs(response(cut, at: tones[6]) + 12) < 0.3, "cut plus preamp")
        try check(abs(response(cut, at: tones[0]) + 3) < 0.15, "preamp applies across spectrum")
        eq.setEnabled(false)
        _ = try frames(rate / 2)
        let bypassed = try frames(rate)
        try check(tones.allSatisfy { abs(response(bypassed, at: $0)) < 0.01 }, "EQ bypass removes all processing")
        eq.setEnabled(true)
        _ = try frames(rate / 2)
        let reenabled = try frames(rate)
        try check(abs(response(reenabled, at: tones[6]) + 12) < 0.3, "re-enable with previous settings")
        try testEQFileChanges(root)
    }

    /// Reconnect the graph across source formats. An out-of-range treble control must not
    /// boost an unrelated frequency in a low-rate recording.
    private static func testEQFileChanges(_ root: URL) throws {
        let audio = PlaybackEngine()
        try audio.useOfflineOutput(format)
        defer { audio.close() }
        var curve = EQCurve.flat
        curve.setBand(11, to: 12)
        audio.setEqualizer(EQState(enabled: true, curve: curve))
        for (sampleRate, channels) in [(22050, 1), (44100, 2), (96000, 2), (16000, 1),
                                       (48000, 2), (88200, 2), (192000, 2), (44100, 1)] {
            let url = root.appendingPathComponent("Source-\(sampleRate).caf")
            let input = AVAudioFormat(standardFormatWithSampleRate: Double(sampleRate),
                                      channels: AVAudioChannelCount(channels))!
            let tone = AVAudioPCMBuffer(pcmFormat: input, frameCapacity: AVAudioFrameCount(sampleRate))!
            tone.frameLength = tone.frameCapacity
            let frequency = 1250.0
            for n in 0..<sampleRate {
                let sample = Float(0.08 * sin(2 * .pi * frequency * Double(n) / Double(sampleRate)))
                for channel in 0..<channels { tone.floatChannelData![channel][n] = sample }
            }
            do {
                var settings = input.settings
                settings[AVLinearPCMIsNonInterleaved] = false
                let out = try AVAudioFile(forWriting: url, settings: settings)
                try out.write(from: tone)
            }
            try audio.open(url)
            try audio.play(from: 0, loop: 0..<1)
            func rms() throws -> Double {
                _ = try audio.render(4096)
                let samples = try audio.render(3840)
                return sqrt(samples.reduce(0.0) { $0 + Double($1 * $1) } / Double(samples.count))
            }
            let sound = try rms()
            audio.setEqualizer(EQState())
            let reference = try rms()
            try check(reference.isFinite && reference > 0.03 && sound > 0.03, "silent after switching to \(sampleRate) Hz")
            try check(abs(20 * log10(sound / reference)) < 0.1, "unrelated treble change at \(sampleRate) Hz")
            let expected = 2 * Double(4096 + 3840) / Double(rate)
            try check(abs(audio.position - expected) <= 2 / Double(sampleRate),
                      "stale player time after switching to \(sampleRate) Hz")
            var boosted = EQCurve.flat
            boosted.setBand(6, to: 6)
            audio.setEqualizer(EQState(enabled: true, curve: boosted))
            let boostedSound = try rms()
            let actualGain = 20 * log10(boostedSound / reference)
            print(String(format: "  %6d Hz / %d channels, 1250 Hz gain %+.3f dB", sampleRate, channels, actualGain))
            try check(abs(actualGain - 6) < 0.1, "gain at \(sampleRate) Hz in \(channels) channels")
            audio.setEqualizer(EQState(enabled: true, curve: curve))
        }
    }
}
