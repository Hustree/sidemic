import AVFoundation
import VisionKit

/// Whether this iPhone can read a pairing code, and whether it may.
@MainActor
protocol CodeCamera {
    var isSupported: Bool { get }
    var state: PermissionState { get }
    func request() async -> Bool
}

struct SystemCodeCamera: CodeCamera {
    var isSupported: Bool { DataScannerViewController.isSupported }

    var state: PermissionState {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: .granted
        case .notDetermined: .undetermined
        default: .denied
        }
    }

    func request() async -> Bool { await AVCaptureDevice.requestAccess(for: .video) }
}
