import SwiftUI

struct EditorView: View {
    @EnvironmentObject private var model: DodoriModel
    let editor: Editor
    @State private var name = ""
    @FocusState private var focusName: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            switch editor {
            case .newPlaylist(let songs):
                nameEditor(title: model.text(.newPlaylist), action: model.text(.create), editing: nil) {
                    model.createPlaylist(name, songs: songs)
                }
            case .rename(let list):
                nameEditor(title: model.text(.renamePlaylist), action: model.text(.rename), editing: list) {
                    model.rename(list.id, to: name)
                }
            case .delete(let list):
                confirm(model.text(.confirmDelete), details: model.text(.deleteDetails, list.name), action: model.text(.delete)) {
                    model.deletePlaylist(list.id)
                }
            case .remove(let ids):
                confirm(model.text(.confirmRemove, model.text.songs(ids.count)), details: model.text(.removeDetails), action: model.text(.remove)) {
                    model.remove(ids, from: .library)
                }
            case .shortcuts:
                shortcuts
            }
        }
        .foregroundStyle(Ink.white)
        .padding(26)
        .frame(width: 452)
        .background(Ink.player)
        .preferredColorScheme(.dark)
        .tint(Ink.accent)
    }

    @ViewBuilder private func nameEditor(title: String, action: String, editing: Playlist?, save: @escaping () -> Void) -> some View {
        let valid = model.library.canNamePlaylist(name, except: editing?.id)
        Text(title).font(.system(size: 19, weight: .bold))
        VStack(alignment: .leading, spacing: 8) {
            TextField(model.text(.playlistName), text: $name)
                .textFieldStyle(.plain)
                .font(.system(size: 14))
                .padding(11).background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(focusName ? Ink.accent : Ink.line))
                .focused($focusName)
                .onAppear { name = editing?.name ?? ""; focusName = true }
                .onSubmit { if valid { save(); close() } }
            if !valid && name.nilIfEmpty != nil {
                Text(model.text(.nameTaken)).font(.system(size: 12)).foregroundStyle(Ink.danger)
            }
        }
        HStack(spacing: 9) {
            Spacer()
            cancel
            Button(action) { save(); close() }
                .buttonStyle(ActionStyle())
                .keyboardShortcut(.defaultAction).disabled(!valid)
        }
    }

    @ViewBuilder private func confirm(_ title: String, details: String, action: String, perform: @escaping () -> Void) -> some View {
        Text(title).font(.system(size: 18, weight: .bold))
        Text(details).foregroundStyle(Ink.secondary).font(.system(size: 13.5)).lineSpacing(3)
            .fixedSize(horizontal: false, vertical: true)
        HStack(spacing: 9) {
            Spacer()
            cancel
            Button(action) { perform(); close() }.buttonStyle(ActionStyle(destructive: true))
        }
    }

    private var cancel: some View {
        Button(action: close) { Text(model.text(.cancel)).frame(minWidth: 60, minHeight: 33) }
            .buttonStyle(HoverStyle()).keyboardShortcut(.cancelAction)
    }

    private var shortcuts: some View {
        VStack(spacing: 7) {
            HStack {
                Text(model.text(.keyboardShortcuts)).font(.system(size: 19, weight: .bold))
                Spacer()
                IconButton(symbol: "xmark", label: model.text(.close), size: 12, action: close)
                    .keyboardShortcut(.cancelAction)
            }
            .padding(.bottom, 8)
            shortcut(model.text(.addFileOrFolder), "⌘ O")
            shortcut(model.text(.newPlaylist), "⌘ N")
            shortcut(model.text(.search), "⌘ F")
            shortcut(model.text(.settings), "⌘ ,")
            shortcut(model.text(.playSelection), "Return")
            shortcut(model.text(.removeSelection), "Delete")
            Divider()
            shortcut(model.text(.playPause), "Space")
            shortcut(model.text(.previousNext), "⌘ ←", "⌘ →")
            shortcut(model.text(.seekShortcut, model.text(.seconds, String(model.preferences.skip.rawValue))), "←", "→")
            shortcut(model.text(.adjustVolume), "↓", "↑")
            shortcut(model.text(.equalizer), "⌥ ⌘ E")
            shortcut(model.text(.shuffle), "⌘ S")
            shortcut(model.text(.repeatShortcut), "⌘ R")
            Divider()
            shortcut(model.text(.loopShortcut), "A", "B")
            shortcut(model.text(.waveformShortcut), model.text(.shiftDrag))
            shortcut(model.text(.clearLoop), "Esc")
        }
    }

    private func shortcut(_ text: String, _ keys: String...) -> some View {
        HStack(spacing: 6) {
            Text(text).font(.system(size: 13)).foregroundStyle(Ink.secondary)
            Spacer()
            ForEach(keys, id: \.self) { KeyCap(text: $0) }
        }
    }

    private func close() { model.editor = nil }
}
