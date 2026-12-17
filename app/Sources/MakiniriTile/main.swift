// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// makiniri-tile, the alpha tiler; its logic lives in Tiling, where tests
// reach it.

import Foundation
import Tiling

let outcome = TileApp.run(
    arguments: CommandLine.arguments, environment: ProcessInfo.processInfo.environment,
    executable: CommandLine.arguments[0]
)
if !outcome.message.isEmpty {
    FileHandle.standardError.write(Data("makiniri-tile: \(outcome.message)\n".utf8))
}
exit(outcome.status)
