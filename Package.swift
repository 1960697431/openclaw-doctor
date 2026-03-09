// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "OpenClawDoctor",
    platforms: [
        .macOS(.v13)
    ],
    targets: [
        .executableTarget(
            name: "OpenClawDoctor",
            path: "Sources/OpenClawDoctor",
            exclude: ["Resources/Info.plist", "Resources/AppIcon.icns"]
        )
    ]
)
