import MicKit
import SwiftUI

@main
struct SideMicApp: App {
    @State private var model = SideMicApp.makeModel()

    var body: some Scene {
        WindowGroup {
            RootView(model: model)
                #if DEBUG
                .task { await Demo.requested?.play(on: model) }
                #endif
        }
    }

    private static func makeModel() -> AppModel {
        #if DEBUG
        if let demo = Demo.requested { return demo.makeModel() }
        #endif
        let preferences = UserDefaultsPreferences()
        return AppModel(
            store: PairingStore(service: "com.joshuabascos.sidemic.pairing"),
            mic: MicViewModel(
                capture: AudioCaptureService(),
                makeClient: { MicClient(pairing: $0) },
                permission: SystemMicPermission(),
                preferences: preferences,
                screen: IdleTimerScreenWaker()),
            appearance: AppearanceSettings(store: preferences, apply: WindowStyle.apply),
            preferences: preferences,
            camera: SystemCodeCamera())
    }
}
