// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// Updates (2026-12-20): a release is believed only with a good signature
// from the owner's key, for this channel, unexpired, past the installed
// sequence, for this macOS, from an approved host and newer; its download
// only with the named size and hash, and an app signed as this one.

import AppKit
import CryptoKit
import Foundation
import Testing
@testable import MakiniriHost

@MainActor @Suite(.serialized) struct UpdateTests {
    let key = Curve25519.Signing.PrivateKey()
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let system = OperatingSystemVersion(majorVersion: 26, minorVersion: 2, patchVersion: 0)

    func feed(_ change: (inout UpdateFeed) -> Void = { _ in }) -> UpdateFeed {
        var feed = UpdateFeed(sequence: 2, expires: now + 3600, version: "0.0.2", minimumSystem: "26.0",
                              url: URL(string: "https://github.com/x/Makiniri.zip")!, sha256: "00", size: 1)
        change(&feed)
        return feed
    }

    func policy(version: String = "0.0.1") -> UpdatePolicy {
        UpdatePolicy(key: key.publicKey, version: version, sequence: UpdatePolicy.sequence(version), system: system,
                     now: now)
    }

    func refusal(_ envelope: Data, _ policy: UpdatePolicy? = nil) -> UpdateRefusal? {
        do {
            _ = try (policy ?? self.policy()).believe(envelope)
            return nil
        } catch {
            return error
        }
    }

    @Test func onlyASignedNewerFeedForThisMacIsBelieved() throws {
        let good = try UpdatePolicy.sign(feed(), with: key)
        #expect(try policy().believe(good) == feed())
        let cases: [(UpdateFeed, UpdateRefusal)] = [
            (feed { $0.channel = "beta" }, .otherChannel), (feed { $0.expires = now - 1 }, .expired),
            (feed { $0.sequence = 1 }, .replayed), (feed { $0.minimumSystem = "26.3" }, .needsNewerSystem("26.3")),
            (feed { $0.url = URL(string: "http://github.com/x.zip")! }, .unapprovedHost),
            (feed { $0.url = URL(string: "https://evil.example/x.zip")! }, .unapprovedHost),
            (feed { $0.url = URL(string: "https:/x.zip")! }, .unapprovedHost),
            (feed { $0.version = "0.0.1" }, .notNewer)
        ]
        for (bad, why) in cases {
            #expect(refusal(try UpdatePolicy.sign(bad, with: key)) == why, "\(why)")
        }
        let stranger = try UpdatePolicy.sign(feed(), with: Curve25519.Signing.PrivateKey())
        #expect(refusal(stranger) == .badSignature, "another key")
        var signed = try JSONDecoder().decode(SignedFeed.self, from: good)
        var bytes = signed.feed
        bytes[bytes.count / 2] ^= 1
        signed = SignedFeed(feed: bytes, signature: signed.signature)
        #expect(refusal(try JSONEncoder().encode(signed)) == .badSignature, "one bit changed")
        #expect(refusal(Data("not json".utf8)) == .unreadable)
        let junk = Data("[]".utf8)
        let wrapped = try JSONEncoder().encode(SignedFeed(feed: junk, signature: try key.signature(for: junk)))
        #expect(refusal(wrapped) == .unreadable, "signed, but not a feed")
    }

    @Test func versionsAndDownloadsCompareByNumber() throws {
        #expect(UpdatePolicy.sequence("0.0.12") == 12 && UpdatePolicy.sequence("0.1.0") == 1000)
        #expect(UpdatePolicy.sequence("1.2") == 1_002_000 && UpdatePolicy.numbers("1.x") == [1, 0])
        #expect(UpdatePolicy.older("26.2", than: system) && !UpdatePolicy.older("27", than: system))
        let data = Data("zip".utf8)
        let hash = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        try UpdatePolicy.matches(data, feed { $0.sha256 = hash.uppercased(); $0.size = 3 })
        #expect(throws: UpdateRefusal.damaged) { try UpdatePolicy.matches(data, feed { $0.sha256 = hash }) }
        #expect(throws: UpdateRefusal.damaged) { try UpdatePolicy.matches(data, feed { $0.size = 3 }) }
    }

