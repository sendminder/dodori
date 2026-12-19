import SwiftUI

struct SongList: View {
    @EnvironmentObject private var model: DodoriModel
    @State private var dropAtEnd = false
    private var canReorder: Bool { model.collection.playlistID != nil && model.search.nilIfEmpty == nil }

    var body: some View {
        let ids = model.visibleIDs
        GeometryReader { proxy in
            let columns = Columns(width: proxy.size.width - 60)
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    Text("#").frame(width: 36)
                    Text(model.text(.title)).frame(maxWidth: .infinity, alignment: .leading)
                    Text(model.text(.artist)).frame(width: columns.artist, alignment: .leading)
                    if columns.album > 0 { Text(model.text(.album)).frame(width: columns.album, alignment: .leading) }
                    Color.clear.frame(width: 35)
                    Image(systemName: "clock").font(.system(size: 12))
                        .frame(width: 57, alignment: .trailing)
                    Color.clear.frame(width: 39)
                }
                .frame(height: 31)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(Ink.muted)
                .padding(.horizontal, 30)
                Rectangle().fill(Ink.line).frame(height: 1).padding(.horizontal, 30)
                ScrollViewReader { reader in
                    ScrollView {
                        LazyVStack(spacing: 2) {
                            ForEach(Array(ids.enumerated()), id: \.element) { index, id in
                                if let song = model.library.songs[id] {
                                    SongRow(song: song, number: index + 1, columns: columns,
                                            canReorder: canReorder).id(id)
                                }
                            }
                            Color.clear
                                .frame(height: max(42, proxy.size.height - 50 - CGFloat(ids.count * 58)))
                                .contentShape(Rectangle())
                                .onTapGesture {
                                    model.clearSelection()
                                    NSApp.keyWindow?.makeFirstResponder(nil)
                                }
                                .onDrop(of: canReorder ? [MusicDrop.songType] : [], isTargeted: $dropAtEnd) { items in
                                    MusicDrop.songs(items) { model.move($0, before: nil) }
                                }
                                .overlay(alignment: .top) { if dropAtEnd { Ink.accent.frame(height: 2) } }
                        }
                        .padding(.horizontal, 18)
                        .padding(.top, 7)
                    }
                    .onChange(of: model.collection) { _, _ in
                        if let first = model.visibleIDs.first { reader.scrollTo(first, anchor: .top) }
                    }
                    .onChange(of: model.search) { _, _ in
                        if let first = model.visibleIDs.first { reader.scrollTo(first, anchor: .top) }
                    }
                    .onChange(of: model.revealSong, initial: true) { _, id in
                        if let id {
                            withAnimation(.easeOut(duration: 0.2)) { reader.scrollTo(id, anchor: .center) }
                            model.revealSong = nil
                        }
                    }
                }
            }
        }
    }
}

private struct Columns {
    let artist: CGFloat
    let album: CGFloat

    init(width: CGFloat) {
        artist = width * (width < 690 ? 0.25 : 0.21)
        album = width < 690 ? 0 : width * 0.19
    }
}

private struct SongRow: View {
    @EnvironmentObject private var model: DodoriModel
    let song: Song
    let number: Int
    let columns: Columns
    let canReorder: Bool
    @State private var hovered = false
    @State private var targeted = false

    private var current: Bool { song.id == model.currentID }
    private var selected: Bool { model.selection.contains(song.id) }
    private var missing: Bool { model.unavailable.contains(song.id) }
    private var favorite: Bool { model.library.favorites.contains(song.id) }

    private var rowColor: Color {
        if selected { return Ink.accent.opacity(0.18) }
        if current { return Ink.accent.opacity(hovered ? 0.14 : 0.085) }
        return .white.opacity(hovered ? 0.055 : 0)
    }

