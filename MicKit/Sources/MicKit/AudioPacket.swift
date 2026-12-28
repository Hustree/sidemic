import Foundation

/// One block of mono 16-bit audio.
/// Wire format, big-endian header: version (1), flags (1), sample rate (4), payload bytes (2), then little-endian Int16 samples.
public struct AudioPacket: Equatable, Sendable {
    public static let headerSize = 8
    public static let maxSamples = 4096
    static let version: UInt8 = 1

    public var isMuted: Bool
    public var sampleRate: UInt32
    public var samples: [Int16]

    public init(isMuted: Bool, sampleRate: UInt32, samples: [Int16]) {
        self.isMuted = isMuted
        self.sampleRate = sampleRate
        self.samples = samples
    }

    public struct Header: Equatable {
        public let isMuted: Bool
        public let sampleRate: UInt32
        public let payloadSize: Int
    }

    public enum DecodeError: Error { case badHeader, badPayload }

    public func encoded() -> Data {
        precondition(samples.count <= Self.maxSamples)
        let size = UInt16(samples.count * 2)
        var data = Data(capacity: Self.headerSize + Int(size))
        data.append(Self.version)
        data.append(isMuted ? 1 : 0)
        withUnsafeBytes(of: sampleRate.bigEndian) { data.append(contentsOf: $0) }
        withUnsafeBytes(of: size.bigEndian) { data.append(contentsOf: $0) }
        samples.map(\.littleEndian).withUnsafeBytes { data.append(contentsOf: $0) }
        return data
    }

    public static func decodeHeader(_ data: Data) throws -> Header {
        let b = [UInt8](data)
        guard b.count == headerSize, b[0] == version else { throw DecodeError.badHeader }
        let rate = b[2..<6].reduce(UInt32(0)) { $0 << 8 | UInt32($1) }
        let size = Int(b[6]) << 8 | Int(b[7])
        guard (8_000...192_000).contains(rate), size > 0, size % 2 == 0, size <= maxSamples * 2 else {
            throw DecodeError.badHeader
        }
        return Header(isMuted: b[1] & 1 == 1, sampleRate: rate, payloadSize: size)
    }

    public static func decode(header: Header, payload: Data) throws -> AudioPacket {
        guard payload.count == header.payloadSize else { throw DecodeError.badPayload }
        let b = [UInt8](payload)
        let samples = stride(from: 0, to: b.count, by: 2).map { Int16(bitPattern: UInt16(b[$0]) | UInt16(b[$0 + 1]) << 8) }
        return AudioPacket(isMuted: header.isMuted, sampleRate: header.sampleRate, samples: samples)
    }
}
