// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// Open at Login (plan P1.10, "launch at login is offered separately"):
// macOS's own login item for this app, through ServiceManagement. Off
// until the person ticks it in the menu; tests pass a stand-in, so no
// test run ever changes the Mac's login items.

import ServiceManagement

struct LoginItem {
    /// Whether macOS opens Makiniri at login now.
    var isOn: () -> Bool
    var register: () throws -> Void
    var unregister: () throws -> Void

    /// This app's login item.
    static var app: LoginItem {
        let service = SMAppService.mainApp
        return LoginItem(isOn: { service.status == .enabled },
                         register: service.register,
                         unregister: service.unregister as () throws -> Void)
    }
}
