import AVFoundation
import Foundation
import AppKit

struct CheckError: Error, CustomStringConvertible {
    var description: String
    init(_ description: String) { self.description = description }
}

#if !TEST_APP
@main
#endif
@MainActor
struct Tests {
    static var count = 0
    static var progress: (String) -> Void = { print($0) }

    static func check(_ condition: @autoclosure () -> Bool, _ message: String, line: Int = #line) throws {
        guard condition() else { throw CheckError("line \(line): \(message)") }
        count += 1
    }

    #if !TEST_APP
    static func main() async {
        let result = await run()
        print(result)
        if result.hasPrefix("FAIL") { exit(1) }
    }
    #endif

    static func run() async -> String {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("DodoriTests-\(UUID())")
        do {
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: root) }
            let url = root.appendingPathComponent("Signal.caf")
            progress("Creating PCM test signal")
            try makeSignal(url)
            progress("Library and playlist tests")
            try testModel(root)
            progress("Folder and metadata tests")
            try await testImport(root, url: url)
            progress("Reading drag and drop file providers")
            try await testDrop(root, url: url)
            progress("Checking language bundles, migration and preferences")
            try await testLanguages(root, url: url)
            progress("Checking EQ controls, presets and persistence")
            try testEQControls()
            if !PlaybackEngine.isAvailable {
                return "SKIP  Audio Units unavailable in this process. \(count) other checks passed."
            }
            progress("Offline PCM comparison")
            try await testPlayback(url)
            progress("Measuring the frequency response of all 12 EQ bands")
            try testEQAudio(root)
            #if TEST_APP
            let fixtures = Bundle.main.resourceURL!.appendingPathComponent("AudioFixtures")
            #else
            let fixtures = URL(fileURLWithPath: ".build/AudioFixtures")
            #endif
            let formats = try await testFormats(fixtures)
            progress("Full queue and loop tests")
            try await testTransport(root, url: url)
            #if TEST_APP
            let useDevice = true
            #else
            let useDevice = CommandLine.arguments.contains("--device")
            #endif
            if useDevice {
                try await testSilentDevice(url)
                return "PASS  \(count) checks, \(formats) format fixtures, offline rendering and muted device playback"
            }
            return "PASS  \(count) checks including offline audio rendering and \(formats) format fixtures"
        } catch {
            return "FAIL  after \(count) checks  \(error)"
        }
    }

    static let rate = 48000
    static let format = AVAudioFormat(standardFormatWithSampleRate: Double(rate), channels: 2)!
    static func sample(_ index: Int) -> Float {
        let angle = Double(index) * 2 * .pi / Double(rate)
        return Float(0.12 * sin(angle * 283.73) + 0.07 * cos(angle * 42.03))
    }
    static func makeSignal(_ url: URL) throws {
        var settings = format.settings
        settings[AVLinearPCMIsNonInterleaved] = false
        let file = try AVAudioFile(forWriting: url, settings: settings)
        let pcm = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(rate))!
        pcm.frameLength = pcm.frameCapacity
        for second in 0..<16 {
            for index in 0..<rate {
                let value = sample(second * rate + index)
                pcm.floatChannelData![0][index] = value
                pcm.floatChannelData![1][index] = value
            }
            try file.write(from: pcm)
        }
    }

    static func testPlayback(_ url: URL) async throws {
        let audio = PlaybackEngine()
        try audio.useOfflineOutput(format)
        try audio.open(url)
        try check(audio.duration == 16, "unexpected duration")
        var completions = 0
        audio.onFinish = { completions += 1 }

        func verify(_ start: Double, _ loop: Range<Double>?, frames: Int) async throws {
            progress("Comparing \(frames) frames starting at \(start) s")
            try audio.play(from: start, loop: loop)
            var offset = 0
            while offset < frames {
                let output = try audio.render(AVAudioFrameCount(min(2048, frames - offset)))
                try check(!output.isEmpty, "no frames")
                for value in output {
                    var frame = Int((start * Double(rate)).rounded()) + offset
                    if let loop {
                        let first = Int((loop.lowerBound * Double(rate)).rounded())
                        let end = Int((loop.upperBound * Double(rate)).rounded())
                        if frame >= end { frame = first + (frame - first) % (end - first) }
                    }
                    let target = sample(frame)
                    if abs(value - target) > 0.0001 {
                        throw CheckError("sample mismatch at \(offset) (source \(frame)): \(value) vs \(target), start \(start)")
                    }
                    offset += 1
                }
                await Task.yield()
            }
            print("  matched \(frames) frames starting at \(start) s, loop \(String(describing: loop))")
        }

        try await verify(0, nil, frames: rate / 2)
        try await verify(2.31, 2.31..<2.46, frames: rate * 2)
        try await verify(2.381, 2.31..<2.46, frames: rate)
        try await verify(12.91, 1.1..<13.50, frames: rate * 28)
        try await verify(15.79, 0..<16, frames: rate * 18)
        audio.pause()
        try check(completions == 0, "stale completion after switching loops")
        try await verify(15.875, nil, frames: rate / 8)
        if audio.isPlaying { _ = try audio.render(2048) }
        try await Task.sleep(for: .milliseconds(50))
        try check(completions == 1 && !audio.isPlaying, "natural finish not emitted exactly once")
        audio.close()
    }
}