    /// A folder of its own, removed afterwards.
    func scratch() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appending(path: "makiniri-update-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    /// A release of Calculator (signed by Apple), as a feed and its zip.
    func release(in folder: URL) throws -> (envelope: Data, zip: Data) {
        let zip = folder.appending(path: "release.zip")
        let ditto = Process()
        ditto.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        ditto.arguments = ["-c", "-k", "--keepParent", "/System/Applications/Calculator.app", zip.path]
        try ditto.run()
        ditto.waitUntilExit()
        let data = try Data(contentsOf: zip)
        let hash = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        let described = feed { $0.sha256 = hash; $0.size = data.count }
        return (try UpdatePolicy.sign(described, with: key), data)
    }

    @Test func aGoodReleaseIsStagedThenPutInPlaceOnQuit() async throws {
        let folder = try scratch()
        defer { try? FileManager.default.removeItem(at: folder) }
        let (envelope, zip) = try release(in: folder)
        let installed = folder.appending(path: "Applications/Calculator.app")
        try FileManager.default.createDirectory(at: installed, withIntermediateDirectories: true)
        let updater = Updater(policy: policy(), feedURL: URL(fileURLWithPath: "/feed"), app: installed,
                              folder: folder.appending(path: "staging"))
        #expect(updater.requirement == nil, "an unsigned folder has no team")
        updater.requirement = "anchor apple"
        updater.fetch = { $0.path == "/feed" ? envelope : zip }
        #expect(await updater.check() == "Makiniri 0.0.2 is ready. It is installed when you quit Makiniri.")
        #expect(updater.staged?.version == "0.0.2")
        #expect(updater.install() && updater.staged == nil)
        #expect(Updater.signed(installed, "anchor apple"), "the new app is in place")
        #expect(!updater.install(), "nothing left to install")
        // Signed, but not by this team: refused.
        updater.requirement = "anchor apple generic and certificate leaf[subject.OU] = \"NOTATEAM00\""
        #expect(await updater.check().hasSuffix("did not pass Makiniri's checks."))
        updater.requirement = nil
        #expect(await updater.check().hasSuffix("did not pass Makiniri's checks."), "an unsigned build installs none")
        updater.fetch = { $0.path == "/feed" ? envelope : Data("not a zip".utf8) }
        #expect(await updater.check().hasSuffix("did not pass Makiniri's checks."), "a damaged download")
    }

    @Test func eachOtherOutcomeIsSaid() async throws {
        let folder = try scratch()
        defer { try? FileManager.default.removeItem(at: folder) }
        let unkeyed = Updater(policy: nil, feedURL: URL(fileURLWithPath: "/feed"), app: folder, folder: folder)
        #expect(await unkeyed.check() == "This copy of Makiniri cannot update itself.")
        let updater = Updater(policy: policy(version: "0.0.2"), feedURL: URL(fileURLWithPath: "/feed"), app: folder,
                              folder: folder)
        updater.fetch = { _ in throw URLError(.notConnectedToInternet) }
        #expect(await updater.check() == "Could not reach the update server.")
        let (envelope, _) = try release(in: folder)
        updater.fetch = { _ in envelope }
        #expect(await updater.check() == "Makiniri 0.0.2 is up to date.")
        updater.fetch = { _ in Data("{}".utf8) }
        #expect(await updater.check().hasSuffix("did not pass Makiniri's checks."))
        // Xcode is signed by a team; Calculator, by Apple, has none.
        let xcode = URL(fileURLWithPath: "/Applications/Xcode.app")
        if FileManager.default.fileExists(atPath: xcode.path) {
            let rule = try #require(Updater.requirement(of: xcode))
            #expect(rule == "anchor apple generic and certificate leaf[subject.OU] = \"59GAB85EFG\"")
        }
        #expect(Updater.requirement(of: URL(fileURLWithPath: "/System/Applications/Calculator.app")) == nil)
        #expect(!Updater.signed(folder, "anchor apple") && !Updater.signed(xcode, "not a requirement"))
        let running = Updater.running()
        #expect(running.policy == nil && running.feedURL == Updater.feed, "this test build carries no key")
        // A bundle with the owner's key in its Info.plist believes it.
        let bundled = folder.appending(path: "Keyed.app/Contents")
        try FileManager.default.createDirectory(at: bundled, withIntermediateDirectories: true)
        let info: [String: Any] = ["CFBundleShortVersionString": "0.0.3", "CFBundleIdentifier": "keyed.test",
                                   Updater.keyName: key.publicKey.rawRepresentation.base64EncodedString()]
        try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
            .write(to: bundled.appending(path: "Info.plist"))
        let keyed = Updater.running(try #require(Bundle(url: folder.appending(path: "Keyed.app"))))
        #expect(keyed.policy?.version == "0.0.3" && keyed.policy?.sequence == 3)
        // The default fetch reads what a URL holds.
        let file = folder.appending(path: "feed.json")
        try Data("feed".utf8).write(to: file)
        #expect(try await keyed.fetch(file) == Data("feed".utf8))
    }

    @Test func theToolMakesAKeyAndSignsARelease() throws {
        let folder = try scratch()
        defer { try? FileManager.default.removeItem(at: folder) }
        #expect(UpdateTool.run([]).status == 2 && UpdateTool.run(["sign"]).message == UpdateTool.usage)
        let secret = folder.appending(path: "update.key").path
        let made = UpdateTool.run(["keygen", secret])
        #expect(made.status == 0 && made.message.count == 44)
        let attributes = try FileManager.default.attributesOfItem(atPath: secret)
        #expect(attributes[.posixPermissions] as? Int == 0o600, "readable by its owner only")
        #expect(UpdateTool.run(["keygen", secret]).message.hasSuffix("exists: not replaced"))
        #expect(UpdateTool.run(["keygen", "/nonexistent/folder/key"]).status == 1)
        let zip = folder.appending(path: "Makiniri.zip")
        try Data("zip".utf8).write(to: zip)
        let args = ["sign", secret, zip.path, "0.0.2", "https://github.com/x/Makiniri.zip", "26.0"]
        let signed = UpdateTool.run(args, now: now)
        #expect(signed.status == 0 && signed.message.hasSuffix("update.json"))
        let raw = try #require(Data(base64Encoded: made.message))
        let believer = UpdatePolicy(key: try Curve25519.Signing.PublicKey(rawRepresentation: raw), version: "0.0.1",
                                    sequence: 1, system: system, now: now)
        let release = try believer.believe(try Data(contentsOf: folder.appending(path: "update.json")))
        #expect(release.version == "0.0.2" && release.size == 3 && release.expires == now + 90 * 86_400)
        #expect(UpdateTool.run(args + ["7"], now: now).status == 0)
        #expect(UpdateTool.run(args + ["soon"], now: now).status == 0, "not a number: 90 days")
        #expect(UpdateTool.run(["sign", zip.path] + args.dropFirst(2), now: now).status == 1, "not a key")
        try FileManager.default.removeItem(at: folder.appending(path: "update.json"))
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: folder.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path) }
        #expect(UpdateTool.run(args, now: now).message.hasPrefix("could not write"))
        // The tool itself: usage and status 2 without arguments.
        let tool = Process()
        tool.executableURL = URL(fileURLWithPath: Binaries.path("makiniri-update"))
        tool.standardError = FileHandle.nullDevice
        try tool.run()
        tool.waitUntilExit()
        #expect(tool.terminationStatus == 2)
    }

