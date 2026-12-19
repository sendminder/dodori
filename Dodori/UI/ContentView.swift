import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var model: DodoriModel
    @State private var dropping = false

    var body: some View {
        GeometryReader { bounds in
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    Sidebar().frame(width: 208)
                    VStack(spacing: 0) {
                        LibraryHeader(compact: bounds.size.width < 950)
                        if model.visibleIDs.isEmpty { EmptyLibrary() }
                        else { SongList() }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background {
                        Ink.background.overlay {
                            if model.library.order.isEmpty {
                                RadialGradient(colors: [Color(hex: 0x251e34), Ink.background],
                                               center: UnitPoint(x: 0.5, y: 0.43),
                                               startRadius: 2, endRadius: 350)
                            }
                        }
                    }
                    .overlay {
                        if dropping {
                            RoundedRectangle(cornerRadius: 15, style: .continuous)
                                .fill(Ink.accent.opacity(0.095))
                                .strokeBorder(Ink.accent, style: StrokeStyle(lineWidth: 2, dash: [8, 5]))
                                .padding(12).allowsHitTesting(false)
                        }
                    }
                    .fileDrop(in: model, to: model.collection, targeted: $dropping)
                }
                .overlay(alignment: .bottom) { NotificationsView().padding(.bottom, 14) }
                PlayerBar()
            }
        }
        .background(Ink.background)
        .foregroundStyle(Ink.white)
        .tint(Ink.accent)
        .preferredColorScheme(.dark)
        .navigationTitle(model.text(.appName))
        .ignoresSafeArea()
        .frame(minWidth: 840, minHeight: 555)
        .sheet(item: $model.editor) { editor in
            EditorView(editor: editor).environmentObject(model)
        }
        .environment(\.locale, model.text.locale)
        .onReceive(NotificationCenter.default.publisher(for: NSLocale.currentLocaleDidChangeNotification)) { _ in
            if model.preferences.language == .system { model.refreshLanguage() }
        }
    }
}

private struct LibraryHeader: View {
    @EnvironmentObject private var model: DodoriModel
    @FocusState private var searching: Bool
    let compact: Bool

    var body: some View {
        let ids = model.library.ids(in: model.collection)
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Text(model.name(of: model.collection))
                        .font(.system(size: 26, weight: .bold)).lineLimit(1)
                        .minimumScaleFactor(0.82)
                        .help(model.name(of: model.collection))
                    if let id = model.collection.playlistID, let list = model.library.playlist(id) {
                        Menu { PlaylistActions(playlist: list) } label: {
                            Image(systemName: "ellipsis.circle").font(.system(size: 17))
                                .foregroundStyle(Ink.secondary).frame(width: 25, height: 25)
                        }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                            .accessibilityLabel(model.text(.managePlaylist))
                    }
                }
                if !ids.isEmpty {
                    Text(summary(ids))
                        .font(.system(size: 12, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(Ink.muted)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            HStack(spacing: 7) {
                Image(systemName: "magnifyingglass").foregroundStyle(Ink.muted)
                    .font(.system(size: 13, weight: .medium))
                TextField(model.text(.search), text: $model.search, prompt: Text(model.text(.search)).foregroundStyle(Ink.muted))
                    .textFieldStyle(.plain)
                    .font(.system(size: 13))
                    .focused($searching)
                    .onChange(of: model.search) { _, _ in model.clearSelection() }
                    .onExitCommand { model.search = ""; searching = false }
                    .onSubmit {
                        if let first = model.visibleIDs.first { model.select(first); model.playSong(first) }
                        searching = false
                    }
                if !model.search.isEmpty {
                    Button { model.search = ""; searching = false } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(Ink.muted)
                    }.buttonStyle(.plain).accessibilityLabel(model.text(.clearSearch))
                } else if !searching {
                    Text("⌘F").font(.system(size: 11, weight: .medium)).foregroundStyle(Ink.muted)
                }
            }
            .padding(.horizontal, 11)
            .frame(width: compact && !ids.isEmpty ? 144 : 176, height: 34)
            .background(.white.opacity(0.046), in: RoundedRectangle(cornerRadius: 9))
            .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(searching ? Ink.accent : Ink.line))
            .contentShape(Rectangle()).onTapGesture { searching = true }
            .onChange(of: model.focusSearch) { _, _ in searching = true }
            .onChange(of: model.collection) { _, _ in searching = false }
            if !ids.isEmpty {
                HStack(spacing: 0) {
                    Button(action: model.playCollection) {
                        Image(systemName: "play.fill")
                            .font(.system(size: 13, weight: .bold))
                            .frame(width: 36, height: 34)
                    }
                    .help(model.text(.playList)).accessibilityLabel(model.text(.playList))
                    .disabled(model.visibleIDs.isEmpty)
                    Rectangle().fill(Ink.ink.opacity(0.24)).frame(width: 1, height: 16)
                    Button(action: model.chooseFiles) {
                        HStack(spacing: 5) {
                            Image(systemName: "plus").fontWeight(.bold)
                            Text(model.text(compact ? .add : .addMusic))
                        }
                        .font(.system(size: 12.5, weight: .semibold))
                        .padding(.horizontal, 11).frame(height: 34)
                    }
                    .accessibilityLabel(model.text(.addMusic))
                    .help(model.text(.addMusic) + "  ⌘O")
                }
                .fixedSize().foregroundStyle(Ink.ink)
                .buttonStyle(HoverStyle(radius: 7))
                .background(Ink.accent, in: RoundedRectangle(cornerRadius: 9))
            }
        }
        .padding(.horizontal, 30)
        .padding(.top, 40)
        .padding(.bottom, 21)
        .contentShape(Rectangle())
        .onAppear { DispatchQueue.main.async { searching = false } }
    }

    private func summary(_ ids: [UUID]) -> String {
        if model.search.nilIfEmpty != nil { return model.text(.searchResults, model.text.songs(model.visibleIDs.count)) }
        let seconds = ids.reduce(0.0) { $0 + (model.library.songs[$1]?.duration ?? 0) }
        return "\(model.text.songs(ids.count))  ·  \(model.text.duration(seconds))"
    }
}

