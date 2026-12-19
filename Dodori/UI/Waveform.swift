import SwiftUI

struct Waveform: View {
    @EnvironmentObject private var model: DodoriModel
    @ObservedObject var clock: PlaybackClock
    @State private var drag: Edit?
    @State private var hover: Double?

    private enum Edit {
        case scrub(Double)
        case loop(Double, Double)

        var pointer: Double {
            switch self {
            case .scrub(let at): at
            case .loop(_, let end): end
            }
        }
    }

    private var position: Double {
        if case .scrub(let time) = drag { return time }
        return clock.seconds
    }
    private var markers: (a: Double?, b: Double?) {
        if case .loop(let start, let end) = drag { return (min(start, end), max(start, end)) }
        return (model.markers.a, model.markers.b)
    }

    var body: some View {
        HStack(spacing: 12) {
            time(TimeLabel.clock(position), alignment: .leading)
            GeometryReader { proxy in
                let width = proxy.size.width
                let duration = max(model.duration, 0.001)
                let a = markers.a.map { $0 / duration * width }
                let b = markers.b.map { $0 / duration * width }
                let x = min(width, position / duration * width)
                ZStack(alignment: .leading) {
                    if let a, let b {
                        RoundedRectangle(cornerRadius: 3)
                            .fill(Ink.accent.opacity(0.14))
                            .frame(width: max(0, b - a)).offset(x: a)
                    }
                    Envelope(samples: model.waveform)
                        .fill(.white.opacity(0.24))
                        .overlay(alignment: .leading) {
                            Envelope(samples: model.waveform)
                                .fill(Ink.accent)
                                .mask(alignment: .leading) { Rectangle().frame(width: x) }
                        }
                    if model.currentID != nil {
                        Capsule().fill(Ink.white).frame(width: 2, height: 26)
                            .offset(x: x - 1)
                    }
                    if let a { marker("A", at: a, labelOffset: labelSpacing(a, b) * -1) }
                    if let b { marker("B", at: b, labelOffset: labelSpacing(a, b)) }
                    if let point = drag?.pointer ?? hover, model.currentID != nil {
                        let location = point / duration * width
                        Rectangle().fill(.white.opacity(0.55)).frame(width: 1)
                            .offset(x: location)
                        Text(model.text.preciseTime(point))
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                            .padding(.horizontal, 7).padding(.vertical, 4)
                            .background(Ink.panel, in: RoundedRectangle(cornerRadius: 5))
                            .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(Ink.line))
                            .fixedSize()
                            .offset(x: location - 25, y: -27)
                            .allowsHitTesting(false)
                    }
                }
                .frame(width: width, height: proxy.size.height)
                .contentShape(Rectangle())
                .onContinuousHover { phase in
                    switch phase {
                    case .active(let point): hover = min(1, max(0, point.x / width)) * duration
                    case .ended: hover = nil
                    }
                }
                .gesture(DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        guard model.currentID != nil else { return }
                        let end = min(1, max(0, value.location.x / width)) * duration
                        let start = min(1, max(0, value.startLocation.x / width)) * duration
                        if case .loop(let fixed, _) = drag {
                            drag = .loop(fixed, end)
                        } else if drag == nil && NSEvent.modifierFlags.contains(.shift) {
                            drag = .loop(start, end)
                        } else if drag == nil, let range = model.markers.range,
                                  min(abs(start - range.lowerBound), abs(start - range.upperBound)) < 8 * duration / width {
                            let nearerA = abs(start - range.lowerBound) <= abs(start - range.upperBound)
                            drag = .loop(nearerA ? range.upperBound : range.lowerBound, end)
                        } else { drag = .scrub(end) }
                    }
                    .onEnded { _ in
                        switch drag {
                        case .loop(let first, let second):
                            model.setLoop(from: min(first, second), to: max(first, second))
                        case .scrub(let point): model.seek(to: point)
                        case nil: break
                        }
                        drag = nil
                        hover = nil
                    })
                .onChange(of: model.currentID) { _, _ in drag = nil; hover = nil }
                .accessibilityElement()
                .accessibilityLabel(model.text(.position))
                .accessibilityValue("\(TimeLabel.clock(position)) / \(TimeLabel.clock(duration))")
                .accessibilityAdjustableAction { direction in
                    model.seek(to: position + (direction == .increment ? model.seekStep : -model.seekStep))
                }
            }
            time(TimeLabel.clock(model.duration), alignment: .trailing)
        }
        .frame(height: 30)
    }

    private func time(_ value: String, alignment: Alignment) -> some View {
        Text(value)
            .font(.system(size: 11.5, weight: .medium, design: .rounded))
            .monospacedDigit()
            .foregroundStyle(Ink.secondary)
            .frame(minWidth: model.duration >= 3600 ? 53 : 33, alignment: alignment)
    }

    private func labelSpacing(_ a: CGFloat?, _ b: CGFloat?) -> CGFloat {
        guard let a, let b else { return 0 }
        return max(0, (16 - (b - a)) / 2)
    }

    private func marker(_ letter: String, at x: CGFloat, labelOffset: CGFloat) -> some View {
        Rectangle().fill(Ink.accent)
            .frame(width: 2).offset(x: x - 1)
            .overlay {
                Text(letter)
                    .font(.system(size: 9, weight: .heavy, design: .rounded))
                    .foregroundStyle(Ink.ink)
                    .frame(width: 13, height: 13)
                    .background(Ink.accent, in: RoundedRectangle(cornerRadius: 3))
                    .offset(x: x + labelOffset, y: -16)
            }
            .allowsHitTesting(false)
    }
}

private struct Envelope: Shape {
    let samples: [Float]

    func path(in rect: CGRect) -> Path {
        guard !samples.isEmpty else {
            return Path(roundedRect: CGRect(x: 0, y: rect.midY - 1.5, width: rect.width, height: 3), cornerRadius: 1.5)
        }
        let count = max(1, Int(rect.width / 3.8))
        let step = rect.width / CGFloat(count)
        var path = Path()
        for index in 0..<count {
            let first = index * samples.count / count
            let end = max(first + 1, (index + 1) * samples.count / count)
            let peak = CGFloat(samples[first..<end].max() ?? 0)
            let height = max(2.4, rect.height * 0.81 * peak)
            let x = step * CGFloat(index) + (step - 2.35) / 2
            path.addRoundedRect(in: CGRect(x: x, y: rect.midY - height / 2, width: 2.35, height: height),
                                cornerSize: CGSize(width: 1.175, height: 1.175))
        }
        return path
    }
}
