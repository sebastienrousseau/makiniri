// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// Report a Problem: a GitHub issue the person reads and sends; Makiniri
// sends nothing itself.

import AppKit
import Testing
@testable import MakiniriHost

@MainActor struct ProblemReportTests {
    /// The owner (2026-12-20): a report should reach the developer, as a
    /// GitHub issue.
    @Test func theLinkFillsTheBugForm() throws {
        let report = "Makiniri 0.0.1 capability report\nallowed  2\t0\tFinder\tcom.apple.finder & more"
        let link = try #require(ProblemReport.link(report: report, mac: "Mac16,1, 2 displays"))
        let parts = try #require(URLComponents(url: link, resolvingAgainstBaseURL: false))
        #expect(link.absoluteString.hasPrefix(ProblemReport.issues + "?"))
        let fields = Dictionary(uniqueKeysWithValues: (parts.queryItems ?? []).map { ($0.name, $0.value ?? "") })
        #expect(fields == ["template": "bug_report.yml", "report": report, "mac": "Mac16,1, 2 displays"],
                "every character back as written, & and newlines included")
        // The form's fields carry these ids, or GitHub ignores them.
        let repo = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let form = try String(contentsOf: repo.appending(path: ".github/ISSUE_TEMPLATE/bug_report.yml"),
                              encoding: .utf8)
        #expect(form.contains("id: report") && form.contains("id: mac"))
        #expect(ProblemReport.link(report: String(repeating: "x", count: ProblemReport.limit), mac: "") == nil)
        #expect(ProblemReport.mac(model: "Mac16,1", displays: 1) == "Mac16,1, 1 display")
        #expect(ProblemReport.mac(model: "Mac16,1", displays: 3) == "Mac16,1, 3 displays")
        #expect(ProblemReport.model().contains(","), "this Mac's model, as Mac16,1")
        #expect(ProblemReport.text([77, 97, 99, 0, 120]) == "Mac" && ProblemReport.text([-1, 0]) == "Mac",
                "up to the first zero; not UTF-8: Mac")
    }

    @Test func aLongReportGoesOnTheClipboard() throws {
        let host = HostDelegate(defaults: try WindowTests.welcomed(), config: Scratch.config())
        host.pasteboard = NSPasteboard(name: .init("makiniri-test-\(UUID().uuidString)"))
        defer { host.pasteboard.releaseGlobally() }
        var opened: [URL] = []
        host.openURL = { opened.append($0); return true }
        host.reportProblem("short", mac: "Mac")
        #expect(opened.count == 1 && opened[0].query?.contains("report=short") == true)
        #expect(host.pasteboard.string(forType: .string) == nil, "a short report stays out of the clipboard")
        let long = String(repeating: "allowed 1 0 App com.example.app\n", count: 400)
        host.reportProblem(long, mac: "Mac")
        #expect(host.pasteboard.string(forType: .string) == long)
        #expect(opened.count == 2 && opened[1].query?.contains("clipboard") == true)
        host.reportProblem() // this Mac's own report: a link, opened only through openURL
        #expect(opened.count == 3 && opened[2].host() == "github.com")
    }
}
