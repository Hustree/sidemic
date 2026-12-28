import SwiftUI

struct AppearanceView<Header: View>: View {
    @Bindable var appearance: AppearanceSettings
    /// Words above the controls, used by first-launch setup.
    @ViewBuilder let header: Header

    var body: some View {
        Form {
            if Header.self != EmptyView.self {
                Section {
                    header
                        .listRowBackground(EmptyView())
                        .listRowInsets(EdgeInsets(top: 0, leading: Tokens.Space.medium, bottom: 0,
                                                  trailing: Tokens.Space.medium))
                }
            }
            Section("Preview") {
                Preview()
            }
            Section("Interface") {
                Picker("Interface", selection: $appearance.interface) {
                    ForEach(AppearanceSettings.Interface.allCases, id: \.self) { Text($0.name) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }
            Section("Accent") {
                Picker("Accent", selection: $appearance.accent) {
                    ForEach(AccentChoice.Preset.allCases, id: \.self) { preset in
                        Swatch(choice: .preset(preset), name: preset.name)
                            .tag(AccentChoice.preset(preset))
                    }
                    if case .custom = appearance.accent {
                        Swatch(choice: appearance.accent, name: "Custom").tag(appearance.accent)
                    }
                }
                .pickerStyle(.inline)
                .labelsHidden()
                ColorPicker("Custom colour", selection: custom, supportsOpacity: false)
            }
            Section {
                Button("Restore Default", action: appearance.restoreDefault)
                    .disabled(appearance.accent == .standard && appearance.interface == .system)
            }
        }
        .navigationTitle(Header.self == EmptyView.self ? "Appearance" : "")
    }

    private var custom: Binding<Color> {
        Binding {
            appearance.accent.pickerColor
        } set: {
            appearance.accent = .custom($0.rgb.hex)
        }
    }

    /// The real tally and grille, in the live state.
    private struct Preview: View {
        @Environment(\.theme) private var theme

        var body: some View {
            VStack(alignment: .leading, spacing: Tokens.Space.compact) {
                HStack(spacing: Tokens.Space.compact) {
                    TallyBar(status: .live)
                    StateWord(text: "Live")
                }
                .fixedSize(horizontal: false, vertical: true)
                GrilleView(level: 0.55, isShut: false, isLive: true)
                    .frame(height: Tokens.Size.grillePreviewHeight)
            }
            .padding(Tokens.Space.medium)
            .foregroundStyle(theme.primaryText)
            .background(theme.primaryBackground)
            .listRowInsets(EdgeInsets())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Preview of the live mic screen")
        }
    }

    private struct Swatch: View {
        let choice: AccentChoice
        let name: String

        @Environment(\.colorScheme) private var scheme

        var body: some View {
            HStack(spacing: Tokens.Space.compact) {
                RoundedRectangle(cornerRadius: Tokens.Space.hairline)
                    .fill(choice.swatch(isDark: scheme == .dark))
                    .frame(width: Tokens.Size.icon, height: Tokens.Size.icon)
                    .accessibilityHidden(true)
                Text(name)
            }
        }
    }
}

extension AppearanceView where Header == EmptyView {
    init(appearance: AppearanceSettings) {
        self.init(appearance: appearance) { EmptyView() }
    }
}
