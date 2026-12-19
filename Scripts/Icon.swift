// Run from the project root with Scripts/icon.sh. Preserve the master PNG's alpha in every representation.
import AppKit
import ImageIO

let sourceURL = URL(fileURLWithPath: "Artwork/Dodori.png")
guard let source = CGImageSourceCreateWithURL(sourceURL as CFURL, nil),
      let master = CGImageSourceCreateImageAtIndex(source, 0, nil),
      master.width == master.height, master.width >= 1024 else {
    fatalError("Expected a square icon master at least 1024 pixels wide.")
}

func iconPNG(at size: Int) throws -> Data {
    let options = [
        kCGImageSourceCreateThumbnailFromImageAlways: true,
        kCGImageSourceThumbnailMaxPixelSize: size,
        kCGImageSourceCreateThumbnailWithTransform: true
    ] as CFDictionary
    guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options),
          image.width == size, image.height == size,
          let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else {
        fatalError("Could not build the \(size) pixel representation.")
    }
    return data
}

let folder = URL(fileURLWithPath: ".build/Dodori.iconset")
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
for length in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let suffix = scale == 1 ? "" : "@2x"
        let file = folder.appendingPathComponent("icon_\(length)x\(length)\(suffix).png")
        try iconPNG(at: length * scale).write(to: file)
    }
}
