// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "VeilleAmendements",
    defaultLocalization: "fr",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "VeilleAmendements",
            path: "Sources/VeilleAmendements"
        )
    ]
)
