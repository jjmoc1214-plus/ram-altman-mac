// swift-tools-version: 5.7
import PackageDescription

let package = Package(
    name: "RamAltman",
    platforms: [
        .macOS(.v10_13)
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
