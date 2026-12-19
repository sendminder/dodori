import AppKit
import Combine
import UniformTypeIdentifiers

enum Editor: Identifiable {
    case newPlaylist([UUID])
    case rename(Playlist)
    case delete(Playlist)
    case remove(Set<UUID>)
    case shortcuts

    var id: String {
        switch self {
        case .newPlaylist: "create"
        case .rename: "rename"
        case .delete: "delete"
        case .remove: "remove"
        case .shortcuts: "keys"
        }
    }
}

@MainActor final class PlaybackClock: ObservableObject {
    @Published var seconds = 0.0
}

@MainActor final class DodoriModel: ObservableObject {
    @Published private(set) var library: Library
    @Published private(set) var collection: CollectionID
    @Published private(set) var queue = PlayQueue()
    @Published private(set) var currentID: UUID?
    @Published private(set) var unavailable: Set<UUID> = []
    @Published private(set) var isPlaying = false
    // Only the scrubber subscribes to this clock, never the entire library.
    let clock = PlaybackClock()
    let equalizer: Equalizer
    private(set) var elapsed: Double {
        get { clock.seconds }
        set { clock.seconds = newValue }
    }
    @Published private(set) var duration: Double
    @Published private(set) var markers = Markers()
    @Published private(set) var repeatMode: RepeatMode
    @Published private(set) var volume: Float
    @Published private(set) var muted: Bool
    @Published private(set) var waveform: [Float] = []
    @Published private(set) var notice: String?
    @Published private var progress: (current: Int, total: Int)?
    @Published private(set) var text: Messages
    @Published var preferences: Preferences {
        didSet {
            guard oldValue != preferences else { return }
            preferences.save(to: defaults)
            if preferences.language != oldValue.language { refreshLanguage() }
            if preferences.rememberPosition != oldValue.rememberPosition { saveSoon() }
        }
    }
    @Published var search = ""
    @Published var selection = Set<UUID>()
    @Published var editor: Editor?
    @Published var focusSearch = 0
    @Published var revealSong: UUID?

    private let defaults: UserDefaults?
    private let storage: Storage?
    private var player: PlaybackEngine?
    private var anchor: UUID?
    private var timer: Task<Void, Never>?
    private var analysis: Task<Void, Never>?
    private var notification: Task<Void, Never>?
    private var saving: Task<Void, Never>?
    private var importing: Task<Void, Never>?
    private var pendingImports: [(urls: [URL], target: CollectionID, play: Bool)] = []
    private var canWrite = true
    var playbackChanged: (() -> Void)?

    init(storage: Storage? = .application, state: SavedState? = nil, player: PlaybackEngine? = nil,
         defaults: UserDefaults? = nil) {
        let upgrading = storage.map { FileManager.default.fileExists(atPath: $0.url.path) } ?? false
        let prefs = Preferences(defaults: defaults, upgrading: upgrading)
        self.defaults = defaults
        equalizer = Equalizer(defaults: defaults)
        preferences = prefs
        text = Messages(prefs.language)
        self.storage = storage
        var saved = state ?? SavedState()
        var warning: MessageKey?
        if let storage, state == nil {
            do { saved = try storage.read() }
            catch {
                do {
                    try storage.backUpUnreadableFile()
                    warning = .libraryBackup
                } catch {
                    canWrite = false
                    warning = .saveDisabled
                }
            }
        }
        library = saved.library
        collection = saved.library.contains(saved.selected) ? saved.selected : .library
        let source = saved.library.contains(saved.source) ? saved.source : CollectionID.library
        let current = saved.current.flatMap { saved.library.songs[$0] }
        currentID = current?.id
        duration = current?.duration ?? 0
        volume = min(1, max(0, saved.volume))
        muted = saved.muted
        repeatMode = saved.repeatMode
        elapsed = prefs.rememberPosition ? min(max(saved.position, 0), current?.duration ?? 0) : 0
        queue.reset(library.ids(in: source), from: source, shuffled: saved.shuffle, current: currentID)
        self.player = player.map(connect)
        equalizer.onChange = { [weak self] settings in self?.player?.setEqualizer(settings) }
        if let warning { notify(warning, seconds: 8) }
        if let current { loadWaveform(for: current) }
    }

