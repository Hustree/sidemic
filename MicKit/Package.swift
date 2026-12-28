// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "MicKit",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "MicKit", targets: ["MicKit"])],
    targets: [
        .target(name: "MicKit"),
        .testTarget(name: "MicKitTests", dependencies: ["MicKit"]),
    ]
)
