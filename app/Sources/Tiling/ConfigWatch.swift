// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// The config file, read again whenever it changes, as niri reloads its
// own: a save applies within a second. It checks the file's size, date
// and inode each second, which catches an edit in place, an editor's
// save by renaming, and a file made or removed after launch; watching
// the folder would miss the first.
//
// Data: where the file is, the model that reads it, what it was last
// seen as, and the last reading.

import Foundation

@MainActor
public final class ConfigWatch {
    /// What a file was seen as: nil when there is none.
    struct Stamp: Equatable {
        let size: Int64
        let seconds: Int
        let nanoseconds: Int
        let inode: UInt64
    }

    public let url: URL
    private let strip: URL
    private let changed: (ConfigFile?) -> Void
    private var seen: Stamp?
    private var timer: Timer?
    /// The last reading; nil when there is no file.
    public private(set) var file: ConfigFile?

    /// Read the file at `url` now, give it to `changed`, and again each
    /// time it changes, checking every `every` seconds.
    public init(url: URL, strip: URL, every: TimeInterval = 1, changed: @escaping (ConfigFile?) -> Void) {
        self.url = url
        self.strip = strip
        self.changed = changed
        seen = Self.stamp(url)
        file = ConfigFile.read(url, strip: strip)
        changed(file)
        timer = Timer.scheduledTimer(withTimeInterval: every, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.check() }
        }
    }

    /// Read the file again if it changed since it was last seen.
    func check() {
        let now = Self.stamp(url)
        guard now != seen else { return }
        seen = now
        file = ConfigFile.read(url, strip: strip)
        changed(file)
    }

    /// Stop checking.
    public func stop() {
        timer?.invalidate()
        timer = nil
    }

    static func stamp(_ url: URL) -> Stamp? {
        var info = stat()
        guard stat(url.path, &info) == 0 else { return nil }
        return Stamp(size: info.st_size, seconds: info.st_mtimespec.tv_sec, nanoseconds: info.st_mtimespec.tv_nsec,
                     inode: info.st_ino)
    }
}
