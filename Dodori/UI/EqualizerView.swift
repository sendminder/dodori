import SwiftUI

struct EqualizerButton: View {
    @EnvironmentObject private var model: DodoriModel
    @Environment(\.openWindow) private var openWindow
    @ObservedObject var equalizer: Equalizer

    var body: some View {
        let active = equalizer.state.enabled
        Button { openWindow(id: EqualizerView.windowID) } label: {
            Text(verbatim: "EQ")
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundStyle(active ? Ink.accent : Ink.secondary)
                .frame(width: 35, height: 29)
                .background(active ? Ink.active : .white.opacity(0.035), in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(active ? Ink.accent.opacity(0.58) : .white.opacity(0.12)))
        }
        .buttonStyle(HoverStyle(radius: 8))
        .accessibilityLabel(model.text(.equalizer))
        .accessibilityIdentifier("openEqualizer")
        .help(model.text(.equalizer) + "  ⌥⌘E")
        .contextMenu {
            Toggle(model.text(.eqEnable), isOn: Binding(get: { equalizer.state.enabled }, set: equalizer.setEnabled))
            Button(model.text(.equalizer) + "…") { openWindow(id: EqualizerView.windowID) }
        }
    }
}

struct EqualizerView: View {
    static let windowID = "equalizer"
    @EnvironmentObject private var model: DodoriModel
    @ObservedObject var equalizer: Equalizer
    @State private var editor: PresetEditor?

    private var currentPreset: String {
        if let saved = equalizer.presets.last(where: { $0.curve == equalizer.state.curve }) { return saved.name }
        if let preset = EQPreset.allCases.first(where: { $0.curve == equalizer.state.curve }) { return model.text(preset.name) }
        return model.text(.eqCustom)
    }

    var body: some View {
        VStack(spacing: 18) {
            header
            EqualizerFaders(equalizer: equalizer)
            preamp
            Text(model.text(.eqHint))
                .font(.system(size: 12))
                .multilineTextAlignment(.center)
                .foregroundStyle(Ink.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 22)
        .frame(width: 736)
        .fixedSize(horizontal: false, vertical: true)
        .background(Ink.background.ignoresSafeArea())
        .foregroundStyle(Ink.white)
        .preferredColorScheme(.dark)
        .tint(Ink.accent)
        .navigationTitle(model.text(.equalizer))
        .sheet(item: $editor) { action in
            PresetEditorView(action: action, equalizer: equalizer)
                .environmentObject(model)
        }
        .environment(\.locale, model.text.locale)
    }

    private var header: some View {
        HStack(spacing: 10) {
            Image(systemName: "slider.vertical.3")
                .font(.system(size: 19, weight: .medium))
                .foregroundStyle(Ink.accent).accessibilityHidden(true)
            Text(model.text(.eqTitle))
                .font(.system(size: 19, weight: .bold))
                .lineLimit(1).minimumScaleFactor(0.85)
                .accessibilityAddTraits(.isHeader)
            Toggle(model.text(.eqEnable), isOn: Binding(get: { equalizer.state.enabled }, set: equalizer.setEnabled))
                .labelsHidden().toggleStyle(.switch)
                .help(model.text(.eqEnable))
                .accessibilityIdentifier("equalizerEnabled")
            Spacer(minLength: 6)
            presetMenu
            IconButton(symbol: "plus", label: model.text(.eqSave), size: 14, side: 30, color: Ink.accent) {
                editor = .save
            }
            .background(Ink.active, in: RoundedRectangle(cornerRadius: 8))
            .accessibilityIdentifier("saveEqualizerPreset")
            Button(action: equalizer.reset) {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.counterclockwise")
                    Text(model.text(.eqReset))
                }
                .font(.system(size: 12, weight: .medium))
                .padding(.horizontal, 9).frame(height: 30)
                .foregroundStyle(Ink.secondary)
            }
            .buttonStyle(HoverStyle())
            .disabled(equalizer.state.curve == .flat)
            .fixedSize()
            .accessibilityIdentifier("resetEqualizer")
        }
    }

