// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// makiniri-update, the owner's tool for updates: make the signing key
// once, then sign each release's feed. The private key stays in the file
// the owner names, outside the repository; only the public key is
// committed (app/Support/update-key.pub), and built into the app.

import CryptoKit
import Foundation

public enum UpdateTool {
    static let usage = """
        usage: makiniri-update keygen <private-key-file>
               makiniri-update sign <private-key-file> <Makiniri.zip> <version> <download-url> <minimum-macos> [days]
        """

    /// Run the tool; the exit status and what to print.
    public static func run(_ arguments: [String], now: Date = Date()) -> (status: Int32, message: String) {
        switch arguments.first {
        case "keygen" where arguments.count == 2: keygen(arguments[1])
        case "sign" where (6...7).contains(arguments.count): sign(Array(arguments.dropFirst()), now: now)
        default: (2, usage)
        }
    }

    /// A new key: the private half to `path` (readable by its owner
    /// only, never over an existing file), the public half printed.
    static func keygen(_ path: String) -> (status: Int32, message: String) {
        guard !FileManager.default.fileExists(atPath: path) else { return (1, "\(path) exists: not replaced") }
        let key = Curve25519.Signing.PrivateKey()
        let secret = Data(key.rawRepresentation.base64EncodedString().utf8)
        guard FileManager.default.createFile(atPath: path, contents: secret,
                                             attributes: [.posixPermissions: 0o600]) else {
            return (1, "could not write \(path)")
        }
        return (0, key.publicKey.rawRepresentation.base64EncodedString())
    }

    /// update.json for a release, written beside its zip.
    static func sign(_ arguments: [String], now: Date) -> (status: Int32, message: String) {
        let zip = URL(fileURLWithPath: arguments[1])
        let text = try? String(contentsOfFile: arguments[0], encoding: .utf8)
        guard let raw = text.flatMap({ Data(base64Encoded: $0.trimmingCharacters(in: .whitespacesAndNewlines)) }),
              let key = try? Curve25519.Signing.PrivateKey(rawRepresentation: raw),
              let data = try? Data(contentsOf: zip), let url = URL(string: arguments[3]) else {
            return (1, "could not read the key or the zip")
        }
        let days = Double(arguments.count == 6 ? arguments[5] : "90") ?? 90
        let feed = UpdateFeed(sequence: UpdatePolicy.sequence(arguments[2]), expires: now + days * 86_400,
                              version: arguments[2], minimumSystem: arguments[4], url: url,
                              sha256: SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined(),
                              size: data.count)
        let out = zip.deletingLastPathComponent().appending(path: "update.json")
        guard (try? UpdatePolicy.sign(feed, with: key).write(to: out)) != nil else {
            return (1, "could not write \(out.path)")
        }
        return (0, out.path)
    }
}
