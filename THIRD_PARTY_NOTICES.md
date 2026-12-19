# Dodori dependencies and credits

The Dodori source code and documentation are distributed under the [MIT License](LICENSE). The project does not vendor third-party packages, codecs, audio plug-ins or music files.

## Application

Dodori uses SwiftUI, AppKit, Foundation, Combine, AVFoundation, AVFAudio, Accelerate, Core Graphics, Image I/O, MediaPlayer and Uniform Type Identifiers from the macOS SDK. The player uses the system's AVAudioUnitEQ for its equalizer and requests SF Symbols at runtime by name. Apple frameworks, symbol assets and system libraries are supplied by macOS and remain subject to Apple's terms.

## Build and test tools

| Tool | Use | License information |
| --- | --- | --- |
| [Swift](https://github.com/swiftlang/swift) | Compiles the app and test programs. The system supplies the Swift runtime. | [Apache License 2.0 with the Swift Runtime Library Exception](https://github.com/swiftlang/swift/blob/main/LICENSE.txt) |
| [FFmpeg](https://ffmpeg.org/) | Optional. The test fixture script invokes a locally installed executable to make synthetic MP3, M4A, FLAC, WAV and AIFF samples. | [FFmpeg licensing](https://ffmpeg.org/legal.html) varies by build. The base license is LGPL 2.1 or later. Some configurations use the GPL. Run the local tool with the -L option to see its license. |

FFmpeg is developed by the FFmpeg developers. The build used for the initial tests was FFmpeg 7.1 under GPL 3.0 or later. Dodori never calls FFmpeg during normal playback. No FFmpeg binary, library, source code or generated test recording is included in the app or repository.

Building and signing use Xcode and macOS tools, including xcodebuild, codesign, iconutil and ditto. Those tools are provided separately by Apple.

## Artwork

The purple repeat-sign app icon and moon artwork were generated for Dodori with OpenAI's built-in image generation tool. The source repository includes the original prompts and file locations in the artwork notes under docs. The other fallback covers are drawn by Dodori. Music library screenshots use fictional examples and a synthetic waveform.
