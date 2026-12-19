import SwiftUI

struct EqualizerFaders: View {
    @EnvironmentObject private var model: DodoriModel
    @ObservedObject var equalizer: Equalizer
    @FocusState private var focused: Int?
    @State private var hovered: Int?
    @State private var drag: Drag?

    private let height: CGFloat = 184
    private let inset: CGFloat = 11
    private let gutter: CGFloat = 35
    private let steps: [Float] = [12, 6, 0, -6, -12]
    private let bands = EQCurve.frequencies

    private struct Drag {
        let origin: Int
        let offset: CGFloat
        let drawing: Bool
        var last: Int
    }

    var body: some View {
        VStack(spacing: 5) {
            HStack(spacing: 0) {
                unit("dB")
                ForEach(bands.indices, id: \.self) { index in
                    let gain = equalizer.state.curve.gains[index]
                    Text(model.text.gain(gain))
                        .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(gain == 0 || !equalizer.state.enabled ? Ink.muted : Ink.accent)
                        .frame(maxWidth: .infinity)
                }
            }
            GeometryReader { geometry in
                let width = (geometry.size.width - gutter) / CGFloat(bands.count)
                ZStack(alignment: .topLeading) {
                    ForEach(steps, id: \.self) { level in
                        guide(level).offset(y: y(level) - inset)
                    }
                    HStack(spacing: 0) {
                        ForEach(bands.indices, id: \.self) { index in
                            fader(index, width: width)
                        }
                    }
                    .padding(.leading, gutter)
                }
            }
            .frame(height: height + 2 * inset)
            HStack(spacing: 0) {
                unit("Hz")
                ForEach(bands.indices, id: \.self) { index in
                    Text(model.text.frequency(bands[index]))
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle(hovered == index || drag?.last == index ? Ink.white : Ink.secondary)
                        .frame(maxWidth: .infinity)
                }
            }
        }
        .monospacedDigit()
        .padding(.vertical, 16)
        .padding(.horizontal, 13)
        .background(Ink.player, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Ink.line))
    }

    private func unit(_ text: String) -> some View {
        Text(text).font(.system(size: 11, weight: .medium, design: .rounded))
            .foregroundStyle(Ink.muted)
            .frame(width: gutter)
            .accessibilityHidden(true)
    }

    private func guide(_ level: Float) -> some View {
        HStack(spacing: 0) {
            unit(model.text.gain(level))
            Rectangle().fill(.white.opacity(level == 0 ? 0.17 : 0.064))
                .frame(height: 1)
        }
        .frame(height: inset * 2)
        .allowsHitTesting(false)
    }

    private func y(_ gain: Float) -> CGFloat {
        inset + height * CGFloat(1 - gain / EQCurve.limit) / 2
    }

    private func fader(_ index: Int, width: CGFloat) -> some View {
        let gain = equalizer.state.curve.gains[index]
        let center = y(0)
        let position = y(gain)
        let selected = (drag?.last ?? hovered) == index || focused == index
        let color = equalizer.state.enabled ? Ink.accent : Ink.muted
        let label = "\(bands[index]) Hz"
        return ZStack {
            if selected {
                RoundedRectangle(cornerRadius: 8).fill(Ink.accent.opacity(0.065))
                    .padding(.horizontal, 4)
            }
            Capsule().fill(.white.opacity(0.12)).frame(width: 5, height: height)
            Capsule().fill(color)
                .frame(width: 5, height: abs(position - center))
                .offset(y: (position - center) / 2)
            RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                .fill(selected ? Ink.white : color)
                .frame(width: 23, height: 13)
                .overlay(Capsule().fill(Ink.ink.opacity(0.55)).frame(width: 11, height: 1.5))
                .shadow(color: .black.opacity(0.35), radius: 3, y: 2)
                .offset(y: position - center)
        }
        .frame(width: width, height: height + 2 * inset)
        .contentShape(Rectangle())
        .onHover { inside in
            if inside { hovered = index }
            else if hovered == index { hovered = nil }
        }
        .overlay {
            FaderInput { event in adjust(event, index: index, width: width) }
                .accessibilityHidden(true)
        }
        .focusable()
        .focused($focused, equals: index)
        .focusEffectDisabled()
        .onMoveCommand { direction in
            switch direction {
            case .up: equalizer.setBand(index, to: gain + EQCurve.step)
            case .down: equalizer.setBand(index, to: gain - EQCurve.step)
            case .left: focused = max(index - 1, 0)
            case .right: focused = min(index + 1, bands.count - 1)
            default: break
            }
        }
        .help(label + "  ·  " + model.text.gain(gain) + " dB")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(model.text.gain(gain) + " dB")
        .accessibilityIdentifier("eqBand\(bands[index])")
        .accessibilityAdjustableAction { direction in
            equalizer.setBand(index, to: gain + (direction == .increment ? EQCurve.step : -EQCurve.step))
        }
        .accessibilityAction(named: Text(model.text(.eqReset))) { equalizer.setBand(index, to: 0) }
    }

    private func adjust(_ event: FaderInput.Event, index: Int, width: CGFloat) {
        switch event {
        case .reset:
            drag = nil
            focused = index
            equalizer.setBand(index, to: 0)
        case .begin(let location, let drawing):
            let delta = y(equalizer.state.curve.gains[index]) - location.y
            drag = Drag(origin: index, offset: !drawing && abs(delta) <= 9 ? delta : 0,
                        drawing: drawing, last: index)
            focused = index
            updateDrag(location, width: width)
        case .move(let location):
            updateDrag(location, width: width)
        case .end:
            if let last = drag?.last { focused = last }
            drag = nil
        }
    }

    private func updateDrag(_ point: CGPoint, width: CGFloat) {
        guard var current = drag, width > 0 else { return }
        let offset = current.drawing ? Int(floor(point.x / width)) : 0
        let band = min(max(0, current.origin + offset), bands.count - 1)
        let fraction = (point.y + current.offset - inset) / height
        equalizer.setBand(band, to: EQCurve.limit * Float(1 - 2 * fraction), from: current.last)
        current.last = band
        drag = current
    }
}

/// Capture the modifier and click count from the initial press. AppKit keeps sending drags
/// to this view after the pointer leaves its bounds, including drags across other bands.
private struct FaderInput: NSViewRepresentable {
    enum Event {
        case begin(CGPoint, drawing: Bool)
        case move(CGPoint)
        case reset, end
    }
    let handle: (Event) -> Void

    final class Track: NSView {
        var handle: ((Event) -> Void)?
        override var isFlipped: Bool { true }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func resetCursorRects() { addCursorRect(bounds, cursor: .resizeUpDown) }

        override func mouseDown(with event: NSEvent) {
            if event.clickCount == 2 {
                handle?(.reset)
            } else {
                handle?(.begin(convert(event.locationInWindow, from: nil), drawing: event.modifierFlags.contains(.shift)))
            }
        }

        override func mouseDragged(with event: NSEvent) {
            handle?(.move(convert(event.locationInWindow, from: nil)))
        }

        override func mouseUp(with event: NSEvent) { handle?(.end) }
    }

    func makeNSView(context: Context) -> Track { Track() }
    func updateNSView(_ track: Track, context: Context) { track.handle = handle }
}
