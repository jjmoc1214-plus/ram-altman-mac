// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "RamAltman",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "RamAltman", targets: ["RamAltman"])
    ],
    targets: [
        .executableTarget(
            name: "RamAltman",
            path: "Sources/RamAltman"
        )
    ]
)
