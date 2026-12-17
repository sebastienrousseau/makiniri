// swift-tools-version: 6.0
// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// The macOS host. No package dependencies (D13): only the SDK.
// Deployment target and supported versions are separate decisions:
// the target is macOS 26, support is what has been qualified (D11).

import PackageDescription

let strict: [SwiftSetting] = [.unsafeFlags(["-warnings-as-errors"])]

let package = Package(
    name: "Makiniri",
    platforms: [.macOS("26.0")],
    products: [
        .executable(name: "Makiniri", targets: ["Makiniri"]),
        .executable(name: "MakiFixtureA", targets: ["MakiFixtureA"]),
        .executable(name: "MakiFixtureB", targets: ["MakiFixtureB"]),
        .executable(name: "MakiFixtureC", targets: ["MakiFixtureC"]),
        .executable(name: "MakiFixtureD", targets: ["MakiFixtureD"]),
        .executable(name: "maki-fixture-driver", targets: ["MakiFixtureDriver"]),
        .executable(name: "maki-strip-preview", targets: ["MakiStripPreview"]),
        .executable(name: "maki-tile", targets: ["MakiTile"]),
    ],
    targets: [
        .target(name: "MakiPlatform", swiftSettings: strict),
        .target(name: "MakiHost", dependencies: ["MakiPlatform"], swiftSettings: strict),
        .executableTarget(name: "Makiniri", dependencies: ["MakiHost"], swiftSettings: strict),
        .target(name: "FixtureKit", swiftSettings: strict),
        .target(name: "FixtureDriving", dependencies: ["FixtureKit"], swiftSettings: strict),
        .target(name: "Tiling", dependencies: ["FixtureKit"], swiftSettings: strict),
        .executableTarget(name: "MakiFixtureA", dependencies: ["FixtureKit"], swiftSettings: strict),
        .executableTarget(name: "MakiFixtureB", dependencies: ["FixtureKit"], swiftSettings: strict),
        .executableTarget(name: "MakiFixtureC", dependencies: ["FixtureKit"], swiftSettings: strict),
        .executableTarget(name: "MakiFixtureD", dependencies: ["FixtureKit"], swiftSettings: strict),
        .executableTarget(name: "MakiFixtureDriver", dependencies: ["FixtureDriving"], swiftSettings: strict),
        .executableTarget(name: "MakiStripPreview", dependencies: ["Tiling"], swiftSettings: strict),
        .executableTarget(name: "MakiTile", dependencies: ["Tiling"], swiftSettings: strict),
        .testTarget(
            name: "MakiPlatformTests",
            dependencies: ["MakiPlatform", "MakiHost", "FixtureKit", "FixtureDriving", "Tiling"],
            swiftSettings: strict
        ),
    ]
)
