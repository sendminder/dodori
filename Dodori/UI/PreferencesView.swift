import SwiftUI

struct PreferencesView: View {
    @EnvironmentObject private var model: DodoriModel

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 12) {
                BrandMark()
                Text(model.text(.settings))
                    .font(.system(size: 22, weight: .bold))
                    .accessibilityAddTraits(.isHeader)
            }
            section {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        rowLabel("globe", .language)
                        Spacer()
                        Picker(model.text(.language), selection: $model.preferences.language) {
                            Text(model.text(.systemLanguage)).tag(AppLanguage.system)
                            Divider()
                            ForEach(AppLanguage.allCases.filter { $0 != .system }) { language in
                                Text(verbatim: language.nativeName).tag(language)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 192)
                        .accessibilityIdentifier("appLanguage")
                    }
                    Text(model.text(.languageHint))
                        .font(.system(size: 12))
                        .foregroundStyle(Ink.secondary)
                        .padding(.leading, 30)
                }
                .padding(.vertical, 14)
            }

            Text(model.text(.playback))
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Ink.secondary)
                .accessibilityAddTraits(.isHeader)
                .padding(.leading, 3)
                .padding(.bottom, -9)
            section {
                Toggle(isOn: $model.preferences.rememberPosition) {
                    rowLabel("clock.arrow.circlepath", .resumePosition)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .accessibilityIdentifier("rememberPosition")
                .frame(minHeight: 50)
                rule
                Toggle(isOn: $model.preferences.playOnFirstImport) {
                    rowLabel("play.circle", .autoPlay)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .accessibilityIdentifier("playOnFirstImport")
                .frame(minHeight: 50)
                rule
                HStack {
                    rowLabel("arrow.left.arrow.right", .seekInterval)
                    Spacer()
                    Picker(model.text(.seekInterval), selection: $model.preferences.skip) {
                        ForEach(Preferences.Skip.allCases, id: \.self) { step in
                            Text(model.text(.seconds, String(step.rawValue))).tag(step)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 126)
                    .accessibilityIdentifier("skipSeconds")
                }
                .frame(minHeight: 50)
            }
        }
        .toggleStyle(.switch)
        .pickerStyle(.menu)
        .tint(Ink.accent)
        .foregroundStyle(Ink.white)
        .padding(26)
        .frame(width: 500)
        .fixedSize(horizontal: false, vertical: true)
        .background(Ink.background.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .environment(\.locale, model.text.locale)
        .navigationTitle(model.text(.settings))
    }

    private var rule: some View {
        Rectangle().fill(Ink.line).frame(height: 1).padding(.leading, 30)
    }

    private func rowLabel(_ icon: String, _ key: MessageKey) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(Ink.accent)
                .frame(width: 20)
                .accessibilityHidden(true)
            Text(model.text(key))
                .font(.system(size: 13, weight: .medium))
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func section<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 0, content: content)
            .padding(.horizontal, 16)
            .background(Ink.player, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Ink.line))
    }
}
