// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

//! The strip model over stdin and stdout, one command per line, for the
//! strip preview. The protocol lives in `makiniri_layout::protocol`; this only
//! moves lines. It stops at end of input, at a line that is not UTF-8,
//! or when its reader goes away.

use makiniri_layout::protocol::Session;
use std::io::{BufRead, Write};

fn main() {
    let mut session = Session::default();
    let mut out = std::io::stdout().lock();
    for line in std::io::stdin().lock().lines().map_while(Result::ok) {
        if out
            .write_all(session.handle(&line).as_bytes())
            .and_then(|()| out.flush())
            .is_err()
        {
            break;
        }
    }
}
