import SwiftUI

struct SettingsView: View {
    let model: AppModel

    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme
    @State private var isConfirmingUnpair = false
    @State private var isConfirmingReplay = false
    @State private var path: [String] = []
    @State private var nameText: String

    init(model: AppModel) {
        self.model = model
        _nameText = State(initialValue: model.preferredName ?? "")
    }

    var body: some View {
        @Bindable var mic = model.mic
        NavigationStack(path: $path) {
            Form {
                Section("Your name") {
                    TextField("First name or nickname", text: $nameText)
                        .textContentType(.nickname)
                        .textInputAutocapitalization(.words)
                        .autocorrectionDisabled()
                        .submitLabel(.done)
                        .onSubmit(saveName)
                    if !nameText.isEmpty {
                        Button("Clear Name") {
                            nameText = ""
                            saveName()
                        }
                    }
                }
                Section("Paired Mac") {
                    Label { Text(model.pairing?.macName ?? "None") } icon: { DeskIcon(.mac) }
                    Button {
                        Task { await model.openScanner() }
                    } label: {
                        Label { Text("Scan to connect another Mac") } icon: { DeskIcon(.scan) }
                    }
                    .foregroundStyle(theme.primaryText)
                    Button(role: .destructive) {
                        isConfirmingUnpair = true
                    } label: {
                        Label { Text("Unpair") } icon: { DeskIcon(.unpaired) }
                    }
                        .confirmationDialog(
                            "Unpair from \(model.pairing?.macName ?? "this Mac")?",
                            isPresented: $isConfirmingUnpair, titleVisibility: .visible
                        ) {
                            Button("Unpair", role: .destructive, action: model.unpair)
                        } message: {
                            Text("To use it again, scan the code on your Mac.")
                        }
                }
                Section {
                    Toggle("Keep screen on", isOn: $mic.keepScreenAwake)
                        .tint(theme.toggleTint)
                } footer: {
                    Text("Applies while the mic is on. The mic also keeps working with the screen locked.")
                }
                Section {
                    NavigationLink("Appearance", value: "appearance")
                    Button("Replay Onboarding") { isConfirmingReplay = true }
                        .foregroundStyle(theme.primaryText)
                }
                Section {
                    if let url = AppLinks.privacyPolicy {
                        Link("Privacy Policy", destination: url)
                    }
                    LabeledContent("Version", value: Self.version)
                }
            }
            .navigationDestination(for: String.self) { _ in
                AppearanceView(appearance: model.appearance)
            }
            #if DEBUG
            .onAppear { if Demo.requested == .appearance { path = ["appearance"] } }
            #endif
            .alert("Replay Onboarding?", isPresented: $isConfirmingReplay) {
                Button("Cancel", role: .cancel) {}
                Button("Replay") {
                    saveName()
                    model.replayOnboarding()
                }
            } message: {
                Text(replayMessage)
            }
            #if DEBUG
            .onAppear { if Demo.requested == .replayAlert { isConfirmingReplay = true } }
            #endif
            .onDisappear(perform: saveName)
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private var replayMessage: String {
        let question = "Would you like to go through the onboarding experience again?"
        return model.mic.isOn ? question + " This stops the microphone." : question
    }

    private func saveName() {
        model.setName(nameText)
        nameText = model.preferredName ?? ""
    }

    private static var version: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "\(version) (\(build))"
    }
}
