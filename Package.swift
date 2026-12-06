// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "AboAufraeumer",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "AboAufraeumer",
            path: "Sources/AboAufraeumer"
        )
    ]
)
