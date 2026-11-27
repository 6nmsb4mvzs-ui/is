// swift-tools-version:5.7
import PackageDescription

let package = Package(
    name: "ISMod",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(
            name: "ISMod",
            path: "Sources/ISMod",
            swiftSettings: [.unsafeFlags(["-Osize"])],
            linkerSettings: [.linkedFramework("ScreenCaptureKit"), .linkedFramework("Vision"), .linkedFramework("Carbon")]
        )
    ]
)
