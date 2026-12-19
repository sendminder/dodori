import MediaPlayer

/// Register only after playback starts, so opening the library doesn't take
/// the system's media keys away from another application.
@MainActor
final class MediaControls {
    private weak var model: DodoriModel?
    private var registrations: [(MPRemoteCommand, Any)] = []
    private let info = MPNowPlayingInfoCenter.default()

    init(model: DodoriModel) {
        self.model = model
        let center = MPRemoteCommandCenter.shared()
        bind(center.togglePlayPauseCommand) { $0.togglePlay() }
        bind(center.playCommand) { if !$0.isPlaying { $0.togglePlay() } }
        bind(center.pauseCommand) { $0.pause() }
        bind(center.nextTrackCommand) { $0.next() }
        bind(center.previousTrackCommand) { $0.previous() }
        let seek = center.changePlaybackPositionCommand
        seek.isEnabled = true
        let target = seek.addTarget { [weak model] event in
            guard let event = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            let time = event.positionTime
            DispatchQueue.main.async { model?.seek(to: time) }
            return .success
        }
        registrations.append((seek, target))
    }

    private func bind(_ command: MPRemoteCommand, _ action: @escaping @MainActor (DodoriModel) -> Void) {
        command.isEnabled = true
        let token = command.addTarget { [weak model] _ in
            DispatchQueue.main.async { if let model { action(model) } }
            return .success
        }
        registrations.append((command, token))
    }

    func update() {
        guard let model, let song = model.current else {
            info.nowPlayingInfo = nil
            info.playbackState = .stopped
            return
        }
        info.nowPlayingInfo = [
            MPMediaItemPropertyTitle: song.title,
            MPMediaItemPropertyArtist: model.text.artist(of: song),
            MPMediaItemPropertyAlbumTitle: song.album,
            MPMediaItemPropertyPlaybackDuration: model.duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: model.elapsed,
            MPNowPlayingInfoPropertyPlaybackRate: model.isPlaying ? 1.0 : 0.0
        ]
        info.playbackState = model.isPlaying ? .playing : .paused
    }

    func stop() {
        for (command, token) in registrations { command.removeTarget(token) }
        registrations.removeAll()
        info.playbackState = .stopped
        info.nowPlayingInfo = nil
    }
}
