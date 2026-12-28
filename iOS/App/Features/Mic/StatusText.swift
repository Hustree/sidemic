/// The words for each state: one large word, then what happened and what to do next.
struct StatusText: Equatable {
    enum Symbol: Equatable { case warning, noWifi, call, retry, micOff, networkOff }

    let word: String
    let detail: String
    var symbol: Symbol?

    init(word: String, detail: String, symbol: Symbol? = nil) {
        self.word = word
        self.detail = detail
        self.symbol = symbol
    }

    init(status: MicViewModel.Status, macName: String, errorMessage: String? = nil) {
        switch status {
        case .off:
            word = "Off"
            detail = errorMessage ?? "Nothing is being sent. Tap Start mic when you want \(macName) to hear you."
            symbol = errorMessage == nil ? nil : .warning
        case .starting:
            word = "Starting"
            detail = "Getting the microphone ready."
        case .checking:
            word = "Testing"
            detail = "Speak and watch the grille. Nothing is sent, your voice stays on this iPhone."
        case .searching:
            word = "Searching"
            detail = "Looking for your Mac. Open \(AppInfo.name) on it and keep both on the same Wi-Fi. "
                + "Still nothing? Pair again from the Mac."
        case .live:
            word = "Live"
            detail = "Your Mac can hear you. You can lock the screen."
        case .muted:
            word = "Muted"
            detail = "Your Mac hears silence until you unmute."
        case .lost:
            word = "Lost"
            detail = "The connection dropped. Trying again. Check that the Mac is awake and on Wi-Fi."
            symbol = .retry
        case .interrupted:
            word = "Paused"
            detail = "A call or another app has the microphone. \(AppInfo.name) carries on when it is free."
            symbol = .call
        case .noWifi:
            word = "No Wi-Fi"
            detail = "Join the same Wi-Fi network as your Mac. \(AppInfo.name) connects by itself."
            symbol = .noWifi
        case .microphoneDenied:
            word = "No mic"
            detail = "Microphone access is off. Open Settings and turn on Microphone for \(AppInfo.name)."
            symbol = .micOff
        case .networkDenied:
            word = "Blocked"
            detail = "Local network access is off. Open Settings and turn on Local Network for \(AppInfo.name)."
            symbol = .networkOff
        }
    }
}
