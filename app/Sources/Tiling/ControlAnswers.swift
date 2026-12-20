// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// What `Makiniri msg` can ask, as `niri msg` asks niri: run an action,
// list the windows, the focused window and the workspaces, give the
// layout's revision, or start the event stream with the layout now
// (ControlRequest.swift has the options and error codes). Windows are
// named by Makiniri's id and their app's bundle ID, never by title;
// displays, workspaces and columns are counted from 1, as niri counts.

import Foundation

extension TileSession {
    /// niri's names for the actions the app runs itself.
    static let appActions: [String: StripAction] = [
        "toggle-window-floating": .float,
        "switch-focus-between-floating-and-tiling": .floatFocus,
        "toggle-overview": .overview,
        "show-hotkey-overlay": .keys,
        "quit": .quit,
        "toggle-scratchpad": .scratchpad
    ]

    /// Model commands that keep the model in step with the windows there
    /// are: the platform's to send, never a client's.
    static let platformOnly: Set<String> = ["viewport", "display", "displays", "open", "close", "away", "back",
                                            "tick", "seen", "overview"]

    static let requests = "action, windows, focused-window, workspaces, revision or event-stream"

    /// The reply lines to one request, without the closing `end`: with an
    /// id, `id N` first, and the reply given before when N was answered.
    func answer(_ line: String) -> [String] {
        switch ControlRequest.parse(line) {
        case .failure(let fault):
            return [fault.line]
        case .success(let request):
            guard let id = request.id else { return respond(request) }
            return ["id \(id)"] + replies.reply(id: id, request: request.words) { respond(request) }
        }
    }

    private func respond(_ request: ControlRequest) -> [String] {
        if let wanted = request.ifRevision, wanted != tiler.written {
            return [ControlCode.superseded.line("the layout is at revision \(tiler.written), not \(wanted)")]
        }
        let words = request.words
        switch words.first {
        case "action": return act(Array(words.dropFirst()))
        case "windows": return windowLines(focusedOnly: false)
        case "focused-window": return windowLines(focusedOnly: true)
        case "workspaces": return workspaceLines()
        case "revision": return ["revision \(tiler.written)"]
        case "event-stream": return [Self.event(tiler.layout, focused: tiler.focus, revision: tiler.written)]
        default: return [ControlCode.unknownRequest.line("send \(Self.requests)")]
        }
    }

    private func act(_ words: [String]) -> [String] {
        guard let name = words.first else { return [ControlCode.badRequest.line("action needs a name")] }
        if let action = Self.appActions[name] {
            handle(action)
            return ["ok"]
        }
        guard !Self.platformOnly.contains(name) else {
            return [ControlCode.denied.line("\(name) is the platform's own command")]
        }
        switch tiler.perform(words.joined(separator: " ")) {
        case .success:
            pointer.focusMoved()
            return ["ok"]
        case .failure(let error):
            return [ControlCode.failed.line(error.description)]
        }
    }

    /// `window ID APP DISPLAY WORKSPACE COLUMN FOCUSED`, each counted from 1.
    private func windowLines(focusedOnly: Bool) -> [String] {
        // A model that does not answer lists nothing; tiling stops on it.
        let places = (try? tiler.places().get()) ?? []
        return places.filter { !focusedOnly || $0.id == tiler.focus }.compactMap { place in
            tiler.tiled[place.id].map { ($0.app, place) }
        }.map { app, place in
            let focused = place.id == tiler.focus ? 1 : 0
            let spot = "\(place.display + 1) \(place.workspace + 1) \(place.column + 1)"
            return "window \(place.id) \(app) \(spot) \(focused)"
        }
    }

    /// `workspace INDEX COUNT [NAME]`: the focused display's shown
    /// workspace, and its name when it has one.
    private func workspaceLines() -> [String] {
        let place = Self.shown(tiler.layout)
        return [(["workspace", "\(place.index + 1)", "\(place.count)"] + [place.name].compactMap(\.self))
            .joined(separator: " ")]
    }

    /// The focused display's shown workspace; one, before the first layout.
    static func shown(_ layout: TileLayout) -> ColumnPlace {
        layout.workspace ?? ColumnPlace(index: 0, count: 1)
    }

    /// The event-stream line for a layout: `layout FOCUSED WORKSPACE
    /// WORKSPACES COLUMN COLUMNS REVISION`, `-` where there is none.
    static func event(_ layout: TileLayout, focused: Int?, revision: UInt64?) -> String {
        let number = { (value: Int?) in value.map(String.init) ?? "-" }
        let workspace = shown(layout)
        let column = "\(number(layout.column.map { $0.index + 1 })) \(number(layout.column?.count))"
        return "layout \(number(focused)) \(workspace.index + 1) \(workspace.count) \(column) "
            + (revision.map(String.init) ?? "-")
    }
}
