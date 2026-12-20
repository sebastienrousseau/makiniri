// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// The recovery journal (plan P1.14): before Makiniri moves a window it
// records where the window was and where it is being sent, so a later
// Makiniri can put it back after a crash, a forced quit or a power cut.
// It names apps and counts windows, never titles (F33).

import Foundation

/// Every window Makiniri holds: where it was before, and where it may be
/// now (where it was last placed, and where it is being sent).
struct Journal: Codable, Equatable {
    static let schema = 1

    struct Entry: Codable, Equatable {
        let pid: pid_t
        /// When its process started (`RealWindows.started`); absent in a
        /// journal from the withdrawn 0.0.1 pre-release, when the pid and app alone name it.
        var started: UInt64?
        /// The app's bundle ID, or "-".
        let app: String
        let original: CGRect
        let places: [CGRect]
    }

    var schema = Journal.schema
    var windows: [Entry] = []
}

/// The journal's files in a private directory: the current generation,
/// written by atomic replacement, and the one before it.
struct JournalStore {
    enum Read: Equatable {
        case none
        case journal(Journal)
        /// There is a journal, but this Makiniri cannot use it.
        case unreadable(String)
    }

    let directory: URL
    var current: URL { directory.appendingPathComponent("journal.json") }
    var previous: URL { directory.appendingPathComponent("journal.previous.json") }
    var setAside: URL { directory.appendingPathComponent("journal.unreadable.json") }
    var lock: URL { directory.appendingPathComponent("tiling.lock") }

    /// `MAKINIRI_STATE`, or Makiniri's folder in Application Support.
    static func directory(_ environment: [String: String]) -> URL {
        environment["MAKINIRI_STATE"].map { URL(fileURLWithPath: $0) }
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support/Makiniri")
    }

    /// Keep the generation on disk as the previous one, then replace the
    /// current one in a single rename.
    func write(_ journal: Journal) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        if FileManager.default.fileExists(atPath: current.path) {
            _ = rename(current.path, previous.path)
        }
        try JSONEncoder().encode(journal).write(to: current, options: .atomic)
    }

    /// The current generation, or the previous one when the current is
    /// missing or damaged.
    func read() -> Read {
        let found = [current, previous].compactMap { try? Data(contentsOf: $0) }
        guard !found.isEmpty else { return .none }
        let decoded = found.compactMap { try? JSONDecoder().decode(Journal.self, from: $0) }
        guard let journal = decoded.first else { return .unreadable("the recovery journal is damaged") }
        guard journal.schema == Journal.schema else {
            return .unreadable("the recovery journal is from another version of Makiniri")
        }
        return .journal(journal)
    }

    /// Move a journal this Makiniri cannot use out of the way, kept for a
    /// person to read.
    func putAside() {
        _ = rename(previous.path, setAside.path)
        _ = rename(current.path, setAside.path)
    }

    func clear() {
        _ = unlink(current.path)
        _ = unlink(previous.path)
    }
}

/// The right to tile: a lock held for the whole session, released by the
/// system if the process dies, and the journal written under it.
@MainActor
final class JournalClaim {
    let store: JournalStore
    private var descriptor: Int32
    private var written: Journal?

    private init(store: JournalStore, descriptor: Int32) {
        self.store = store
        self.descriptor = descriptor
    }

    /// The lock, or nil when another Makiniri holds it or the directory
    /// cannot be made.
    static func take(_ store: JournalStore) -> JournalClaim? {
        try? FileManager.default.createDirectory(at: store.directory, withIntermediateDirectories: true,
                                                 attributes: [.posixPermissions: 0o700])
        let descriptor = open(store.lock.path, O_RDWR | O_CREAT | O_CLOEXEC, 0o600)
        guard descriptor >= 0 else { return nil }
        guard flock(descriptor, LOCK_EX | LOCK_NB) == 0 else {
            close(descriptor)
            return nil
        }
        return JournalClaim(store: store, descriptor: descriptor)
    }

    var isHeld: Bool { descriptor >= 0 }

    /// Write the journal, unless it is the one on disk already. Throws
    /// once the claim is released: nothing may move without a record.
    func record(_ journal: Journal) throws {
        guard isHeld else { throw CocoaError(.fileWriteNoPermission) }
        guard journal != written else { return }
        try store.write(journal)
        written = journal
    }

    /// Every window is back: forget the journal, then let go of the lock.
    func finish() {
        guard isHeld else { return }
        store.clear()
        release()
    }

    /// Let go of the lock and keep the journal.
    func release() {
        guard isHeld else { return }
        close(descriptor)
        descriptor = -1
    }
}
