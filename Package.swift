// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "PDFEditor",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "PDFOps"),
        .executableTarget(name: "PDFEditor", dependencies: ["PDFOps"]),
        .testTarget(name: "PDFOpsTests", dependencies: ["PDFOps"]),
        .testTarget(name: "PDFEditorTests", dependencies: ["PDFEditor", "PDFOps"]),
    ]
)