    var seekStep: Double { Double(preferences.skip.rawValue) }
    var importProgress: String? {
        guard let progress else { return nil }
        return progress.total == 0 ? text(.scanning)
            : text(.importing, String(progress.current), String(progress.total))
    }

    func name(of collection: CollectionID) -> String { text.name(of: collection, in: library) }

    func refreshLanguage() {
        text = Messages(preferences.language)
        dismissNotice()
        playbackChanged?()
    }

    var current: Song? { currentID.flatMap { library.songs[$0] } }
    var visibleIDs: [UUID] {
        let ids = library.ids(in: collection)
        guard let query = search.nilIfEmpty else { return ids }
        return ids.filter { library.songs[$0]?.matches(query) == true }
    }
    var activeVolume: Float { muted ? 0 : volume }
    var canPlay: Bool { currentID != nil || !library.ids(in: collection).isEmpty }

    private var state: SavedState {
        SavedState(library: library, selected: collection, source: queue.source,
                   current: currentID, position: preferences.rememberPosition ? elapsed : 0,
                   volume: volume, muted: muted,
                   repeatMode: repeatMode, shuffle: queue.shuffled)
    }

    func saveSoon() {
        guard canWrite, let storage else { return }
        saving?.cancel()
        saving = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(350))
            guard !Task.isCancelled, let self else { return }
            storage.save(self.state) { [weak self] reason in
                guard let self else { return }
                self.notify(self.text(.saveFailed, reason), seconds: 6)
            }
        }
    }

    func shutdown() {
        equalizer.flush()
        importing?.cancel()
        analysis?.cancel()
        saving?.cancel()
        timer?.cancel()
        player?.close()
        if canWrite {
            do { try storage?.flush(state) }
            catch { NSLog("Dodori save failed: %@", error.localizedDescription) }
        }
    }

    func notify(_ key: MessageKey, seconds: Int = 3) { notify(text(key), seconds: seconds) }

    func notify(_ text: String, seconds: Int = 3) {
        notification?.cancel()
        notice = text
        notification = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            if !Task.isCancelled { self?.notice = nil }
        }
    }

    func dismissNotice() { notification?.cancel(); notice = nil }

    // MARK: - Library navigation and editing

    func show(_ destination: CollectionID) {
        guard library.contains(destination) else { return }
        collection = destination
        search = ""
        clearSelection()
        saveSoon()
    }

    func select(_ id: UUID, modifiers: NSEvent.ModifierFlags = []) {
        let ids = visibleIDs
        if modifiers.contains(.shift), let anchor,
           let first = ids.firstIndex(of: anchor), let last = ids.firstIndex(of: id) {
            let range = Set(ids[min(first, last)...max(first, last)])
            selection = modifiers.contains(.command) ? selection.union(range) : range
        } else {
            if modifiers.contains(.command) {
                if !selection.insert(id).inserted { selection.remove(id) }
            } else { selection = [id] }
            anchor = id
        }
    }

    func clearSelection() { selection = []; anchor = nil }

    func group(for id: UUID) -> [UUID] {
        selection.contains(id) ? visibleIDs.filter(selection.contains) : [id]
    }

    func showCurrent() {
        guard let currentID else { return }
        show(queue.ids.contains(currentID) ? queue.source : .library)
        select(currentID)
        revealSong = currentID
    }

    private func libraryChanged() {
        selection.formIntersection(visibleIDs)
        if !library.contains(queue.source) {
            queue.reset(library.order, from: .library, shuffled: queue.shuffled, current: currentID)
        } else {
            queue.reconcile(with: library.ids(in: queue.source))
        }
        saveSoon()
    }

    func createPlaylist(_ name: String, songs: [UUID]) {
        if let id = library.createPlaylist(name, including: songs) {
            show(.playlist(id))
            libraryChanged()
        }
    }

    func rename(_ id: UUID, to name: String) {
        library.renamePlaylist(id, to: name)
        libraryChanged()
    }

    func deletePlaylist(_ id: UUID) {
        library.deletePlaylist(id)
        if collection == .playlist(id) { show(.library) }
        libraryChanged()
    }

    func toggleFavorite(_ id: UUID) {
        if library.favorites.contains(id) { library.remove([id], from: .favorites) }
        else { library.add([id], to: .favorites) }
        libraryChanged()
    }

    func add(_ ids: [UUID], to target: CollectionID) {
        let count = library.add(ids, to: target)
        libraryChanged()
        notify(count > 0 ? text(.addedTo, text.songs(count), name(of: target)) : text(.alreadyAdded))
    }

    func move(_ ids: [UUID], before destination: UUID?) {
        guard let id = collection.playlistID, search.nilIfEmpty == nil else { return }
        library.move(Set(ids), in: id, before: destination)
        libraryChanged()
    }

    func requestRemoval(_ ids: Set<UUID>) {
        guard !ids.isEmpty else { return }
        if collection == .library { editor = .remove(ids) }
        else { remove(ids, from: collection) }
    }

    func remove(_ ids: Set<UUID>, from source: CollectionID) {
        let removedCurrent = currentID.map(ids.contains) == true && source == .library
        if removedCurrent {
            pause()
            player?.close()
            currentID = nil
            markers = Markers()
            duration = 0
            elapsed = 0
            waveform = []
            analysis?.cancel()
            playbackChanged?()
        }
        library.remove(ids, from: source)
        if source == .library { unavailable.subtract(ids) }
        libraryChanged()
    }

    // MARK: - Import

    func chooseFiles() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowedContentTypes = MediaReader.types + [.folder]
        panel.prompt = text(.add)
        panel.message = text(.chooseFiles)
        let target = collection
        panel.begin { [weak self] result in
            if result == .OK { self?.importFiles(panel.urls, to: target) }
        }
    }

    func importFiles(_ urls: [URL], to target: CollectionID, play: Bool = false) {
        guard !urls.isEmpty else { return }
        pendingImports.append((urls, target, play))
        guard importing == nil else { return }
        importing = Task { [weak self] in
            guard let self else { return }
            while !self.pendingImports.isEmpty, !Task.isCancelled {
                let batch = self.pendingImports.removeFirst()
                await self.processImport(batch.urls, to: batch.target, play: batch.play)
            }
            self.progress = nil
            self.importing = nil
        }
    }

    #if DODORI_TESTS
    func waitForImports() async { await importing?.value }
    #endif

    func cancelImport() {
        pendingImports.removeAll()
        importing?.cancel()
    }

    private func processImport(_ urls: [URL], to target: CollectionID, play: Bool) async {
        dismissNotice()
        progress = (0, 0)
        let scanner = Task.detached(priority: .userInitiated) { MediaReader.scan(urls) }
        let scan = await withTaskCancellationHandler(operation: { await scanner.value },
                                                     onCancel: { scanner.cancel() })
        guard !Task.isCancelled else { return }
        let existing = Dictionary(library.songs.values.map { ($0.url, $0) }, uniquingKeysWith: { a, _ in a })
        let prior = Set(library.ids(in: target))
        var shouldStart = play || (preferences.playOnFirstImport && library.order.isEmpty && currentID == nil)
        var failures = scan.failed
        var added = 0
        var batch: [Song] = []
        for (index, url) in scan.urls.enumerated() {
            if Task.isCancelled { return }
            if let song = existing[url] {
                batch.append(song)
            } else {
                do { batch.append(try await MediaReader.song(at: url)) }
                catch { failures += 1 }
            }
            if shouldStart || batch.count >= 64 || index == scan.urls.count - 1 {
                guard !Task.isCancelled else { return }
                let destination = library.contains(target) ? target : .library
                let ids = library.insert(batch, into: destination)
                batch.removeAll(keepingCapacity: true)
                unavailable.subtract(ids)
                added += ids.filter { !prior.contains($0) }.count
                if collection == destination, added > 0 { search = "" }
                libraryChanged()
                if shouldStart, let first = ids.first {
                    shouldStart = false
                    show(destination)
                    playSong(first)
                }
            }
            if index % 8 == 0 {
                progress = (index + 1, scan.urls.count)
            }
        }
        if failures > 0 {
            notify(text(.partialImport, text.songs(added), String(failures)), seconds: 5)
        } else if scan.urls.isEmpty {
            notify(.noFiles)
        } else if added == 0 {
            notify(.alreadyAdded)
        } else {
            notify(text(.imported, text.songs(added)))
        }
    }

    func locate(_ id: UUID) {
        guard let song = library.songs[id] else { return }
        let panel = NSOpenPanel()
        panel.allowedContentTypes = MediaReader.types
        panel.message = text(.locateFile, song.title)
        panel.prompt = text(.relink)
        panel.begin { [weak self] result in
            guard result == .OK, let url = panel.url else { return }
            Task { @MainActor [weak self] in
                guard let self, let replacement = try? await MediaReader.song(at: url.standardizedFileURL.resolvingSymlinksInPath())
                else { self?.notify(.unreadableFile); return }
                guard self.library.relink(id, with: replacement) else {
                    self.notify(.linkedElsewhere)
                    return
                }
                self.unavailable.remove(id)
                if self.currentID == id {
                    self.pause()
                    self.player?.close()
                    self.setCurrent(id)
                }
                self.libraryChanged()
                self.notify(.relinked)
            }
        }
    }
}

