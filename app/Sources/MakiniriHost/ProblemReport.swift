// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// Report a Problem: a new GitHub issue in the browser, the bug form's
// report and Mac fields filled in. Nothing leaves the Mac until the
// person has read it and pressed Submit on GitHub themselves; Makiniri
// sends nothing. A report too long for a link goes on the clipboard.

import AppKit

enum ProblemReport {
    static let issues = "https://github.com/sebastienrousseau/makiniri/issues/new"
    /// Longer links are cut short by browsers and by GitHub.
    static let limit = 8000

    /// The new-issue link, with `report` in the form's report field, or
    /// nil when it would be too long for a link.
    static func link(report: String, mac: String) -> URL? {
        url(report: report, mac: mac).flatMap { $0.absoluteString.count <= limit ? $0 : nil }
    }

    /// The link with a line saying the report is on the clipboard.
    static func pasteLink(mac: String) -> URL? {
        url(report: "The report is on your clipboard: paste it here.", mac: mac)
    }

    private static func url(report: String, mac: String) -> URL? {
        var parts = URLComponents(string: issues)
        parts?.queryItems = [URLQueryItem(name: "template", value: "bug_report.yml"),
                             URLQueryItem(name: "report", value: report),
                             URLQueryItem(name: "mac", value: mac)]
        return parts?.url
    }

    /// The Mac's model and how many displays it has, for the form.
    static func mac(model: String = model(), displays: Int = NSScreen.screens.count) -> String {
        "\(model), \(displays) display\(displays == 1 ? "" : "s")"
    }

    /// The hardware model, as "Mac16,1".
    static func model() -> String {
        var size = 0
        sysctlbyname("hw.model", nil, &size, nil, 0)
        var name = [CChar](repeating: 0, count: max(size, 1))
        sysctlbyname("hw.model", &name, &size, nil, 0)
        return text(name)
    }

    /// A C string's text; "Mac" when it is not UTF-8.
    static func text(_ name: [CChar]) -> String {
        String(bytes: name.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, encoding: .utf8) ?? "Mac"
    }
}

extension HostDelegate {
    /// Open the new issue, the report filled in or on the clipboard.
    @objc func reportProblem() {
        _ = trust()
        reportProblem(HostApp.report(), mac: ProblemReport.mac())
    }

    func reportProblem(_ report: String, mac: String) {
        let link = ProblemReport.link(report: report, mac: mac)
        if link == nil {
            pasteboard.clearContents()
            pasteboard.setString(report, forType: .string)
        }
        (link ?? ProblemReport.pasteLink(mac: mac)).map { _ = openURL($0) }
    }
}
