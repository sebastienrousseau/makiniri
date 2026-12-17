// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// The fixture driver; its logic lives in FixtureDriving, where tests
// reach it.

import FixtureDriving
import Foundation

let outcome = Driver.run(Array(CommandLine.arguments.dropFirst()))
if outcome.status == 2 {
    FileHandle.standardError.write(Data("makiniri-fixture-driver: \(outcome.text)\n".utf8))
} else {
    print(outcome.text)
}
exit(outcome.status)
