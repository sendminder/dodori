import SwiftUI

enum Cover {
    static let moon: NSImage = {
        guard let url = Bundle.main.url(forResource: "Moon", withExtension: "png"),
              let image = NSImage(contentsOf: url) else { return NSImage(size: .init(width: 1, height: 1)) }
        return image
    }()
    static let cache: NSCache<NSURL, NSImage> = {
        let cache = NSCache<NSURL, NSImage>()
        cache.countLimit = 80
        return cache
    }()
}

struct AlbumCover: View {
    let song: Song?
    let side: CGFloat
    @State private var picture: NSImage?

    var body: some View {
        ZStack {
            if let picture {
                Image(nsImage: picture).resizable().scaledToFill()
            } else if let song {
                FallbackCover(key: song.album.nilIfEmpty ?? song.title)
            } else {
                Color.white.opacity(0.065)
                Image(systemName: "music.note").font(.system(size: side * 0.39, weight: .medium))
                    .foregroundStyle(Ink.muted)
            }
        }
        .frame(width: side, height: side)
        .clipShape(RoundedRectangle(cornerRadius: side * 0.15, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: side * 0.15, style: .continuous)
            .strokeBorder(.white.opacity(0.09), lineWidth: 0.8))
        .task(id: song?.url) {
            picture = nil
            guard let song, song.hasArtwork else { return }
            let key = song.url as NSURL
            if let cached = Cover.cache.object(forKey: key) { picture = cached; return }
            guard let image = await MediaReader.artwork(at: song.url), !Task.isCancelled else { return }
            let thumbnail = NSImage(cgImage: image, size: .zero)
            Cover.cache.setObject(thumbnail, forKey: key)
            picture = thumbnail
        }
        .accessibilityHidden(true)
    }
}

/// A stable design per album makes untagged local files easy to tell apart.
private struct FallbackCover: View {
    let key: String
    private static let palettes: [[UInt32]] = [
        [0xd0c0ff, 0x8156bf, 0x1d1634], [0xafe6ee, 0x388592, 0x0e1d38],
        [0xffd8be, 0xcd684f, 0x3b102f], [0xe2ffcd, 0x6aab98, 0x163540],
        [0xffe2a7, 0xd88a39, 0x411932], [0xb4d8ff, 0x5972bd, 0x1b1856],
        [0xffbed8, 0xb75278, 0x3b244a], [0xeeeef7, 0x7b7e92, 0x151626]
    ]

    var body: some View {
        let seed = key.utf8.reduce(5381) { ($0 &* 33 &+ Int($1)) & 0x7fffffff }
        let colors = Self.palettes[seed % Self.palettes.count].map(Color.init(hex:))
        if seed % 7 == 0 {
            Image(nsImage: Cover.moon).resizable().scaledToFill()
        } else {
            Canvas { context, size in
                let w = size.width
                let rect = CGRect(origin: .zero, size: size)
                let start = CGPoint(x: w * 0.2, y: -w * 0.1)
                let end = CGPoint(x: w * 0.78, y: w)
                context.fill(Path(rect), with: .linearGradient(Gradient(colors: colors), startPoint: start, endPoint: end))
                switch (seed / 8) % 3 {
                case 0:
                    let sun = CGRect(x: w * 0.44, y: w * 0.14, width: w * 0.38, height: w * 0.38)
                    context.fill(Path(ellipseIn: sun), with: .color(colors[0]))
                    for row in 0..<3 {
                        let level = w * (0.66 + CGFloat(row) * 0.13)
                        var hill = Path()
                        hill.move(to: CGPoint(x: 0, y: level))
                        hill.addQuadCurve(to: CGPoint(x: w, y: level - w * 0.30),
                                          control: CGPoint(x: w * 0.55, y: level + (row == 1 ? -0.45 : 0.22) * w))
                        hill.addLine(to: CGPoint(x: w, y: w))
                        hill.addLine(to: CGPoint(x: 0, y: w))
                        hill.closeSubpath()
                        context.fill(hill, with: .color(colors[2].opacity(row == 2 ? 0.9 : 0.53)))
                    }
                case 1:
                    for i in 0..<12 {
                        let r = w * (0.98 - CGFloat(i) * 0.068)
                        let circle = CGRect(x: w * 0.68 - r / 2, y: w * 0.71 - r / 2, width: r, height: r)
                        context.stroke(Path(ellipseIn: circle), with: .color(colors[0].opacity(0.65)), lineWidth: w * 0.013)
                    }
                default:
                    for i in 0..<9 {
                        let x = (CGFloat(i) * 0.16 - 0.2) * w
                        var ribbon = Path()
                        ribbon.move(to: CGPoint(x: x, y: 0))
                        ribbon.addCurve(to: CGPoint(x: x - w * 0.4, y: w),
                                        control1: CGPoint(x: x + w, y: w * 0.4),
                                        control2: CGPoint(x: x - w * 0.6, y: w * 0.55))
                        context.stroke(ribbon, with: .color(colors[0].opacity(0.38)), lineWidth: w * 0.056)
                    }
                }
            }
        }
    }
}

/// A grooved record and printed sleeve drawn at the window's native scale.
struct Sleeve: View {
    var body: some View {
        ZStack {
            Circle()
                .fill(AngularGradient(
                    colors: [0x101016, 0x565468, 0x1b1a25, 0x0c0b12, 0x363546, 0x09090e,
                             0x15141e, 0x636273, 0x171620, 0x0a0910, 0x31303f, 0x101016].map(Color.init(hex:)),
                    center: .center, angle: .degrees(-20)))
                .overlay {
                    Canvas { context, size in
                        for n in 0..<43 {
                            let offset = 3 + CGFloat(n) * 1.09
                            let circle = CGRect(origin: .zero, size: size).insetBy(dx: offset, dy: offset)
                            context.stroke(Path(ellipseIn: circle),
                                           with: .color(n % 11 == 0 ? .black.opacity(0.76) : .white.opacity(0.12)),
                                           lineWidth: n % 11 == 0 ? 1 : 0.45)
                        }
                    }
                }
                .overlay(Circle().strokeBorder(LinearGradient(colors: [Ink.white.opacity(0.39), Ink.white.opacity(0.08)],
                                                             startPoint: .top, endPoint: .bottom), lineWidth: 1))
                .overlay {
                    Circle().fill(LinearGradient(colors: [Color(hex: 0xe4caff), Color(hex: 0x9166dc)],
                                                 startPoint: .top, endPoint: .bottom))
                        .frame(width: 53, height: 53)
                        .overlay(Circle().strokeBorder(Ink.ink.opacity(0.3)).padding(5))
                        .overlay(Circle().fill(Ink.background).frame(width: 7, height: 7))
                }
                .frame(width: 156, height: 156)
                .shadow(color: .black.opacity(0.5), radius: 10, y: 8)
                .offset(x: 43, y: 1)
            Image(nsImage: Cover.moon)
                .resizable()
                .frame(width: 158, height: 158)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(
                    LinearGradient(colors: [.white.opacity(0.49), .white.opacity(0.1)], startPoint: .topLeading,
                                   endPoint: .bottomTrailing), lineWidth: 1))
                .shadow(color: .black.opacity(0.62), radius: 10, x: 4, y: 7)
                .rotationEffect(.degrees(-8))
                .offset(x: -40)
        }
        .frame(width: 265, height: 182)
        .accessibilityHidden(true)
    }
}
