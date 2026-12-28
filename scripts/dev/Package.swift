// swift-tools-version: 5.9
import PackageDescription

// A stand-in for the Mac app while testing in the Simulator. Run it with scripts/run-simulator.sh --with-test-mac.
let package = Package(
    name: "TestMac",
    platforms: [.macOS(.v14)],
    dependencies: [.package(path: "../../MicKit")],
    targets: [.executableTarget(name: "TestMac", dependencies: ["MicKit"])]
)
