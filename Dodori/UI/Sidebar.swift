import SwiftUI

struct Sidebar: View {
    @EnvironmentObject private var model: DodoriModel
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                BrandMark()
                Text(model.text(.appName))
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .tracking(-0.7)
                    .foregroundStyle(Ink.white)
            }
            .padding(.leading, 12)
            .padding(.top, 44)
            .padding(.bottom, 30)

            Text(model.text(.library)).sectionLabel()
            VStack(spacing: 3) {
                NavigationItem(destination: .library, symbol: "music.note.house", count: model.library.order.count)
                NavigationItem(destination: .favorites, symbol: "heart", count: model.library.favorites.count)
            }.padding(.top, 8)

            Rectangle().fill(Ink.line).frame(height: 1).padding(.horizontal, 11).padding(.vertical, 19)
            HStack(spacing: 3) {
                Text(model.text(.playlists)).sectionLabel().lineLimit(1).minimumScaleFactor(0.9)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if !model.library.playlists.isEmpty {
                    IconButton(symbol: "plus", label: model.text(.newPlaylist) + "  ⌘N", size: 13, side: 23) {
                        model.editor = .newPlaylist([])
                    }.padding(.trailing, 6)
                }
            }
            .frame(height: 21)

            if model.library.playlists.isEmpty {
                Button { model.editor = .newPlaylist([]) } label: {
                    HStack(spacing: 11) {
                        Image(systemName: "plus.circle").font(.system(size: 15)).frame(width: 19)
                        Text(model.text(.newPlaylist)).font(.system(size: 13, weight: .medium))
                            .lineLimit(1).minimumScaleFactor(0.88)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(.horizontal, 11).frame(height: 36)
                    .foregroundStyle(Ink.secondary)
                }
                .help(model.text(.newPlaylist) + "  ⌘N")
                .buttonStyle(HoverStyle())
                .padding(.top, 5)
                Spacer()
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 2) {
                            ForEach(model.library.playlists) { playlist in
                                NavigationItem(destination: .playlist(playlist.id), symbol: "music.note.list",
                                               count: playlist.songIDs.count)
                                    .contextMenu { PlaylistActions(playlist: playlist) }
                                    .id(playlist.id)
                            }
                        }
                    }
                    .onChange(of: model.collection, initial: true) { _, destination in
                        if let id = destination.playlistID { proxy.scrollTo(id) }
                    }
                }
                .padding(.top, 6)
            }
            VStack(spacing: 1) {
                Button { model.editor = .shortcuts } label: {
                    utility("keyboard", .shortcuts, "⌘ /")
                }
                SettingsLink {
                    utility("gearshape", .settings, "⌘ ,")
                }
            }
            .buttonStyle(HoverStyle())
            .padding(.bottom, 13)
            .padding(.top, 8)
        }
        .padding(.horizontal, 13)
        .background(Ink.sidebar)
        .overlay(alignment: .trailing) { Rectangle().fill(Ink.line).frame(width: 1) }
    }

    private func utility(_ symbol: String, _ title: MessageKey, _ shortcut: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: symbol).font(.system(size: 15)).frame(width: 19)
            Text(model.text(title)).font(.system(size: 12.5, weight: .medium))
                .lineLimit(1).minimumScaleFactor(0.9)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(shortcut).font(.system(size: 11, weight: .medium)).fixedSize()
        }
        .foregroundStyle(Ink.secondary)
        .padding(.horizontal, 11)
        .frame(height: 33)
        .help(model.text(title) + "  " + shortcut)
    }
}

private extension Text {
    func sectionLabel() -> some View {
        self.font(.system(size: 11.5, weight: .semibold))
            .foregroundStyle(Ink.muted)
            .padding(.leading, 12)
    }
}

private struct NavigationItem: View {
    @EnvironmentObject private var model: DodoriModel
    let destination: CollectionID
    let symbol: String
    let count: Int
    @State private var targeted = false
    private var selected: Bool { model.collection == destination }

    var body: some View {
        Button {
            NSApp.keyWindow?.makeFirstResponder(nil)
            model.show(destination)
        } label: {
            HStack(spacing: 0) {
                Image(systemName: symbol)
                    .symbolVariant(selected ? .fill : .none)
                    .font(.system(size: 15, weight: .medium)).frame(width: 19)
                    .padding(.trailing, 11)
                Text(model.name(of: destination))
                    .font(.system(size: 13.5, weight: selected ? .semibold : .medium))
                    .lineLimit(1).minimumScaleFactor(destination.playlistID == nil ? 0.86 : 1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if count > 0 {
                    Text("\(count)")
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(selected ? Ink.accent : Ink.muted)
                        .fixedSize()
                        .padding(.leading, 5)
                }
            }
            .foregroundStyle(selected || targeted ? Ink.accent : Ink.white.opacity(0.85))
            .padding(.horizontal, 11)
            .frame(height: 37)
            .background(selected || targeted ? Ink.active : .clear, in: RoundedRectangle(cornerRadius: 8))
            .overlay { if targeted { RoundedRectangle(cornerRadius: 8).strokeBorder(Ink.accent, lineWidth: 1) } }
        }
        .buttonStyle(HoverStyle(radius: 8))
        .help(model.name(of: destination))
        .onDrop(of: destination == .library ? [.fileURL] : [.fileURL, MusicDrop.songType],
                isTargeted: $targeted) { providers in
            if MusicDrop.songs(providers, perform: { model.add($0, to: destination) }) { return true }
            return MusicDrop.files(providers, to: destination, in: model)
        }
    }
}

struct PlaylistActions: View {
    @EnvironmentObject private var model: DodoriModel
    let playlist: Playlist

    var body: some View {
        Button(model.text(.rename) + "…", systemImage: "pencil") { model.editor = .rename(playlist) }
        Divider()
        Button(model.text(.deletePlaylist) + "…", systemImage: "trash", role: .destructive) { model.editor = .delete(playlist) }
    }
}