    var body: some View {
        HStack(spacing: 0) {
            HStack(spacing: 0) {
                Button(action: play) {
                    ZStack {
                        if missing { Image(systemName: "exclamationmark.circle").foregroundStyle(Ink.danger) }
                        else if hovered {
                            Image(systemName: current && model.isPlaying ? "pause.fill" : "play.fill")
                                .foregroundStyle(Ink.white)
                        } else if current {
                            Image(systemName: model.isPlaying ? "waveform" : "pause.fill")
                                .foregroundStyle(Ink.accent)
                        } else {
                            Text("\(number)").font(.system(size: 12, design: .rounded)).foregroundStyle(Ink.muted)
                        }
                    }
                    .frame(width: 32, height: 32)
                }
                .accessibilityLabel(current && model.isPlaying ? model.text(.pause) : model.text(.play))
                .buttonStyle(HoverStyle()).frame(width: 36)
                HStack(spacing: 11) {
                    AlbumCover(song: song, side: 38)
                    Text(song.title)
                        .foregroundStyle(current ? Ink.accent : Ink.white)
                        .font(.system(size: 13.5, weight: .medium))
                        .help(song.title)
                }
                .padding(.trailing, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
                Text(model.text.artist(of: song)).padding(.trailing, 12).frame(width: columns.artist, alignment: .leading)
                if columns.album > 0 {
                    Text(song.album.nilIfEmpty ?? "—").padding(.trailing, 10).frame(width: columns.album, alignment: .leading)
                }
            }
            .frame(height: 56)
            .contentShape(Rectangle())
            .onTapGesture(count: 2) { model.playSong(song.id) }
            .onTapGesture {
                NSApp.keyWindow?.makeFirstResponder(nil)
                model.select(song.id, modifiers: NSEvent.modifierFlags)
            }
            .onDrag { MusicDrop.provider(model.group(for: song.id)) } preview: {
                HStack(spacing: 8) {
                    AlbumCover(song: song, side: 30)
                    let count = model.group(for: song.id).count
                    Text(count > 1 ? model.text.songs(count) : song.title).lineLimit(1)
                }.padding(9).background(Ink.panel, in: RoundedRectangle(cornerRadius: 8))
            }

            IconButton(symbol: favorite ? "heart.fill" : "heart",
                       label: favorite ? model.text(.removeFavorite) : model.text(.addFavorite), size: 14,
                       color: favorite ? Ink.accent : Ink.muted.opacity(hovered ? 1 : 0.58)) {
                model.toggleFavorite(song.id)
            }.frame(width: 35)
            Text(TimeLabel.clock(song.duration)).monospacedDigit().font(.system(size: 12.5))
                .frame(width: 57, alignment: .trailing)
            Menu { actions } label: {
                Image(systemName: "ellipsis").font(.system(size: 14, weight: .medium))
                    .frame(width: 24, height: 24).contentShape(Rectangle())
            }
            .accessibilityLabel(model.text(.songMenu))
            .menuIndicator(.hidden).menuStyle(.borderlessButton).fixedSize()
            .frame(width: 39, alignment: .trailing)
        }
        .font(.system(size: 13))
        .foregroundStyle(Ink.secondary)
        .lineLimit(1)
        .padding(.horizontal, 12)
        .opacity(missing ? 0.72 : 1)
        .background(rowColor, in: RoundedRectangle(cornerRadius: 9))
        .onHover { hovered = $0 }
        .contextMenu { actions }
        .onDrop(of: canReorder ? [MusicDrop.songType] : [], isTargeted: $targeted) { items in
            MusicDrop.songs(items) { model.move($0, before: song.id) }
        }
        .overlay(alignment: .top) { if targeted { Ink.accent.frame(height: 2) } }
        .accessibilityElement(children: .contain)
    }

    private func play() {
        if current { model.togglePlay() }
        else { model.playSong(song.id) }
    }

    @ViewBuilder private var actions: some View {
        let ids = model.group(for: song.id)
        Button(current && model.isPlaying ? model.text(.pause) : model.text(.play), systemImage: current && model.isPlaying ? "pause.fill" : "play.fill",
               action: play)
        Menu(model.text(.addToPlaylist), systemImage: "text.badge.plus") {
            Button(model.text(.newPlaylist) + "…", systemImage: "plus") { model.editor = .newPlaylist(ids) }
            if !model.library.playlists.isEmpty {
                Divider()
                ForEach(model.library.playlists) { list in
                    Button(list.name) { model.add(ids, to: .playlist(list.id)) }
                        .disabled(Set(ids).isSubset(of: Set(list.songIDs)))
                }
            }
        }
        if model.collection != .favorites && !Set(ids).isSubset(of: model.library.favorites) {
            Button(model.text(.addFavorite), systemImage: "heart") { model.add(ids, to: .favorites) }
        }
        if canReorder {
            Divider()
            Button(model.text(.moveTop), systemImage: "arrow.up.to.line") {
                let moving = Set(ids)
                model.move(ids, before: model.visibleIDs.first { !moving.contains($0) })
            }
            Button(model.text(.moveBottom), systemImage: "arrow.down.to.line") { model.move(ids, before: nil) }
        }
        Divider()
        Button(model.text(.showInFinder), systemImage: "folder") {
            NSWorkspace.shared.activateFileViewerSelecting(ids.compactMap { model.library.songs[$0]?.url })
        }
        if ids.count == 1 {
            Button(model.text(.relinkFile) + "…", systemImage: "link") { model.locate(song.id) }
        }
        Divider()
        Button(removalTitle, systemImage: "minus.circle", role: .destructive) { model.requestRemoval(Set(ids)) }
    }

    private var removalTitle: String {
        switch model.collection {
        case .library: model.text(.removeFromLibrary) + "…"
        case .favorites: model.text(.removeFavorite)
        case .playlist: model.text(.removeFromPlaylist)
        }
    }
}
