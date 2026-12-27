// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "PostCore",
    platforms: [.macOS(.v13), .iOS(.v16)],
    products: [.library(name: "PostCore", targets: ["PostCore"])],
    targets: [
        .target(name: "PostCore"),
        .testTarget(name: "PostCoreTests", dependencies: ["PostCore"])
    ]
)
