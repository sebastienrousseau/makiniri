// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// A minimal Unix stream socket carrying one bounded line each way.

import Darwin
import Foundation

public enum LineSocket {
    /// Listen on `path`, replacing a stale socket. Returns the fd.
    public static func listen(at path: String) -> Int32? {
        unlink(path)
        // A failed socket() gives -1, which bind() then refuses: one path.
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        // A burst of clients (a bar starting several at once) waits to be
        // accepted rather than being refused.
        guard withAddress(path, { bind(fd, $0, $1) }) == 0, Darwin.listen(fd, SOMAXCONN) == 0 else {
            close(fd)
            return nil
        }
        chmod(path, 0o600)
        return fd
    }

    /// Send one line to the socket at `path` and return the reply.
    public static func request(_ line: String, to path: String) -> String? {
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        defer { close(fd) }
        bound(fd)
        guard withAddress(path, { Darwin.connect(fd, $0, $1) }) == 0 else { return nil }
        write(fd, line + "\n")
        return readLine(fd)
    }

    /// A connection to the socket at `path`, its reads and writes bounded
    /// by `patience`; nil when nothing listens there.
    public static func connect(to path: String) -> Int32? {
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        bound(fd)
        guard withAddress(path, { Darwin.connect(fd, $0, $1) }) == 0 else {
            close(fd)
            return nil
        }
        return fd
    }

    /// How long one read or write may wait. A peer that stops answering
    /// gives a nil reply after this, never a wait without end.
    public static let patience = timeval(tv_sec: 5, tv_usec: 0)

    /// Bound every read and write on `fd` by `patience`, and make a write
    /// to a peer that hung up fail with EPIPE instead of raising SIGPIPE,
    /// which would end the whole process.
    public static func bound(_ fd: Int32) {
        var limit = patience
        let size = socklen_t(MemoryLayout<timeval>.size)
        setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &limit, size)
        setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &limit, size)
        var enabled: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &enabled, socklen_t(MemoryLayout<Int32>.size))
    }

    /// Read up to one line (bounded), without the newline.
    public static func readLine(_ fd: Int32) -> String? {
        var buffer = [UInt8](repeating: 0, count: 128)
        let count = read(fd, &buffer, buffer.count)
        guard count > 0 else { return nil }
        guard let text = String(bytes: buffer[0..<count], encoding: .utf8) else { return nil }
        return text.split(separator: "\n", maxSplits: 1).first.map(String.init) ?? ""
    }

    public static func write(_ fd: Int32, _ text: String) {
        let bytes = Array(text.utf8)
        _ = bytes.withUnsafeBufferPointer { Darwin.write(fd, $0.baseAddress, $0.count) }
    }

    private static func withAddress(_ path: String, _ body: (UnsafePointer<sockaddr>, socklen_t) -> Int32) -> Int32 {
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        let bytes = Array(path.utf8)
        guard bytes.count < MemoryLayout.size(ofValue: address.sun_path) else { return -1 }
        withUnsafeMutableBytes(of: &address.sun_path) { raw in
            raw.copyBytes(from: bytes)
        }
        let size = socklen_t(MemoryLayout<sockaddr_un>.size)
        return withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { body($0, size) }
        }
    }
}