extension DodoriModel {
    // MARK: - Playback

    private func setCurrent(_ id: UUID) {
        guard let song = library.songs[id] else { return }
        currentID = id
        elapsed = 0
        duration = song.duration
        markers = Markers()
        loadWaveform(for: song)
    }

    private func loadWaveform(for song: Song) {
        analysis?.cancel()
        waveform = []
        analysis = Task { [weak self] in
            let work = Task.detached(priority: .utility) { try? MediaReader.waveform(at: song.url) }
            let values = await withTaskCancellationHandler(operation: { await work.value },
                                                           onCancel: { work.cancel() })
            guard !Task.isCancelled, self?.currentID == song.id else { return }
            self?.waveform = values ?? []
            if values == nil && !FileManager.default.isReadableFile(atPath: song.url.path) {
                self?.unavailable.insert(song.id)
            }
        }
    }

    private func connect(_ engine: PlaybackEngine) -> PlaybackEngine {
        engine.setEqualizer(equalizer.state)
        engine.onFinish = { [weak self] in self?.finished() }
        engine.onDeviceChange = { [weak self] in
            guard let self else { return }
            self.isPlaying = false
            self.timer?.cancel()
            self.player?.pause()
            self.playbackChanged?()
            self.notify(.deviceChanged)
        }
        return engine
    }