    private var presetMenu: some View {
        Menu {
            ForEach(EQPreset.allCases, id: \.self) { preset in
                presetButton(model.text(preset.name), curve: preset.curve)
            }
            if !equalizer.presets.isEmpty {
                Section(model.text(.eqSaved)) {
                    ForEach(equalizer.presets) { item in presetButton(item.name, curve: item.curve) }
                }
            }
            Divider()
            Button(model.text(.eqSave) + "…", systemImage: "plus") { editor = .save }
            if !equalizer.presets.isEmpty {
                Menu(model.text(.eqDelete), systemImage: "trash") {
                    ForEach(equalizer.presets) { item in
                        Button(item.name + "…") { editor = .delete(item) }
                    }
                }
            }
        } label: {
            HStack(spacing: 6) {
                Text(currentPreset).lineLimit(1)
                Spacer(minLength: 0)
                Image(systemName: "chevron.up.chevron.down").font(.system(size: 10, weight: .medium))
            }
            .font(.system(size: 12.5, weight: .medium))
            .padding(.horizontal, 10)
            .frame(width: 166, height: 30)
            .background(Ink.panel, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Ink.line))
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .help(model.text(.eqPreset) + " · " + currentPreset)
        .accessibilityLabel(model.text(.eqPreset))
        .accessibilityValue(currentPreset)
        .accessibilityIdentifier("equalizerPresets")
    }

    private func presetButton(_ name: String, curve: EQCurve) -> some View {
        Button { equalizer.select(curve) } label: {
            if currentPreset == name && curve == equalizer.state.curve {
                Label(name, systemImage: "checkmark")
            } else { Text(name) }
        }
    }

    private var preamp: some View {
        HStack(spacing: 14) {
            Text(model.text(.eqPreamp)).font(.system(size: 13, weight: .medium))
            Text("−12").foregroundStyle(Ink.muted)
            Slider(value: Binding(get: { equalizer.state.curve.preamp }, set: equalizer.setPreamp),
                   in: -EQCurve.limit...EQCurve.limit)
                .controlSize(.small)
                .accessibilityLabel(model.text(.eqPreamp))
                .accessibilityIdentifier("eqPreamp")
            Text("+12").foregroundStyle(Ink.muted)
            Button { equalizer.setPreamp(0) } label: {
                Text(model.text.gain(equalizer.state.curve.preamp) + " dB")
                    .foregroundStyle(equalizer.state.enabled ? Ink.accent : Ink.secondary)
                    .frame(width: 69, height: 25)
                    .background(Ink.player, in: RoundedRectangle(cornerRadius: 6))
            }
            .buttonStyle(HoverStyle(radius: 6))
            .help(model.text(.eqPreamp) + " · " + model.text(.eqReset))
        }
        .font(.system(size: 11.5, weight: .medium, design: .rounded))
        .monospacedDigit()
        .padding(.horizontal, 5)
    }
}

private enum PresetEditor: Identifiable {
    case save
    case delete(SavedEQPreset)
    var id: String {
        switch self {
        case .save: "save"
        case .delete(let item): item.id.uuidString
        }
    }
}

private struct PresetEditorView: View {
    let action: PresetEditor
    @ObservedObject var equalizer: Equalizer
    @EnvironmentObject private var model: DodoriModel
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @FocusState private var editing: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            switch action {
            case .save:
                Text(model.text(.eqSave)).font(.system(size: 18, weight: .bold))
                TextField(model.text(.eqName), text: $name)
                    .textFieldStyle(.plain)
                    .padding(11)
                    .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))
                    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(editing ? Ink.accent : Ink.line))
                    .focused($editing)
                    .onAppear { editing = true }
                    .onSubmit { if equalizer.canSave(name) { save() } }
                if name.nilIfEmpty != nil && !equalizer.canSave(name) {
                    Text(model.text(.eqNameTaken)).font(.system(size: 12)).foregroundStyle(Ink.danger)
                }
            case .delete(let item):
                Text(model.text(.eqDelete)).font(.system(size: 18, weight: .bold))
                Text(model.text(.eqDeleteDetail, item.name)).foregroundStyle(Ink.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 10) {
                Spacer()
                Button { dismiss() } label: { Text(model.text(.cancel)).padding(.horizontal, 10).frame(height: 33) }
                    .buttonStyle(HoverStyle()).keyboardShortcut(.cancelAction)
                switch action {
                case .save:
                    Button(model.text(.save), action: save)
                        .buttonStyle(ActionStyle()).keyboardShortcut(.defaultAction)
                        .disabled(!equalizer.canSave(name))
                case .delete(let item):
                    Button(model.text(.delete)) { equalizer.deletePreset(item.id); dismiss() }
                        .buttonStyle(ActionStyle(destructive: true))
                }
            }
        }
        .padding(24).frame(width: 420)
        .foregroundStyle(Ink.white)
        .background(Ink.player)
        .preferredColorScheme(.dark)
        .tint(Ink.accent)
    }

    private func save() {
        equalizer.savePreset(name)
        dismiss()
    }
}
