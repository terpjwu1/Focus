// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "ADHDFocus",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .library(name: "ADHDFocusCore", targets: ["ADHDFocusCore"]),
        .executable(name: "ADHDFocus", targets: ["ADHDFocus"]),
        .executable(name: "ADHDFocusCoreTests", targets: ["ADHDFocusCoreTests"])
    ],
    targets: [
        .target(name: "ADHDFocusCore"),
        .executableTarget(
            name: "ADHDFocus",
            dependencies: ["ADHDFocusCore"],
            resources: [
                .copy("Resources/block.html"),
                .copy("Resources/adhd-focus-hosts.sh")
            ]
        ),
        .executableTarget(
            name: "ADHDFocusCoreTests",
            dependencies: ["ADHDFocusCore"],
            path: "Tests/ADHDFocusCoreTests"
        )
    ]
)
