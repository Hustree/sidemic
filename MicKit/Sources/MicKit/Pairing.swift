import Foundation
import Security

/// What the iPhone needs to find and trust one Mac. Shown by the Mac as a QR code.
public struct Pairing: Codable, Equatable, Sendable {
    public static let urlScheme = "sidemic"
    static let keySize = 32

    public let macID: String
    public let macName: String
    public let key: Data

    public init(macID: String, macName: String, key: Data) {
        self.macID = macID
        self.macName = macName
        self.key = key
    }

    public static func generate(macName: String) -> Pairing {
        var bytes = [UInt8](repeating: 0, count: keySize)
        let status = SecRandomCopyBytes(kSecRandomDefault, keySize, &bytes)
        precondition(status == errSecSuccess, "No secure random source")
        return Pairing(macID: UUID().uuidString, macName: macName, key: Data(bytes))
    }

    /// The same Mac and key. The name is only a label, and older versions saved it differently.
    public func isSameMac(as other: Pairing?) -> Bool { macID == other?.macID && key == other?.key }

    static let maxNameLength = 63

    /// A link can come from anywhere, so the name it carries is cut down to ordinary text before anyone reads it.
    private static func plainName(_ raw: String) -> String {
        let words = raw.unicodeScalars.split { $0.properties.isWhitespace }.map { word in
            String(String.UnicodeScalarView(word.filter {
                $0.properties.generalCategory != .control && !$0.properties.isBidiControl
            }))
        }
        var name = ""
        for character in words.filter({ !$0.isEmpty }).joined(separator: " ") {
            guard name.unicodeScalars.count + character.unicodeScalars.count <= maxNameLength else { break }
            name.append(character)
        }
        return name.trimmingCharacters(in: .whitespaces)
    }

    public var url: URL {
        var c = URLComponents()
        c.scheme = Self.urlScheme
        c.host = "pair"
        c.queryItems = [
            URLQueryItem(name: "id", value: macID),
            URLQueryItem(name: "name", value: macName),
            URLQueryItem(name: "key", value: key.map { String(format: "%02x", $0) }.joined()),
        ]
        return c.url!
    }

    public init?(url: URL) {
        guard let c = URLComponents(url: url, resolvingAgainstBaseURL: false),
              c.scheme == Self.urlScheme, c.host == "pair" else { return nil }
        func value(_ name: String) -> String? { c.queryItems?.first { $0.name == name }?.value }
        guard let id = value("id"), UUID(uuidString: id) != nil,
              case let name = Self.plainName(value("name") ?? ""), !name.isEmpty,
              let hex = value("key"), hex.utf8.count == Self.keySize * 2 else { return nil }
        let digits = hex.compactMap(\.hexDigitValue)
        guard digits.count == Self.keySize * 2 else { return nil }
        let key = Data(stride(from: 0, to: digits.count, by: 2).map { UInt8(digits[$0] << 4 | digits[$0 + 1]) })
        self.init(macID: id, macName: name, key: key)
    }
}

/// Keeps the pairing in the Keychain, since it holds the encryption key.
public struct PairingStore {
    private let service: String
    public init(service: String) { self.service = service }

    private var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: "pairing"]
    }

    /// The Keychain holds a pairing, or might, but would not hand it over.
    public struct ReadError: Error { public let status: OSStatus }

    /// Nil when no pairing is saved or the data cannot be read by this version. Throws when the Keychain refuses,
    /// so callers do not mistake a locked Keychain for a missing pairing.
    public func read() throws -> Pairing? {
        var q = query
        q[kSecReturnData as String] = true
        var item: CFTypeRef?
        let status = SecItemCopyMatching(q as CFDictionary, &item)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess else { throw ReadError(status: status) }
        return (item as? Data).flatMap { try? JSONDecoder().decode(Pairing.self, from: $0) }
    }

    public func load() -> Pairing? { try? read() }

    @discardableResult
    public func save(_ pairing: Pairing) -> Bool {
        guard let data = try? JSONEncoder().encode(pairing) else { return false }
        delete()
        var q = query
        q[kSecValueData as String] = data
        q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(q as CFDictionary, nil) == errSecSuccess
    }

    public func delete() { SecItemDelete(query as CFDictionary) }
}
