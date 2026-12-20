// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// Keeping Makiniri up to date, outside the App Store (which updates its
// own apps): read the release's signed feed, download the app it names,
// check its size, hash and code signature (the same team as the app
// running), unpack it beside, and put it in place when Makiniri quits,
// so nothing is interrupted. Nothing is installed that fails a check.

import CryptoKit
import Foundation
import Security

@MainActor
final class Updater {
    typealias Fetch = @Sendable (URL) async throws -> Data

    /// Where each release's feed is: the latest GitHub release for now.
    static let feed = URL(string: "https://github.com/sebastienrousseau/makiniri/releases/latest/download/update.json")
    /// The Info.plist key holding the owner's public key, base64.
    static let keyName = "MakiniriUpdateKey"

    let policy: UpdatePolicy?
    let feedURL: URL?
    let app: URL
    let folder: URL
    var fetch: Fetch = { try await URLSession.shared.data(from: $0).0 }
    /// The code signature a new app must satisfy; nil for a build that
    /// is not signed by a team, which cannot update itself.
    var requirement: String?
    /// The release unpacked and checked, waiting for Makiniri to quit.
    private(set) var staged: (version: String, app: URL)?

    init(policy: UpdatePolicy?, feedURL: URL?, app: URL, folder: URL) {
        self.policy = policy
        self.feedURL = feedURL
        self.app = app
        self.folder = folder
        requirement = Self.requirement(of: app)
    }

    /// The updater of the app running, from its bundle.
    static func running(_ bundle: Bundle = .main) -> Updater {
        let version = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
        let key = (bundle.object(forInfoDictionaryKey: keyName) as? String).flatMap { Data(base64Encoded: $0) }
            .flatMap { try? Curve25519.Signing.PublicKey(rawRepresentation: $0) }
        let policy = key.map { UpdatePolicy(key: $0, version: version, sequence: UpdatePolicy.sequence(version)) }
        let support = FileManager.default.temporaryDirectory.appending(path: "Makiniri Updates")
        return Updater(policy: policy, feedURL: feed, app: bundle.bundleURL, folder: support)
    }

    /// Look for a newer release and get it ready; says what happened.
    func check() async -> String {
        guard let policy, let feedURL else { return "This copy of Makiniri cannot update itself." }
        guard let envelope = try? await fetch(feedURL) else { return "Could not reach the update server." }
        do {
            let feed = try policy.believe(envelope)
            let zip = try await download(feed)
            staged = (feed.version, try unpack(zip, feed.version))
            return "Makiniri \(feed.version) is ready. It is installed when you quit Makiniri."
        } catch UpdateRefusal.notNewer, UpdateRefusal.replayed {
            return "Makiniri \(policy.version) is up to date."
        } catch {
            return "An update was found but not installed: it did not pass Makiniri's checks."
        }
    }

    private func download(_ feed: UpdateFeed) async throws -> Data {
        let zip = try await fetch(feed.url)
        try UpdatePolicy.matches(zip, feed)
        return zip
    }

    /// Unpack `zip` beside, and check the app in it is signed as this one.
    func unpack(_ zip: Data, _ version: String) throws -> URL {
        let into = folder.appending(path: version)
        try? FileManager.default.removeItem(at: into)
        try FileManager.default.createDirectory(at: into, withIntermediateDirectories: true)
        let file = into.appending(path: "Makiniri.zip")
        try zip.write(to: file)
        let ditto = Process()
        ditto.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        ditto.arguments = ["-x", "-k", file.path, into.path]
        try ditto.run()
        ditto.waitUntilExit()
        let new = into.appending(path: app.lastPathComponent)
        guard ditto.terminationStatus == 0, let requirement, Self.signed(new, requirement) else {
            throw UpdateRefusal.damaged
        }
        return new
    }

    /// Put the staged release in place of the app; true when it was.
    @discardableResult
    func install() -> Bool {
        guard let staged else { return false }
        self.staged = nil
        return (try? FileManager.default.replaceItemAt(app, withItemAt: staged.app)) != nil
    }

    /// Whether `app` is validly signed and meets `requirement`.
    static func signed(_ app: URL, _ requirement: String) -> Bool {
        var code: SecStaticCode?
        var rule: SecRequirement?
        guard SecStaticCodeCreateWithPath(app as CFURL, [], &code) == errSecSuccess, let code,
              SecRequirementCreateWithString(requirement as CFString, [], &rule) == errSecSuccess else { return false }
        return SecStaticCodeCheckValidity(code, SecCSFlags(rawValue: kSecCSCheckAllArchitectures), rule)
            == errSecSuccess
    }

    /// The requirement a new app must meet: Apple's certificate chain
    /// and this app's team. Nil when this app has no team.
    static func requirement(of app: URL) -> String? {
        var code: SecStaticCode?
        var info: CFDictionary?
        guard SecStaticCodeCreateWithPath(app as CFURL, [], &code) == errSecSuccess, let code,
              SecCodeCopySigningInformation(code, SecCSFlags(rawValue: kSecCSSigningInformation), &info)
                == errSecSuccess,
              let team = (info as? [String: Any])?[kSecCodeInfoTeamIdentifier as String] as? String else { return nil }
        return "anchor apple generic and certificate leaf[subject.OU] = \"\(team)\""
    }
}
