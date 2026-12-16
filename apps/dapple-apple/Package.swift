// swift-tools-version: 5.9
import PackageDescription

// A dependency-free harness for exactly the engine linked into the iOS app.
// Use Dapple.xcodeproj to run the app, including its Metal shaders.
let package = Package(
    name: "DappleEngine",
    platforms: [.iOS(.v17), .macOS(.v13)],
    targets: [
        .target(name: "CPigment"),
        .target(name: "DappleCore", dependencies: ["CPigment"]),
        .testTarget(name: "DappleCoreTests", dependencies: ["DappleCore"]),
    ]
)
