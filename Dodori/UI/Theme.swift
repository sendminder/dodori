import SwiftUI

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB, red: Double((hex >> 16) & 255) / 255,
                  green: Double((hex >> 8) & 255) / 255, blue: Double(hex & 255) / 255)
    }
}

enum Ink {
    static let background = Color(hex: 0x111114)
    static let sidebar = Color(hex: 0x19191e)
    static let player = Color(hex: 0x1c1c22)
    static let panel = Color(hex: 0x24242c)
    static let white = Color(hex: 0xf6f5fb)
    static let secondary = Color(hex: 0xb1afbD)
    static let muted = Color(hex: 0x92919f)
    static let line = Color.white.opacity(0.08)
    static let accent = Color(hex: 0xbba6ff)
    static let active = Color(hex: 0x342d48)
    static let danger = Color(hex: 0xff8c9b)
    static let ink = Color(hex: 0x201930)
}

struct HoverStyle: ButtonStyle {
    var radius: Double = 7
    func makeBody(configuration: Configuration) -> some View {
        LabelView(label: configuration.label, pressed: configuration.isPressed, radius: radius)
    }

    private struct LabelView: View {
        let label: ButtonStyle.Configuration.Label
        let pressed: Bool
        let radius: Double
        @State private var hover = false
        @Environment(\.isEnabled) var enabled
        var body: some View {
            label
                .contentShape(Rectangle())
                .background(RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(.white.opacity(!enabled ? 0 : pressed ? 0.14 : hover ? 0.075 : 0)))
                .opacity(enabled ? 1 : 0.46)
                .onHover { hover = $0 }
        }
    }
}

struct ActionStyle: ButtonStyle {
    var destructive = false
    func makeBody(configuration: Configuration) -> some View {
        BodyView(label: configuration.label, pressed: configuration.isPressed, destructive: destructive)
    }

    private struct BodyView: View {
        let label: ButtonStyle.Configuration.Label
        let pressed: Bool
        let destructive: Bool
        @State private var hover = false
        @Environment(\.isEnabled) var enabled
        var body: some View {
            label
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Ink.ink)
                .padding(.horizontal, 15)
                .frame(minHeight: 33)
                .background(destructive ? Ink.danger : Ink.accent, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                .brightness(pressed ? -0.10 : hover ? 0.07 : 0)
                .opacity(enabled ? 1 : 0.42)
                .onHover { hover = $0 }
        }
    }
}

struct IconButton: View {
    let symbol: String
    let label: String
    var size: CGFloat = 14
    var side: CGFloat = 28
    var color = Ink.secondary
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .medium))
                .foregroundStyle(color)
                .frame(width: side, height: side)
        }
        .buttonStyle(HoverStyle())
        .accessibilityLabel(label)
        .help(label)
    }
}

struct BrandMark: View {
    var body: some View {
        HStack(spacing: 4) {
            VStack(spacing: 4) {
                Circle().frame(width: 6, height: 6)
                Circle().frame(width: 6, height: 6)
            }
            Capsule().frame(width: 3.5, height: 26)
            Capsule().frame(width: 7.5, height: 26)
        }
        .foregroundStyle(LinearGradient(colors: [Color(hex: 0xedd9ff), Color(hex: 0xa58aff)],
                                        startPoint: .topLeading, endPoint: .bottomTrailing))
        .accessibilityHidden(true)
    }
}

struct KeyCap: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .medium, design: .rounded))
            .foregroundStyle(Ink.secondary)
            .padding(.horizontal, 5)
            .frame(minWidth: 19, minHeight: 19)
            .background(.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 5))
            .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(.white.opacity(0.095)))
    }
}
