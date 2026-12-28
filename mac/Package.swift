// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Duetto",
    platforms: [.macOS(.v13)],
    products: [.executable(name: "Duetto", targets: ["Duetto"])],
    targets: [
        .executableTarget(name: "Duetto"),
        .testTarget(name: "DuettoTests", dependencies: ["Duetto"])
    ]
)
