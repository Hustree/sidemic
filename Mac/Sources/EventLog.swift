import Foundation

protocol EventLogging: AnyObject, Sendable {
    func write(_ message: String)
}

/// A small text file on this Mac, for finding out what went wrong. Nothing sends it anywhere.
/// It holds events only: never audio, the pairing key or URL, or the names of people, Macs and microphones.
final class EventLog: EventLogging, @unchecked Sendable {
    static let defaultURL = URL.libraryDirectory.appending(path: "Logs/SideMic/SideMic.log")

    let url: URL
    private let maxBytes: UInt64
    private let queue = DispatchQueue(label: "sidemic.log", qos: .utility)
    private let stamp: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS Z"
        return formatter
    }()

    init(url: URL = EventLog.defaultURL, maxBytes: UInt64 = 512_000) {
        self.url = url
        self.maxBytes = maxBytes
    }

    func write(_ message: String) {
        let date = Date()
        queue.async { self.append("\(self.stamp.string(from: date))  \(message)\n") }
    }

    /// Waits for everything written so far to reach the file.
    func flush() { queue.sync {} }

    /// A log that cannot be written must never get in the way of the microphone, so failures are ignored.
    private func append(_ line: String) {
        let files = FileManager.default
        try? files.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        if !files.fileExists(atPath: url.path) { files.createFile(atPath: url.path, contents: nil) }
        guard let file = try? FileHandle(forWritingTo: url) else { return }
        let size = try? file.seekToEnd()
        try? file.write(contentsOf: Data(line.utf8))
        try? file.close()
        // One older file is kept, so the log never takes more than about 1 MB.
        guard let size, size > maxBytes else { return }
        let older = url.deletingPathExtension().appendingPathExtension("old.log")
        try? files.removeItem(at: older)
        try? files.moveItem(at: url, to: older)
    }
}
