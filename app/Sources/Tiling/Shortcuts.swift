// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// The person's own shortcuts, as macOS's Keyboard settings keep theirs:
// any action may take another chord, or none, and Restore Defaults puts
// niri's back. Kept in the app's defaults, read at launch.

import Carbon.HIToolbox
import Foundation

/// A key and its modifiers (Carbon's flags), as macOS's menus write it.
public struct Chord: Hashable, Sendable {
    public let key: Int
    public let modifiers: Int
    /// How the key is written: "R", "←", "⇞".
    public let glyph: String

    public init(key: Int, modifiers: Int, glyph: String) {
        self.key = key
        self.modifiers = modifiers
        self.glyph = glyph
    }

    /// The chord as macOS writes it: ⌃⌥⇧⌘ in that order, then the key.
    public var text: String {
        [(controlKey, "⌃"), (optionKey, "⌥"), (shiftKey, "⇧"), (cmdKey, "⌘")]
            .filter { modifiers & $0.0 != 0 }.map(\.1).joined() + glyph
    }

    /// As kept in the defaults: "key modifiers glyph".
    var stored: String { "\(key) \(modifiers) \(glyph)" }

    init?(stored: String) {
        let parts = stored.split(separator: " ", maxSplits: 2).map(String.init)
        guard parts.count == 3, let key = Int(parts[0]), let modifiers = Int(parts[1]) else { return nil }
        self.init(key: key, modifiers: modifiers, glyph: parts[2])
    }
}

/// Whether a chord may be given to an action.
public enum ChordCheck: Equatable, Sendable {
    case fine
    /// Allowed, with what it costs.
    case warn(String)
    /// Not allowed, and why.
    case refused(String)
}

public enum Shortcuts {
    static let key = "shortcuts"
    /// The chords the person chose; an action set to none is off.
    nonisolated(unsafe) static var chosen: [StripAction: Chord?] = [:]

    /// The chords macOS itself answers, whichever app is in front.
    static let system: Set<[Int]> = [
        [kVK_Space, cmdKey], [kVK_Tab, cmdKey], [kVK_Tab, cmdKey | shiftKey], [kVK_ANSI_Q, controlKey | cmdKey],
        [kVK_ANSI_F, controlKey | cmdKey], [kVK_Space, controlKey | cmdKey], [kVK_ANSI_3, shiftKey | cmdKey],
        [kVK_ANSI_4, shiftKey | cmdKey], [kVK_ANSI_5, shiftKey | cmdKey], [kVK_Escape, optionKey | cmdKey],
        [kVK_ANSI_D, optionKey | cmdKey], [kVK_ANSI_H, optionKey | cmdKey], [kVK_ANSI_W, optionKey | cmdKey],
        [kVK_ANSI_M, optionKey | cmdKey], [kVK_ANSI_Q, cmdKey], [kVK_ANSI_H, cmdKey], [kVK_ANSI_M, cmdKey]
    ]

    /// Read the person's chords from `defaults`.
    public static func load(_ defaults: UserDefaults) {
        let saved = defaults.dictionary(forKey: key) as? [String: String] ?? [:]
        chosen = [:]
        for (raw, value) in saved {
            // An unknown action or a damaged chord keeps niri's key.
            guard let action = UInt32(raw).flatMap(StripAction.init(rawValue:)),
                  let chord = value == "off" ? .some(nil) : Chord(stored: value).map(Optional.some) else { continue }
            chosen[action] = chord
        }
    }

    /// Give `action` the chord, or none (off), unless it is refused.
    public static func set(_ chord: Chord?, for action: StripAction, in defaults: UserDefaults) -> ChordCheck {
        let verdict = chord.map { check($0, for: action) } ?? .fine
        if case .refused = verdict { return verdict }
        chosen[action] = .some(chord)
        save(defaults)
        return verdict
    }

    /// niri's key again, for one action.
    public static func reset(_ action: StripAction, in defaults: UserDefaults) {
        chosen[action] = nil
        save(defaults)
    }

    /// niri's keys again, for every action.
    public static func restore(_ defaults: UserDefaults) {
        chosen = [:]
        defaults.removeObject(forKey: key)
    }

    /// Whether `chord` may be `action`'s: not one macOS answers, not
    /// another action's, and with ⌃ or ⌥ unless the person accepts that
    /// apps lose it while tiling.
    public static func check(_ chord: Chord, for action: StripAction) -> ChordCheck {
        if system.contains([chord.key, chord.modifiers]) {
            return .refused("\(chord.text) is macOS's own.")
        }
        if let other = StripAction.allCases.first(where: { $0 != action && $0.chord == chord }) {
            return .refused("\(chord.text) already does “\(other.summary)”.")
        }
        if chord.modifiers & (controlKey | optionKey) == 0 {
            return chord.modifiers & cmdKey == 0
                ? .refused("A shortcut needs Command, Option or Control.")
                : .warn("While tiling, \(chord.text) is Makiniri's: apps no longer get it.")
        }
        return .fine
    }

    private static func save(_ defaults: UserDefaults) {
        var saved: [String: String] = [:]
        for (action, chord) in chosen {
            saved[String(action.rawValue)] = chord?.stored ?? "off"
        }
        defaults.set(saved, forKey: key)
    }
}
