// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "MultiCursorPresenceLab",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "MultiCursorPresenceLab", targets: ["MultiCursorPresenceLab"]),
    ],
    targets: [
        .executableTarget(
            name: "MultiCursorPresenceLab",
            path: "Sources/SwoopyCursorLab"
        ),
    ]
)
