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
        .executable(name: "maki-fixture-driver", targets: ["MakiFixtureDriver"]),
    ],
    targets: [
        .target(name: "MakiPlatform", swiftSettings: strict),
        .executableTarget(name: "Makiniri", dependencies: ["MakiPlatform"], swiftSettings: strict),
        .target(name: "FixtureKit", swiftSettings: strict),
        .executableTarget(name: "MakiFixtureA", dependencies: ["FixtureKit"], swiftSettings: strict),
        .executableTarget(name: "MakiFixtureB", dependencies: ["FixtureKit"], swiftSettings: strict),
        .executableTarget(name: "MakiFixtureDriver", dependencies: ["FixtureKit"], swiftSettings: strict),
        .testTarget(name: "MakiPlatformTests", dependencies: ["MakiPlatform", "FixtureKit"], swiftSettings: strict),
    ]
)
