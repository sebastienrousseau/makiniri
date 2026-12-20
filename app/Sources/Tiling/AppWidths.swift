// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// Per-app widths, as niri's `default-column-width` window rule: an app's
// window joins the strip at the width the person chose for that app.
// Chosen in the menu, or in ~/.config/makiniri/apps.conf, one rule per
// line, `BUNDLE-ID WIDTH`:
//
//     # Safari fills the screen; Terminal takes half.
//     com.apple.Safari    full
//     com.apple.Terminal  1/2

import Foundation

public enum AppWidths {
    /// The widths offered, by name, widest first.
    public static let choices: [(name: String, share: Double)] = [
        ("full", 1), ("3/4", 0.75), ("2/3", 2.0 / 3.0), ("1/2", 0.5), ("1/3", 1.0 / 3.0), ("1/4", 0.25)
    ]

    /// Where the rules file is: `MAKINIRI_CONFIG`'s folder, else
    /// ~/.config/makiniri.
    public static func file(environment: [String: String] = ProcessInfo.processInfo.environment) -> URL {
        let folder = environment["MAKINIRI_CONFIG"].map { URL(fileURLWithPath: $0) }
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".config/makiniri")
        return folder.appendingPathComponent("apps.conf")
    }

    /// The rules in `text`, by bundle ID; a blank line, a `#` comment and
    /// a line not understood are skipped, and the last rule for an app wins.
    public static func parse(_ text: String) -> [String: Double] {
        var rules: [String: Double] = [:]
        for line in text.split(whereSeparator: \.isNewline) {
            let words = line.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false)[0]
                .split(whereSeparator: \.isWhitespace)
            guard words.count == 2, let share = share(named: String(words[1])) else { continue }
            rules[String(words[0])] = share
        }
        return rules
    }

    /// The rules in the file, none when it cannot be read.
    public static func read(_ url: URL = file()) -> [String: Double] {
        (try? String(contentsOf: url, encoding: .utf8)).map(parse) ?? [:]
    }

    /// The share a width's name stands for.
    public static func share(named name: String) -> Double? {
        choices.first { $0.name == name.lowercased() }?.share
    }

    /// The name of a share, when it is one of the choices.
    public static func name(of share: Double) -> String? {
        choices.first { abs($0.share - share) < 0.001 }?.name
    }
}

// The tiler's side of the rules: an app's windows take its width.
extension Tiler {
    /// Give every window of `app` held now `share` of its screen.
    func resize(app: String, share: Double) -> Result<Void, StripError> {
        let ids = app == Self.unnamed ? [] : tiled.filter { $0.value.app == app }.keys.sorted()
        return ids.isEmpty ? .success(()) : run(ids.map { "share \(share) \($0)" })
    }

    /// What `RealWindows.app` names an app without a bundle ID; a width
    /// rule never applies to it, as it would reach every such app.
    static let unnamed = "-"

    /// The width rule for `app`'s windows, if any.
    func rule(for app: String) -> Double? {
        (app == Self.unnamed ? nil : widths[app]) ?? defaultShare
    }
}