    @Test func settingsOfferUpdatesAndRestartWhenOneIsReady() async throws {
        let suite = "makiniri-updates-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let folder = try scratch()
        defer { try? FileManager.default.removeItem(at: folder) }
        let plain = UpdateControls(updater: Updater(policy: nil, feedURL: folder, app: folder, folder: folder),
                                   defaults: defaults)
        plain.quit() // no app delegate here: nothing quits
        defaults.set(false, forKey: UpdateControls.key)
        let turnedOff = UpdateControls(updater: plain.updater, defaults: defaults)
        #expect(!turnedOff.isOn && turnedOff.automatic.state == .off, "turned off stays off")
        defaults.removeObject(forKey: UpdateControls.key)
        let (envelope, zip) = try release(in: folder)
        let installed = folder.appending(path: "Calculator.app")
        try FileManager.default.createDirectory(at: installed, withIntermediateDirectories: true)
        let updater = Updater(policy: policy(), feedURL: URL(fileURLWithPath: "/feed"), app: installed,
                              folder: folder.appending(path: "staging"))
        updater.requirement = "anchor apple"
        updater.fetch = { $0.path == "/feed" ? envelope : zip }
        let controls = UpdateControls(updater: updater, defaults: defaults)
        var events: [String] = []
        controls.relaunch = { events.append("relaunch \($0.lastPathComponent)") }
        controls.quit = { events.append("quit") }
        #expect(controls.isOn && controls.automatic.state == .on && controls.restart.isHidden, "on by default")
        controls.restartNow()
        #expect(events.isEmpty && controls.note.stringValue == "The update could not be installed.")
        controls.interval = 0.05
        controls.schedule()
        #expect(controls.note.stringValue == "Checking…" && controls.timer != nil)
        // The first check, and the timer's: unpacking and checking the
        // signature can take seconds while the whole suite runs.
        let deadline = Date().addingTimeInterval(10)
        while controls.restart.isHidden && Date() < deadline { try await Task.sleep(for: .milliseconds(50)) }
        #expect(!controls.restart.isHidden && controls.restart.title == "Restart to Update to 0.0.2")
        controls.restartNow()
        #expect(events == ["relaunch Calculator.app", "quit"])
        controls.automatic.state = .off
        controls.toggle()
        #expect(!controls.isOn && controls.timer == nil && defaults.bool(forKey: UpdateControls.key) == false)
        _ = await updater.check()
        #expect(updater.staged != nil)
        controls.quitting()
        #expect(updater.staged == nil, "quitting puts it in place")
        Updater.relaunch(URL(fileURLWithPath: "/nonexistent.app"), after: 999_999) // gone: opens nothing
    }
}
