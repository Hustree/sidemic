import Foundation
import MicKit
import SystemConfiguration

protocol MicServing: AnyObject {
    var onPacket: ((AudioPacket) -> Void)? { get set }
    var onConnectedChange: ((Bool) -> Void)? { get set }
    var onListenerError: ((String?) -> Void)? { get set }
    var onEvent: ((MicServer.Event) -> Void)? { get set }
    func start()
    func stop()
}

extension MicServer: MicServing {}

protocol PairingStoring {
    /// Nil when nothing is saved. Throws when a saved pairing may exist but cannot be read.
    func read() throws -> Pairing?
    @discardableResult func save(_ pairing: Pairing) -> Bool
}

extension PairingStore: PairingStoring {}

/// Remembers whether an iPhone has ever connected with the current key.
protocol PairingHistory: AnyObject {
    var hasConnected: Bool { get set }
}

final class DefaultsPairingHistory: PairingHistory {
    private let defaults: UserDefaults
    private let key = "iPhoneHasConnected"

    init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    var hasConnected: Bool {
        get { defaults.bool(forKey: key) }
        set { defaults.set(newValue, forKey: key) }
    }
}

enum ComputerName {
    static var current: String {
        let name = SCDynamicStoreCopyComputerName(nil, nil) as String?
        return name.flatMap { $0.isEmpty ? nil : $0 } ?? "Mac"
    }
}