private struct EmptyLibrary: View {
    @EnvironmentObject private var model: DodoriModel

    var body: some View {
        GeometryReader { proxy in
            let compact = proxy.size.height < 390
            VStack(spacing: 0) {
                if model.search.nilIfEmpty != nil {
                    placeholder(icon: "magnifyingglass", title: model.text(.noResults), subtitle: model.text(.searchHint))
                    Button(model.text(.clearSearch)) { model.search = "" }.buttonStyle(ActionStyle()).padding(.top, 21)
                } else if model.collection == .favorites {
                    placeholder(icon: "heart", title: model.text(.emptyFavorites), subtitle: model.text(.favoritesHint))
                    Button(model.text(.showAll)) { model.show(.library) }.buttonStyle(ActionStyle()).padding(.top, 21)
                } else {
                    Sleeve()
                        .scaleEffect(compact ? 0.78 : 1)
                        .frame(height: compact ? 146 : 182)
                        .padding(.bottom, compact ? 13 : 24)
                    Text(model.collection == .library ? model.text(.dropMusic) : model.text(.emptyPlaylist))
                        .font(.system(size: compact ? 20 : 23, weight: .bold))
                    Text(model.collection == .library
                         ? model.text(.dropMusicHint)
                         : model.text(.playlistHint))
                        .font(.system(size: 13.5)).foregroundStyle(Ink.secondary)
                        .padding(.top, 8)
                    Button(action: model.chooseFiles) {
                        HStack(spacing: 7) {
                            Image(systemName: "plus").font(.system(size: 14, weight: .bold))
                            Text(model.text(.addMusic)).font(.system(size: 14, weight: .bold))
                            Text("⌘O").font(.system(size: 12, weight: .medium)).opacity(0.65).padding(.leading, 3)
                        }.padding(.horizontal, 3).frame(height: 40)
                    }
                    .accessibilityLabel(model.text(.addMusic))
                    .buttonStyle(ActionStyle())
                    .padding(.top, compact ? 17 : 24)
                }
            }
            .multilineTextAlignment(.center)
            .padding(.horizontal, 20)
            .padding(.bottom, compact ? 24 : 59)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .contentShape(Rectangle())
        .onTapGesture { NSApp.keyWindow?.makeFirstResponder(nil) }
    }

    private func placeholder(icon: String, title: String, subtitle: String) -> some View {
        VStack(spacing: 10) {
            Image(systemName: icon).font(.system(size: 34, weight: .light))
                .foregroundStyle(Ink.accent)
                .frame(width: 78, height: 78)
                .background(Ink.accent.opacity(0.10), in: Circle())
                .padding(.bottom, 10)
            Text(title).font(.system(size: 20, weight: .bold))
            Text(subtitle).font(.system(size: 13.5)).foregroundStyle(Ink.secondary)
        }
    }
}

private struct NotificationsView: View {
    @EnvironmentObject private var model: DodoriModel

    var body: some View {
        if let text = model.importProgress ?? model.notice {
            HStack(spacing: 9) {
                if model.importProgress != nil { ProgressView().controlSize(.small) }
                Text(text).font(.system(size: 12.5, weight: .medium)).lineLimit(2)
                IconButton(symbol: "xmark", label: model.importProgress == nil ? model.text(.close) : model.text(.stopImport), size: 10, side: 20) {
                    if model.importProgress != nil { model.cancelImport() } else { model.dismissNotice() }
                }
            }
            .padding(.leading, 15).padding(.trailing, 8).padding(.vertical, 8)
            .background(Ink.panel, in: RoundedRectangle(cornerRadius: 11))
            .overlay(RoundedRectangle(cornerRadius: 11).strokeBorder(Ink.line))
            .shadow(color: Color.black.opacity(0.35), radius: 12, y: 4)
            .padding(.horizontal, 30)
        }
    }
}
