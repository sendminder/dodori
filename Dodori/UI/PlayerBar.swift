import SwiftUI

struct PlayerBar: View {
    @EnvironmentObject private var model: DodoriModel

    var body: some View {
        VStack(spacing: 9) {
            HStack(spacing: 10) {
                NowPlaying().frame(maxWidth: .infinity, alignment: .leading)
                TransportControls().fixedSize()
                HStack(spacing: 11) {
                    EqualizerButton(equalizer: model.equalizer)
                    LoopControls()
                    VolumeControl()
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .frame(height: 54)
            Waveform(clock: model.clock)
        }
        .padding(.horizontal, 26)
        .padding(.top, 17)
        .padding(.bottom, 13)
        .background(Ink.player)
        .overlay(alignment: .top) { Rectangle().fill(.white.opacity(0.105)).frame(height: 1) }
    }
}

private struct NowPlaying: View {
    @EnvironmentObject private var model: DodoriModel
    var body: some View {
        if let song = model.current {
            HStack(spacing: 10) {
                Button(action: model.showCurrent) {
                    HStack(spacing: 13) {
                        AlbumCover(song: song, side: 54)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(song.title).font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(Ink.white)
                            Text(model.text.artist(of: song)).font(.system(size: 12.5))
                                .foregroundStyle(Ink.secondary)
                        }
                    }.lineLimit(1).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(model.text(.showCurrent))
                let favorite = model.library.favorites.contains(song.id)
                IconButton(symbol: favorite ? "heart.fill" : "heart", label: favorite ? model.text(.removeFavorite) : model.text(.addFavorite),
                           size: 15, color: favorite ? Ink.accent : Ink.secondary) {
                    model.toggleFavorite(song.id)
                }
            }
        } else {
            HStack(spacing: 13) {
                AlbumCover(song: nil, side: 54)
                Text(model.text(.noSong)).font(.system(size: 13, weight: .medium)).foregroundStyle(Ink.muted)
            }
        }
    }
}

private struct TransportControls: View {
    @EnvironmentObject private var model: DodoriModel
    var body: some View {
        HStack(spacing: 12) {
            IconButton(symbol: "shuffle", label: model.text(.shuffle) + "  ⌘S", size: 16, side: 32,
                       color: model.queue.shuffled ? Ink.accent : Ink.secondary, action: model.toggleShuffle)
                .overlay(alignment: .bottom) { if model.queue.shuffled { indicator } }
            IconButton(symbol: "backward.end.fill", label: model.text(.previous) + "  ⌘←", size: 19, side: 34,
                       color: Ink.white, action: model.previous)
                .disabled(!model.canPlay)
            Button(action: model.togglePlay) {
                Image(systemName: model.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 19, weight: .bold))
                    .foregroundStyle(Ink.ink)
                    .offset(x: model.isPlaying ? 0 : 1.4)
                    .frame(width: 46, height: 46)
                    .background(Ink.accent, in: Circle())
            }
            .buttonStyle(PlayStyle())
            .disabled(!model.canPlay)
            .accessibilityLabel(model.isPlaying ? model.text(.pause) : model.text(.play))
            .help(model.text(.playPause) + "  Space")
            IconButton(symbol: "forward.end.fill", label: model.text(.next) + "  ⌘→", size: 19, side: 34,
                       color: Ink.white, action: model.next)
                .disabled(!model.canPlay)
            IconButton(symbol: model.repeatMode == .one ? "repeat.1" : "repeat",
                       label: "\(model.text(model.repeatMode.labelKey)) · \(model.text(.cycleRepeat))  ⌘R", size: 16, side: 32,
                       color: model.repeatMode != .off && model.markers.range == nil ? Ink.accent : Ink.secondary) {
                model.setRepeatMode(model.repeatMode.next)
            }
            .overlay(alignment: .bottom) {
                if model.repeatMode != .off && model.markers.range == nil { indicator }
            }
            .contextMenu {
                ForEach(RepeatMode.allCases, id: \.self) { mode in
                    Button { model.setRepeatMode(mode) } label: {
                        if model.repeatMode == mode { Label(model.text(mode.labelKey), systemImage: "checkmark") }
                        else { Text(model.text(mode.labelKey)) }
                    }
                }
            }
        }
    }

    private var indicator: some View {
        Circle().fill(Ink.accent).frame(width: 4, height: 4).offset(y: 1)
    }
}

private struct PlayStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        PlayLabel(label: configuration.label, pressed: configuration.isPressed)
    }

    private struct PlayLabel: View {
        let label: ButtonStyle.Configuration.Label
        let pressed: Bool
        @Environment(\.isEnabled) private var enabled
        @State private var hover = false
        var body: some View {
            label
                .brightness(hover && enabled ? 0.07 : 0)
                .scaleEffect(pressed ? 0.96 : hover && enabled ? 1.05 : 1)
                .animation(.easeOut(duration: 0.12), value: hover)
                .opacity(enabled ? 1 : 0.62)
                .onHover { hover = $0 }
        }
    }
}