    private enum StartResult { case playing, fileError, outputError }

    @discardableResult
    private func start() -> StartResult {
        guard let song = current else { return .fileError }
        timer?.cancel()
        isPlaying = false
        if player == nil && PlaybackEngine.isAvailable { player = connect(PlaybackEngine()) }
        guard let player else {
            notify(.noDevice, seconds: 5)
            return .outputError
        }
        if player.url != song.url {
            do {
                try player.open(song.url)
                duration = player.duration
                unavailable.remove(song.id)
            } catch {
                player.close()
                unavailable.insert(song.id)
                notify(text(.cantPlay, song.title), seconds: 6)
                playbackChanged?()
                return .fileError
            }
        }
        player.volume = activeVolume
        do {
            let range = markers.playbackRange(mode: repeatMode, duration: duration)
            elapsed = try player.play(from: elapsed, loop: range)
        } catch {
            player.pause()
            notify(.audioFailed, seconds: 5)
            playbackChanged?()
            return .outputError
        }
        isPlaying = true
        timer = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(33))
                guard !Task.isCancelled, let self, self.isPlaying else { return }
                self.elapsed = player.position
            }
        }
        playbackChanged?()
        saveSoon()
        return .playing
    }

    func playSong(_ id: UUID) {
        guard library.songs[id] != nil else { return }
        queue.reset(library.ids(in: collection), from: collection, shuffled: queue.shuffled, current: id)
        setCurrent(id)
        start()
    }

    func playCollection() {
        let ids = visibleIDs
        guard let first = queue.shuffled ? ids.randomElement() : ids.first else { return }
        playSong(first)
    }

    func togglePlay() {
        if isPlaying { pause() }
        else if currentID != nil { start() }
        else if let id = visibleIDs.first(where: selection.contains) { playSong(id) }
        else { playCollection() }
    }

    func pause() {
        guard isPlaying else { return }
        timer?.cancel()
        if let player {
            elapsed = player.position
            player.pause()
        }
        isPlaying = false
        playbackChanged?()
        saveSoon()
    }

    private func finished() {
        isPlaying = false
        timer?.cancel()
        elapsed = 0
        var tried = Set<UUID>()
        // A disconnected drive may invalidate an entire queue. Try each song at most once.
        while let id = queue.next(after: currentID, repeatMode: repeatMode, manual: false),
              tried.insert(id).inserted {
            setCurrent(id)
            if start() != .fileError { return }
        }
        playbackChanged?()
        saveSoon()
    }

    func next() {
        guard currentID != nil else { playCollection(); return }
        guard let id = queue.next(after: currentID, repeatMode: repeatMode, manual: true) else {
            playCollection()
            return
        }
        setCurrent(id)
        start()
    }

    func previous() {
        guard currentID != nil else { playCollection(); return }
        if elapsed - (markers.a ?? 0) > 3 {
            seek(to: markers.range?.lowerBound ?? 0)
        } else if let id = queue.previous(before: currentID) {
            setCurrent(id)
            start()
        } else { seek(to: 0) }
    }

    func seek(to seconds: Double) {
        guard duration > 0, seconds.isFinite else { return }
        if let range = markers.range {
            elapsed = range.contains(seconds) ? seconds : range.lowerBound
        } else {
            elapsed = min(max(0, seconds), duration)
        }
        if isPlaying && elapsed == duration {
            player?.pause()
            finished()
        } else if isPlaying { start() }
        else { playbackChanged?(); saveSoon() }
    }

    func setVolume(_ value: Float) {
        volume = max(0, min(value, 1))
        muted = false
        player?.volume = activeVolume
        saveSoon()
    }

    func toggleMute() {
        if volume == 0 { setVolume(0.5); return }
        muted.toggle()
        player?.volume = activeVolume
        saveSoon()
    }

    func toggleShuffle() {
        queue.reset(library.ids(in: queue.source), from: queue.source, shuffled: !queue.shuffled, current: currentID)
        saveSoon()
    }

    func setRepeatMode(_ mode: RepeatMode) {
        let reschedule = repeatMode == .one || mode == .one || markers.range != nil
        repeatMode = mode
        markers = Markers()
        if reschedule && isPlaying { start() }
        notify(mode.labelKey, seconds: 2)
        saveSoon()
    }

    func markA() {
        guard currentID != nil else { return }
        let previous = markers.range
        let position = isPlaying ? player?.position ?? elapsed : elapsed
        guard markers.markA(at: position, duration: duration) else {
            notify(.invalidA)
            return
        }
        if previous != nil && isPlaying { start() }
        notify(text(.pointA, text.preciseTime(position)))
    }

    func markB() {
        guard currentID != nil else { return }
        setLoop(from: markers.a ?? 0, to: isPlaying ? player?.position ?? elapsed : elapsed)
    }

    func setLoop(from start: Double, to end: Double) {
        guard markers.setRange(from: start, to: end, duration: duration) else {
            notify(.invalidB)
            return
        }
        seek(to: start)
        notify("\(text(.loop))  \(text.preciseTime(start)) – \(text.preciseTime(end))")
    }

    func clearLoop() {
        let looping = markers.range != nil
        markers = Markers()
        if looping && isPlaying { start() }
        dismissNotice()
    }
}
