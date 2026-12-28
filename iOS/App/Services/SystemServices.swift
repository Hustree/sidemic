import AVFoundation
import UIKit

struct SystemMicPermission: MicPermission {
    var state: PermissionState {
        switch AVAudioApplication.shared.recordPermission {
        case .granted: .granted
        case .denied: .denied
        default: .undetermined
        }
    }

    func request() async -> Bool { await AVAudioApplication.requestRecordPermission() }
}

final class UserDefaultsPreferences: Preferences {
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    var keepScreenAwake: Bool {
        get { defaults.bool(forKey: "keepScreenAwake") }
        set { defaults.set(newValue, forKey: "keepScreenAwake") }
    }

    var preferredName: String? {
        get { defaults.string(forKey: "preferredName") }
        set { defaults.set(newValue, forKey: "preferredName") }
    }

    var appearanceMode: String? {
        get { defaults.string(forKey: "appearanceMode") }
        set { defaults.set(newValue, forKey: "appearanceMode") }
    }

    var accentColor: String? {
        get { defaults.string(forKey: "accentColor") }
        set { defaults.set(newValue, forKey: "accentColor") }
    }

    var onboardingStep: String? {
        get { defaults.string(forKey: "onboardingStep") }
        set { defaults.set(newValue, forKey: "onboardingStep") }
    }

    var onboardingCompletedAt: Date? {
        get { defaults.object(forKey: "onboardingCompletedAt") as? Date }
        set { defaults.set(newValue, forKey: "onboardingCompletedAt") }
    }

    var onboardingVersion: Int? {
        get { defaults.object(forKey: "onboardingVersion") as? Int }
        set { defaults.set(newValue, forKey: "onboardingVersion") }
    }
}

struct IdleTimerScreenWaker: ScreenWaking {
    func setKeepAwake(_ on: Bool) { UIApplication.shared.isIdleTimerDisabled = on }
}
