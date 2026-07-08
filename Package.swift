// swift-tools-version: 5.9

import PackageDescription

let package = Package(
    name: "WebexPresenceMenuBar",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "WebexPresenceMenuBar", targets: ["WebexPresenceMenuBar"])
    ],
    targets: [
        .executableTarget(name: "WebexPresenceMenuBar")
    ]
)
