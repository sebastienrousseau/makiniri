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

use crate::{Rect, WindowId};

/// The most bytes a frame line's end takes to be copied as one block.
const BLOCK: usize = 32;

/// The bytes a frame line may use: `frame `, an id and a sign and x of up
/// to eight digits each with their spaces, and a block.
const LINE: usize = 64;

/// Whole numbers below this are written as one word of eight digits.
const WORD: u64 = 100_000_000;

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

    /// Append `frame ID X Y W H` for a window shown at `r`, the end of
    /// the line from `tail`. A line whose id and x are below 10^8 and
    /// whose end fits a block, as every one from a checked viewport does,
    /// is written into one window of the buffer with stores of a fixed
    /// size; any other goes value by value.
    pub(crate) fn frame(&mut self, id: WindowId, r: Rect, tail: &mut Tail) {
        tail.update(r);
        let id = u64::from(id.0);
        let x = r.x.round();
        let end = tail.text.at;
        let short = x.abs() < 100_000_000.0; // false for NaN
        if id >= WORD || !short || end > BLOCK {
            self.push(b"frame ");
            self.whole(id);
            self.put(b' ');
            self.points(r.x);
            self.push(tail.text.bytes());
            return;
        }
        self.room(LINE);
        let line = &mut self.bytes[self.at..self.at + LINE];
        line[..6].copy_from_slice(b"frame ");
        let mut at = 6 + word(&mut line[6..14], id);
        line[at] = b' ';
        line[at + 1] = b'-';
        at += 1 + usize::from(x < 0.0);
        at += word(&mut line[at..at + 8], whole_to_u64(x.abs()));
        line[at..at + BLOCK].copy_from_slice(&tail.block);
        self.at += at + end;
    }

    /// Append `whole` in decimal. Every id and point a checked viewport
    /// gives is below 10^8: those are written as eight digits at once in
    /// one word, then stored whole, the leading zeros shifted off.
    pub(crate) fn whole(&mut self, whole: u64) {
        if whole >= WORD {
            self.long(whole);
            return;
        }
        self.room(8);
        self.at += word(&mut self.bytes[self.at..self.at + 8], whole);
    }

    /// Append `whole` in decimal, two digits per division, last first.
    fn long(&mut self, mut whole: u64) {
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

/// The ` Y W H` end of a frame line, kept while the next is the same:
/// frames share their top and height, and widths come from a few presets.
/// Also kept in a fixed block, when it fits one.
#[derive(Debug, Default)]
pub(crate) struct Tail {
    key: Option<[u64; 3]>,
    text: Text,
    block: [u8; BLOCK],
}

impl Tail {
    fn update(&mut self, r: Rect) {
        let key = [r.y.to_bits(), r.w.to_bits(), r.h.to_bits()];
        if self.key == Some(key) {
            return;
        }
        self.key = Some(key);
        self.text.clear();
        for value in [r.y, r.w, r.h] {
            self.text.put(b' ');
            self.text.points(value);
        }
        self.text.put(b'\n');
        let bytes = self.text.bytes();
        if let Some(start) = self.block.get_mut(..bytes.len()) {
            start.copy_from_slice(bytes);
        }
    }
}

/// How many decimal digits `n` takes.
fn digits(n: u64) -> usize {
    n.checked_ilog10()
        .map_or(1, |log| usize::try_from(log).unwrap_or(19) + 1)
}

/// Write `n`, below [`WORD`], at the start of `out`, eight bytes long,
/// and return how many of them are its digits.
fn word(out: &mut [u8], n: u64) -> usize {
    let len = digits(n);
    let word = eight_digits(n) >> ((8 - len) * 8);
    out.copy_from_slice(&word.to_le_bytes());
    len
}

/// The eight decimal digits of `n`, below 10^8, as ASCII in a word read
/// little-endian, first digit in the lowest byte. Each step splits every
/// lane of the word in two at once, by multiplying by a reciprocal: four
/// digits each in two 32-bit lanes, then two in 16-bit lanes, then one in
/// bytes. No lane overflows into the next: 9999 * 10486 < 2^32, and
/// 99 * 103 < 2^16; and both reciprocals are exact below these bounds.
fn eight_digits(n: u64) -> u64 {
    let word = (n / 10_000) | ((n % 10_000) << 32);
    let hundreds = ((word * 10_486) >> 20) & 0x0000_007f_0000_007f;
    let word = hundreds | ((word - hundreds * 100) << 16);
    let tens = ((word * 103) >> 10) & 0x000f_000f_000f_000f;
    let word = tens | ((word - tens * 10) << 8);
    word + 0x3030_3030_3030_3030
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
