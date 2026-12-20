// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// What a release says about itself, and whether to believe it. Each
// release carries update.json: the feed's exact bytes and an Ed25519
// signature over them, made with the owner's key. A feed is believed
// only when the signature is good under the key built into the app, it
// is for this channel, it has not expired, its sequence is past the one
// installed (an old feed cannot be replayed), this macOS is new enough,
// its download is on an approved host, and its version is newer. Only
// Apple's CryptoKit is used: no dependency (D13).

import CryptoKit
import Foundation

/// A release, as its signed feed describes it.
struct UpdateFeed: Codable, Equatable {
    var channel = "stable"
    var sequence: Int
    var expires: Date
    var version: String
    var minimumSystem: String
    var url: URL
    var sha256: String
    var size: Int
}

/// The feed's bytes and their signature, as update.json holds them.
struct SignedFeed: Codable, Equatable {
    let feed: Data
    let signature: Data
}

/// Why a feed or its download was not believed.
enum UpdateRefusal: Error, Equatable {
    case unreadable, badSignature, otherChannel, expired, replayed, needsNewerSystem(String)
    case unapprovedHost, notNewer, damaged
}

/// What the installed app believes: its key, channel, version and
/// sequence, this macOS, the hosts downloads may come from, and now.
struct UpdatePolicy {
    let key: Curve25519.Signing.PublicKey
    var channel = "stable"
    let version: String
    let sequence: Int
    var system = ProcessInfo.processInfo.operatingSystemVersion
    var hosts: Set<String> = ["github.com", "makiniri.com"]
    var now = Date()

    static let coder: (JSONEncoder, JSONDecoder) = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (encoder, decoder)
    }()

    /// The feed in `envelope` (update.json), if every check passes.
    func believe(_ envelope: Data) throws(UpdateRefusal) -> UpdateFeed {
        guard let signed = try? Self.coder.1.decode(SignedFeed.self, from: envelope) else { throw .unreadable }
        guard key.isValidSignature(signed.signature, for: signed.feed) else { throw .badSignature }
        guard let feed = try? Self.coder.1.decode(UpdateFeed.self, from: signed.feed) else { throw .unreadable }
        try check(feed)
        return feed
    }

    private func check(_ feed: UpdateFeed) throws(UpdateRefusal) {
        guard feed.channel == channel else { throw .otherChannel }
        guard feed.expires > now else { throw .expired }
        guard feed.sequence > sequence else { throw .replayed }
        guard Self.older(feed.minimumSystem, than: system) else { throw .needsNewerSystem(feed.minimumSystem) }
        guard feed.url.scheme == "https", hosts.contains(feed.url.host() ?? "") else { throw .unapprovedHost }
        guard Self.numbers(version).lexicographicallyPrecedes(Self.numbers(feed.version)) else { throw .notNewer }
    }

    /// Whether the download is the one the feed names: its size and hash.
    static func matches(_ data: Data, _ feed: UpdateFeed) throws(UpdateRefusal) {
        let hash = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        guard data.count == feed.size, hash == feed.sha256.lowercased() else { throw .damaged }
    }

    /// A version's numbers: "0.0.12" is [0, 0, 12], so 0.0.12 is past 0.0.9.
    static func numbers(_ version: String) -> [Int] {
        version.split(separator: ".").map { Int($0) ?? 0 }
    }

    /// A version as one growing number: 0.0.12 is 12, 0.1.0 is 1000.
    static func sequence(_ version: String) -> Int {
        (numbers(version) + [0, 0, 0]).prefix(3).reduce(0) { $0 * 1000 + $1 }
    }

    /// Whether `minimum` is this macOS or older.
    static func older(_ minimum: String, than system: OperatingSystemVersion) -> Bool {
        let own = [system.majorVersion, system.minorVersion, system.patchVersion]
        let wanted = numbers(minimum) + Array(repeating: 0, count: 3)
        return !own.lexicographicallyPrecedes(wanted.prefix(3))
    }

    /// Sign `feed` with the owner's key: update.json's bytes.
    static func sign(_ feed: UpdateFeed, with key: Curve25519.Signing.PrivateKey) throws -> Data {
        let bytes = try coder.0.encode(feed)
        return try coder.0.encode(SignedFeed(feed: bytes, signature: try key.signature(for: bytes)))
    }
}
