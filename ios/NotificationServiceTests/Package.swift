// swift-tools-version: 5.9
// Messenger: Tests für die Notification Service Extension, die am Mac laufen
// (`swift test` in diesem Ordner). Die Quellen sind Symlinks auf
// ../Notification Service Extension; die Krypto kommt aus der macOS-Bibliothek
// von flutter_vodozemac (pub-Cache, oder VODOZEMAC_DYLIB).
import PackageDescription

let package = Package(
    name: "NotificationServiceTests",
    platforms: [.macOS(.v13)],
    targets: [
        .target(name: "VodozemacFFI", path: "Sources/VodozemacFFI"),
        .target(
            name: "NotificationCore",
            dependencies: ["VodozemacFFI"],
            path: "Sources/NotificationCore"
        ),
        .testTarget(
            name: "NotificationCoreTests",
            dependencies: ["NotificationCore"],
            path: "Tests/NotificationCoreTests",
            exclude: [],
            resources: [.copy("Fixtures")]
        ),
    ]
)
