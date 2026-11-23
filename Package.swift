// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "ShowLock",
    platforms: [.macOS(.v13)],
    products: [.executable(name: "ShowLock", targets: ["ShowLock"])],
    targets: [
        .target(name: "CShowLockCrypto"),
        .target(name: "ShowLockCore", dependencies: ["CShowLockCrypto"]),
        .executableTarget(name: "ShowLock", dependencies: ["ShowLockCore"]),
        .testTarget(name: "ShowLockCoreTests", dependencies: ["ShowLockCore"])
    ]
)