private struct LoopControls: View {
    @EnvironmentObject private var model: DodoriModel
    var body: some View {
        HStack(spacing: 0) {
            if model.markers.a != nil {
                IconButton(symbol: "xmark", label: model.text(.clearLoop) + "  Esc", size: 10, side: 22,
                           action: model.clearLoop).padding(.trailing, 4)
            }
            HStack(spacing: 1) {
                marker("A", title: model.text(.markA), time: model.markers.a, action: model.markA)
                Rectangle().fill(model.markers.b != nil ? Ink.accent : Ink.muted).frame(width: 8, height: 1)
                marker("B", title: model.text(.markB), time: model.markers.b, action: model.markB)
            }
            .padding(2)
            .background(model.markers.range != nil ? Ink.active : .white.opacity(0.035), in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(model.markers.range != nil ? Ink.accent.opacity(0.58) : .white.opacity(0.12)))
            .accessibilityElement(children: .contain)
            .accessibilityLabel(model.text(.loop))
            .contextMenu {
                Button(model.text(.markA), action: model.markA)
                Button(model.text(.markB), action: model.markB)
                Button(model.text(.clearLoop), action: model.clearLoop).disabled(model.markers.a == nil)
            }
            .disabled(model.currentID == nil)
        }
    }

    private func marker(_ text: String, title: String, time: Double?, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(text)
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .frame(width: 24, height: 24)
                .foregroundStyle(time == nil ? Ink.secondary : Ink.accent)
        }
        .buttonStyle(HoverStyle(radius: 6))
        .accessibilityLabel(title)
        .help("\(model.text(.loop)) · \(title)" + (time.map { "   " + model.text.preciseTime($0) } ?? ""))
    }
}

private struct VolumeControl: View {
    @EnvironmentObject private var model: DodoriModel
    @State private var hover = false
    private var symbol: String {
        switch model.activeVolume {
        case 0: "speaker.slash.fill"
        case ..<0.33: "speaker.wave.1.fill"
        case ..<0.67: "speaker.wave.2.fill"
        default: "speaker.wave.3.fill"
        }
    }

    var body: some View {
        HStack(spacing: 5) {
            IconButton(symbol: symbol, label: model.activeVolume == 0 ? model.text(.unmute) : model.text(.mute),
                       size: 14, side: 27, action: model.toggleMute)
            GeometryReader { geometry in
                let fill = CGFloat(model.activeVolume) * geometry.size.width
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.14)).frame(height: 4)
                    Capsule().fill(hover ? Ink.accent : Ink.secondary).frame(width: fill, height: 4)
                    Circle().fill(Ink.white).frame(width: 10, height: 10).offset(x: fill - 5)
                }
                .frame(width: geometry.size.width, height: geometry.size.height, alignment: .leading)
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onChanged {
                    model.setVolume(Float($0.location.x / geometry.size.width))
                })
            }
            .frame(width: 83, height: 26)
            .onHover { hover = $0 }
            .accessibilityElement()
            .accessibilityLabel(model.text(.volume))
            .accessibilityValue("\(Int((model.activeVolume * 100).rounded()))%")
            .accessibilityAdjustableAction { direction in
                model.setVolume(model.activeVolume + (direction == .increment ? 0.05 : -0.05))
            }
            .help("\(model.text(.volume))  \(Int((model.activeVolume * 100).rounded()))%")
        }
    }
}
