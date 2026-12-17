// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// The strip preview; its logic lives in StripPreview, where tests
// reach it.

import Foundation
import StripPreview

let outcome = PreviewApp.run(environment: ProcessInfo.processInfo.environment, executable: CommandLine.arguments[0])
FileHandle.standardError.write(Data("maki-strip-preview: \(outcome.message)\n".utf8))
exit(outcome.status)
