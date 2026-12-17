// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

// The Makiniri host; everything it does lives in MakiniriHost, where tests
// reach it.

import Foundation
import MakiniriHost

exit(HostApp.run(CommandLine.arguments))
