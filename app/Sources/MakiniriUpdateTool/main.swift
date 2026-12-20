// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// makiniri-update: the owner's key and each release's signed feed; its
// logic lives in MakiniriHost (UpdateTool), where tests reach it.

import Foundation
import MakiniriHost

let outcome = UpdateTool.run(Array(CommandLine.arguments.dropFirst()))
FileHandle.standardError.write(Data("\(outcome.message)\n".utf8))
exit(outcome.status)
