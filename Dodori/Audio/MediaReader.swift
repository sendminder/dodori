import AVFoundation
import Accelerate
import ImageIO
import UniformTypeIdentifiers

enum MediaReader {
    static let extensions = ["mp3", "m4a", "flac", "wav", "wave", "aac", "aiff", "aif", "aifc", "caf", "m4b", "m4r"]
    static let types = extensions.compactMap { UTType(filenameExtension: $0) }

    struct Scan {
        var urls: [URL] = []
        var failed = 0
    }

    static func scan(_ roots: [URL]) -> Scan {
        let manager = FileManager.default
        let keys: [URLResourceKey] = [.isDirectoryKey, .isRegularFileKey, .isSymbolicLinkKey]
        var result = Scan()
        var seen = Set<URL>()

        func collect(_ url: URL, explicit: Bool) {
            guard extensions.contains(url.pathExtension.lowercased()) else {
                if explicit { result.failed += 1 }
                return
            }
            let canonical = url.standardizedFileURL.resolvingSymlinksInPath()
            if seen.insert(canonical).inserted { result.urls.append(canonical) }
        }

        for root in roots where root.isFileURL {
            if Task.isCancelled { break }
            let root = root.resolvingSymlinksInPath()
            guard (try? root.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true else {
                collect(root, explicit: true)
                continue
            }
            guard let walker = manager.enumerator(
                at: root, includingPropertiesForKeys: keys,
                options: [.skipsHiddenFiles, .skipsPackageDescendants],
                errorHandler: { _, _ in result.failed += 1; return true }
            ) else {
                result.failed += 1
                continue
            }
            var children: [URL] = []
            for case let item as URL in walker {
                if Task.isCancelled { break }
                if let values = try? item.resourceValues(forKeys: Set(keys)),
                   values.isRegularFile == true, values.isSymbolicLink != true,
                   extensions.contains(item.pathExtension.lowercased()) {
                    children.append(item)
                }
            }
            children.sort { $0.path.localizedStandardCompare($1.path) == .orderedAscending }
            for file in children { collect(file, explicit: false) }
        }
        return result
    }

    static func song(at url: URL) async throws -> Song {
        let audio = try AVAudioFile(forReading: url)
        let duration = Double(audio.length) / audio.processingFormat.sampleRate
        guard audio.length > 0, duration.isFinite, duration > 0 else { throw CocoaError(.fileReadCorruptFile) }
        let asset = AVURLAsset(url: url)
        let tags = (try? await asset.load(.commonMetadata)) ?? []
        func string(_ key: AVMetadataKey) async -> String {
            guard let tag = tags.first(where: { $0.commonKey == key }) else { return "" }
            return (try? await tag.load(.stringValue))?.nilIfEmpty ?? ""
        }
        return await Song(url: url, title: string(.commonKeyTitle),
                          artist: string(.commonKeyArtist), album: string(.commonKeyAlbumName),
                          duration: duration, hasArtwork: tags.contains { $0.commonKey == .commonKeyArtwork })
    }

    static func artwork(at url: URL) async -> CGImage? {
        let asset = AVURLAsset(url: url)
        guard let tags = try? await asset.load(.commonMetadata),
              let item = tags.first(where: { $0.commonKey == .commonKeyArtwork }),
              let data = try? await item.load(.dataValue),
              let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: 384
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    /// Read a bounded PCM buffer at a time. Keep only the peak envelope for drawing.
    static func waveform(at url: URL, bins: Int = 1024) throws -> [Float] {
        let file = try AVAudioFile(forReading: url)
        let format = file.processingFormat
        let length = file.length
        guard length > 0, bins > 0,
              let pcm = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 16384) else { return [] }
        let count = min(Int64(bins), length)
        var result = [Float](repeating: 0, count: Int(count))
        var frame: Int64 = 0
        while frame < length {
            try Task.checkCancellation()
            try file.read(into: pcm, frameCount: AVAudioFrameCount(min(Int64(pcm.frameCapacity), length - frame)))
            guard pcm.frameLength > 0, let channels = pcm.floatChannelData else { break }
            var offset = 0
            while offset < Int(pcm.frameLength) {
                // Distribute fractional bin widths across the file. A fixed rounded
                // stride would leave a blank tail on short clips.
                let index = Int(frame * count / length)
                let boundary = (Int64(index + 1) * length + count - 1) / count
                let span = min(Int(boundary - frame), Int(pcm.frameLength) - offset)
                for channel in 0..<Int(format.channelCount) {
                    var peak: Float = 0
                    vDSP_maxmgv(channels[channel] + offset, 1, &peak, vDSP_Length(span))
                    result[index] = max(result[index], peak)
                }
                offset += span
                frame += Int64(span)
            }
        }
        let maximum = max(0.001, result.max() ?? 0)
        return result.map { sqrt($0 / maximum) }
    }
}
