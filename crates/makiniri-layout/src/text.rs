// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

//! A reply's text, written fast: every command's reply holds a line per
//! window, so writing it is most of what a command costs.
//!
//! **Data.** One byte buffer, kept between replies at the largest size
//! any reply needed, and `at`, where the current reply ends. A writer
//! makes room before it writes, then stores bytes by index: no per-byte
//! capacity check or length update, and no zero fill once the buffer has
//! grown. The text before `at` is ASCII, or came from a `&str`.

/// Two decimal digits for each value 0 to 99, side by side.
const PAIRS: &[u8; 200] = b"0001020304050607080910111213141516171819\
                            2021222324252627282930313233343536373839\
                            4041424344454647484950515253545556575859\
                            6061626364656667686970717273747576777879\
                            8081828384858687888990919293949596979899";

/// The size of a block [`Text::block`] copies.
pub(crate) const BLOCK: usize = 32;

/// The most bytes a sign and a whole point below 2^53 take.
const POINTS: usize = 17;

/// A reply's bytes up to `at`, in a buffer reused for the next.
#[derive(Debug, Default)]
pub(crate) struct Text {
    bytes: Vec<u8>,
    at: usize,
}

impl Text {
    /// Start a new reply, keeping the buffer.
    pub(crate) fn clear(&mut self) {
        self.at = 0;
    }

    /// The reply so far. Never empty for a reply that was written, since
    /// every byte is ASCII or came from a `&str`.
    pub(crate) fn as_str(&self) -> &str {
        std::str::from_utf8(self.bytes()).unwrap_or_default()
    }

    /// The reply so far, as bytes.
    pub(crate) fn bytes(&self) -> &[u8] {
        &self.bytes[..self.at]
    }

    /// Make sure `n` more bytes fit; the buffer at least doubles, so a
    /// reply of any size grows it a few times at most.
    fn room(&mut self, n: usize) {
        let need = self.at + n;
        if self.bytes.len() < need {
            self.bytes.resize(need * 2, 0);
        }
    }

    /// Append one byte.
    pub(crate) fn put(&mut self, byte: u8) {
        self.room(1);
        self.bytes[self.at] = byte;
        self.at += 1;
    }

    /// Append `text`.
    pub(crate) fn push(&mut self, text: &[u8]) {
        self.room(text.len());
        let end = self.at + text.len();
        self.bytes[self.at..end].copy_from_slice(text);
        self.at = end;
    }

    /// Append the first `len` bytes of `block`. A copy of a fixed size is
    /// a few register moves; one of a size known only when running is a
    /// call to the library's copy, which cost a tenth of a reply.
    pub(crate) fn block(&mut self, block: &[u8; BLOCK], len: usize) {
        self.room(BLOCK);
        self.bytes[self.at..self.at + BLOCK].copy_from_slice(block);
        self.at += len.min(BLOCK);
    }

    /// Append `whole` in decimal, two digits per division, last first.
    pub(crate) fn whole(&mut self, mut whole: u64) {
        let len = digits(whole);
        self.room(len);
        self.at += len;
        let mut end = self.at;
        while whole >= 100 {
            let pair = pair(whole % 100);
            whole /= 100;
            end -= 2;
            self.bytes[end..end + 2].copy_from_slice(&pair);
        }
        if whole >= 10 {
            self.bytes[end - 2..end].copy_from_slice(&pair(whole));
        } else {
            self.bytes[end - 1] = b'0' + u8::try_from(whole).unwrap_or(0);
        }
    }

    /// Append `value` rounded to a whole point. Digits are written with
    /// integer arithmetic: float formatting cost 99% of a reply (58 of 59
    /// microseconds at 200 windows). Values from 2^53 on, and non-finite
    /// ones, which no checked viewport produces, use the standard
    /// formatter.
    pub(crate) fn points(&mut self, value: f64) {
        let n = value.round();
        if n.is_nan() || n.abs() >= 9_007_199_254_740_992.0 {
            self.push(n.to_string().as_bytes());
            return;
        }
        self.room(POINTS);
        if n < 0.0 {
            self.put(b'-');
        }
        self.whole(whole_to_u64(n.abs()));
    }
}

/// How many decimal digits `n` takes.
fn digits(n: u64) -> usize {
    n.checked_ilog10()
        .map_or(1, |log| usize::try_from(log).unwrap_or(19) + 1)
}

/// The two digits of `n`, below 100.
fn pair(n: u64) -> [u8; 2] {
    let at = usize::try_from(n).unwrap_or(0) * 2;
    [PAIRS[at], PAIRS[at + 1]]
}

/// A whole `n` in `0..2^53` as an integer, read from its bits: the value
/// is the 53-bit significand shifted right by `1075 - exponent`. Exact,
/// and needs no lossy cast.
fn whole_to_u64(n: f64) -> u64 {
    if n == 0.0 {
        return 0;
    }
    let bits = n.to_bits();
    let significand = (bits & ((1 << 52) - 1)) | (1 << 52);
    let shift = 1075 - ((bits >> 52) & 0x7ff);
    significand >> shift
}

#[cfg(test)]
#[path = "text_tests.rs"]
mod tests;
