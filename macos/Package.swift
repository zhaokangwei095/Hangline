// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "HanglineMac",
    platforms: [.macOS(.v13)],
    products: [.executable(name: "HanglineMac", targets: ["HanglineMac"])],
    targets: [
        .target(name: "HanglineMacCore"),
        .executableTarget(name: "HanglineMac", dependencies: ["HanglineMacCore"]),
        .testTarget(name: "HanglineMacCoreTests", dependencies: ["HanglineMacCore"]),
    ]
)
