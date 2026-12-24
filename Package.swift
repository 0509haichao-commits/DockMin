// swift-tools-version:5.7
import PackageDescription

let package = Package(
    name: "DockMin",
    platforms: [
        .macOS(.v12)
    ],
    targets: [
        .executableTarget(
            name: "DockMin",
            path: "Sources/DockMin"
        )
    ]
)
