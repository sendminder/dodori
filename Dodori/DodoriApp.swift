import SwiftUI

@main
struct DodoriApp: App {
    @NSApplicationDelegateAdaptor(DodoriDelegate.self) private var delegate

    var body: some Scene {
        Window("appName", id: "player") {
            ContentView()
                .environmentObject(delegate.model)
                .background(PlayerWindow(delegate: delegate))
        }
        .defaultSize(width: 1050, height: 690)
        .windowResizability(.contentMinSize)
        .windowStyle(.hiddenTitleBar)
        .commands { DodoriCommands(model: delegate.model) }

        Window("equalizer", id: EqualizerView.windowID) {
            EqualizerView(equalizer: delegate.model.equalizer)
                .environmentObject(delegate.model)
        }
        .windowResizability(.contentSize)
        .windowStyle(.hiddenTitleBar)
        .defaultPosition(.center)
        .commandsRemoved()

        Settings {
            PreferencesView().environmentObject(delegate.model)
        }
        .windowResizability(.contentSize)
        // DodoriCommands supplies the localized ⌘, item. Omit the system-supplied duplicate.
        .commandsRemoved()
        .windowStyle(.hiddenTitleBar)
    }
}

/// Keyboard shortcuts for playback should never intercept input in Settings or a file panel.
private struct PlayerWindow: NSViewRepresentable {
    let delegate: DodoriDelegate

    final class Anchor: NSView {
        weak var delegate: DodoriDelegate?
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            delegate?.playerWindow = window
        }
    }

    func makeNSView(context: Context) -> Anchor {
        let view = Anchor()
        view.delegate = delegate
        return view
    }

    func updateNSView(_ view: Anchor, context: Context) {}
}

@MainActor
final class DodoriDelegate: NSObject, NSApplicationDelegate {
    let model = DodoriModel(defaults: .standard)
    weak var playerWindow: NSWindow?
    private var keyboard: Any?
    private var media: MediaControls?

    func applicationDidFinishLaunching(_ notification: Notification) {
        keyboard = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            return self.handle(event) ? nil : event
        }
        model.playbackChanged = { [weak self] in
            guard let self else { return }
            if self.model.isPlaying, self.media == nil { self.media = MediaControls(model: self.model) }
            self.media?.update()
        }
        NSApp.activate(ignoringOtherApps: true)
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        model.importFiles(urls.filter(\.isFileURL), to: .library, play: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func applicationWillTerminate(_ notification: Notification) {
        if let keyboard { NSEvent.removeMonitor(keyboard) }
        media?.stop()
        model.shutdown()
    }

    private func handle(_ event: NSEvent) -> Bool {
        guard model.editor == nil, let window = NSApp.keyWindow, window == playerWindow,
              !(window is NSPanel), window.attachedSheet == nil, !(window.firstResponder is NSTextView)
        else { return false }
        let modifiers = event.modifierFlags.intersection([.command, .shift, .option, .control])
        if modifiers == .command, event.keyCode == 0 {
            model.selection = Set(model.visibleIDs)
            return true
        }
        guard modifiers.isEmpty else { return false }
        switch event.keyCode {
        case 49: if !event.isARepeat { model.togglePlay() }
        case 123: model.seek(to: model.elapsed - model.seekStep)
        case 124: model.seek(to: model.elapsed + model.seekStep)
        case 125: model.setVolume(model.activeVolume - 0.05)
        case 126: model.setVolume(model.activeVolume + 0.05)
        case 0: if !event.isARepeat { model.markA() }       // A
        case 11: if !event.isARepeat { model.markB() }      // B
        case 53:
            if model.markers.a != nil { model.clearLoop() }
            else { model.clearSelection(); model.search = ""; model.dismissNotice() }
        case 36, 76:
            guard let id = model.visibleIDs.first(where: model.selection.contains) else { return false }
            model.playSong(id)
        case 51, 117:
            guard !model.selection.isEmpty else { return false }
            model.requestRemoval(model.selection)
        default: return false
        }
        return true
    }
}

private struct DodoriCommands: Commands {
    @ObservedObject var model: DodoriModel
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        CommandGroup(replacing: .appSettings) {
            SettingsLink { Text(model.text(.settings) + "…") }
                .keyboardShortcut(",", modifiers: .command)
        }
        CommandGroup(replacing: .newItem) {
            Button(model.text(.addMusic) + "…", action: model.chooseFiles).keyboardShortcut("o")
            Button(model.text(.newPlaylist) + "…") { model.editor = .newPlaylist([]) }.keyboardShortcut("n")
            Divider()
            Button(model.text(.search)) { model.focusSearch += 1 }.keyboardShortcut("f")
        }
        CommandMenu(model.text(.playback)) {
            Button(model.isPlaying ? model.text(.pause) : model.text(.play), action: model.togglePlay).disabled(!model.canPlay)
            Button(model.text(.previous), action: model.previous).keyboardShortcut(.leftArrow, modifiers: .command)
            Button(model.text(.next), action: model.next).keyboardShortcut(.rightArrow, modifiers: .command)
            Divider()
            Toggle(model.text(.shuffle), isOn: Binding(get: { model.queue.shuffled }, set: { _ in model.toggleShuffle() }))
                .keyboardShortcut("s")
            Button(model.text(.cycleRepeat)) { model.setRepeatMode(model.repeatMode.next) }.keyboardShortcut("r")
            Picker(model.text(.repeatMenu), selection: Binding(get: { model.repeatMode }, set: model.setRepeatMode)) {
                ForEach(RepeatMode.allCases, id: \.self) { Text(model.text($0.labelKey)).tag($0) }
            }
            Divider()
            Button(model.text(.markA), action: model.markA).disabled(model.currentID == nil)
            Button(model.text(.markB), action: model.markB).disabled(model.currentID == nil)
            Button(model.text(.clearLoop), action: model.clearLoop).disabled(model.markers.a == nil)
            Divider()
            Button(model.text(.equalizer) + "…") { openWindow(id: EqualizerView.windowID) }
                .keyboardShortcut("e", modifiers: [.command, .option])
            Button(model.activeVolume == 0 ? model.text(.unmute) : model.text(.mute), action: model.toggleMute)
                .keyboardShortcut("m", modifiers: [.shift, .command])
        }
        CommandGroup(replacing: .help) {
            Button(model.text(.keyboardShortcuts)) { model.editor = .shortcuts }.keyboardShortcut("/")
        }
    }
}
