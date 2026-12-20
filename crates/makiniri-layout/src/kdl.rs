// SPDX-FileCopyrightText: 2026 Sebastien Rousseau <sebastienrousseau@users.noreply.github.com>
// SPDX-License-Identifier: GPL-3.0-or-later

//! A KDL reader, for Makiniri's config file and for reading a niri config
//! (niri's own format). Written here rather than taken as a dependency
//! (`~/Code/AGENTS.md` 11), fuzzed by `fuzz/fuzz_targets/config_kdl.rs`.
//!
//! **Data.** A document is a list of [`Node`]s; each has a name, its
//! arguments and properties in order, its children, and the line it
//! starts on (for reports). Values are strings, numbers or booleans;
//! `null` is kept as [`Value::Null`].
//!
//! It reads what niri configs write, from KDL 1 and 2 alike: bare and
//! quoted names, `"strings"` with escapes, raw strings (`r#"…"#`,
//! `#"…"#`), decimal numbers, `true`/`#true` and the like, `key=value`
//! properties, `{ children }`, `;` and newlines between nodes, `//` and
//! nested `/* */` comments, `/-` to comment out a node, value or block,
//! `\` to continue a line, and `(type)` annotations, which are skipped.
//! Bare words as values are read as strings, as KDL 2 does. Input past
//! [`MAX_BYTES`] or nested past [`MAX_DEPTH`] is refused, so no file can
//! make it run long or deep.

use std::fmt;

/// The longest config read, in bytes.
pub const MAX_BYTES: usize = 1 << 20;
/// The deepest nesting of `{ }` read.
pub const MAX_DEPTH: usize = 32;

/// One node: `name arg… key=value… { children }`.
#[derive(Clone, Debug, PartialEq)]
pub struct Node {
    /// The node's name.
    pub name: String,
    /// Its arguments, in order.
    pub args: Vec<Value>,
    /// Its properties, in order (a repeated key keeps both).
    pub props: Vec<(String, Value)>,
    /// Its children.
    pub children: Vec<Node>,
    /// The line it starts on, from 1.
    pub line: usize,
}

/// A value: an argument or a property's.
#[derive(Clone, Debug, PartialEq)]
pub enum Value {
    /// A string, quoted, raw or bare.
    Str(String),
    /// A number.
    Num(f64),
    /// `true` or `false`.
    Bool(bool),
    /// `null`.
    Null,
}

/// Why a document could not be read, and the line where it stopped.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct KdlError {
    /// The line, from 1.
    pub line: usize,
    /// What was wrong.
    pub message: &'static str,
}

impl fmt::Display for KdlError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        write!(f, "line {}: {}", self.line, self.message)
    }
}

/// Read a KDL document.
///
/// # Errors
/// The first thing that is not KDL, with its line.
pub fn parse(text: &str) -> Result<Vec<Node>, KdlError> {
    if text.len() > MAX_BYTES {
        return Err(KdlError {
            line: 1,
            message: "the file is larger than 1 MiB",
        });
    }
    let mut cursor = Cursor {
        chars: text.chars().collect(),
        pos: 0,
        line: 1,
    };
    cursor.nodes(0, false)
}

struct Cursor {
    chars: Vec<char>,
    pos: usize,
    line: usize,
}

/// Characters that end a bare word.
fn ends_word(c: char) -> bool {
    c.is_whitespace()
        || matches!(
            c,
            '\\' | '/' | '(' | ')' | '{' | '}' | ';' | '[' | ']' | '=' | '"' | '#'
        )
}

impl Cursor {
    fn peek(&self) -> Option<char> {
        self.chars.get(self.pos).copied()
    }

    fn peek_at(&self, ahead: usize) -> Option<char> {
        self.chars.get(self.pos + ahead).copied()
    }

    fn bump(&mut self) -> Option<char> {
        let c = self.peek()?;
        self.pos += 1;
        if c == '\n' {
            self.line += 1;
        }
        Some(c)
    }

    fn starts(&self, text: &str) -> bool {
        text.chars().enumerate().all(|(i, c)| self.peek_at(i) == Some(c))
    }

    fn fail<T>(&self, message: &'static str) -> Result<T, KdlError> {
        Err(KdlError {
            line: self.line,
            message,
        })
    }

    /// Nodes until the end, or until `}` when `closing`.
    fn nodes(&mut self, depth: usize, closing: bool) -> Result<Vec<Node>, KdlError> {
        if depth > MAX_DEPTH {
            return self.fail("nested deeper than 32 blocks");
        }
        let mut nodes = Vec::new();
        loop {
            self.skip_between_nodes()?;
            match self.peek() {
                None if closing => return self.fail("a `{` is never closed"),
                None => return Ok(nodes),
                Some('}') if closing => {
                    self.bump();
                    return Ok(nodes);
                }
                Some('}') => return self.fail("a `}` closes nothing"),
                _ => {}
            }
            let dropped = self.slashdash()?;
            let node = self.node(depth)?;
            if !dropped {
                nodes.push(node);
            }
        }
    }

    /// Whitespace, newlines, `;` and comments between nodes.
    fn skip_between_nodes(&mut self) -> Result<(), KdlError> {
        loop {
            match self.peek() {
                Some(c) if c.is_whitespace() || c == ';' => {
                    self.bump();
                }
                Some('/') if self.peek_at(1) == Some('/') => self.skip_line(),
                Some('/') if self.peek_at(1) == Some('*') => self.skip_block_comment()?,
                _ => return Ok(()),
            }
        }
    }

    /// `/-` and the space after it: whether the next thing is dropped.
    fn slashdash(&mut self) -> Result<bool, KdlError> {
        if !self.starts("/-") {
            return Ok(false);
        }
        self.pos += 2;
        self.skip_between_nodes()?;
        Ok(true)
    }

    fn skip_line(&mut self) {
        while let Some(c) = self.peek() {
            if c == '\n' {
                return;
            }
            self.bump();
        }
    }

    fn skip_block_comment(&mut self) -> Result<(), KdlError> {
        let mut depth = 0usize;
        loop {
            if self.starts("/*") {
                self.pos += 2;
                depth += 1;
            } else if self.starts("*/") {
                self.pos += 2;
                depth -= 1;
                if depth == 0 {
                    return Ok(());
                }
            } else if self.bump().is_none() {
                return self.fail("a `/*` comment is never closed");
            }
        }
    }

    /// Spaces inside a node: blanks, `/* */`, and `\` line continuations.
    fn skip_inline(&mut self) -> Result<(), KdlError> {
        loop {
            match self.peek() {
                Some(c) if c != '\n' && c.is_whitespace() => {
                    self.bump();
                }
                Some('/') if self.peek_at(1) == Some('*') => self.skip_block_comment()?,
                Some('\\') => self.continue_line()?,
                _ => return Ok(()),
            }
        }
    }

    /// `\`, then blanks or a `//` comment, then the newline it escapes.
    fn continue_line(&mut self) -> Result<(), KdlError> {
        self.bump();
        while let Some(c) = self.peek() {
            if c == '\n' {
                self.bump();
                return Ok(());
            }
            if self.starts("//") {
                self.skip_line();
            } else if c.is_whitespace() {
                self.bump();
            } else {
                return self.fail("a `\\` must end its line");
            }
        }
        Ok(())
    }

    fn node(&mut self, depth: usize) -> Result<Node, KdlError> {
        let line = self.line;
        self.annotation()?;
        let name = self.name()?;
        let mut node = Node {
            name,
            args: Vec::new(),
            props: Vec::new(),
            children: Vec::new(),
            line,
        };
        loop {
            self.skip_inline()?;
            if self.at_node_end() {
                return Ok(node);
            }
            let dropped = self.slashdash()?;
            if self.peek() == Some('{') {
                self.bump();
                let children = self.nodes(depth + 1, true)?;
                if !dropped {
                    node.children = children;
                }
                continue;
            }
            self.entry(&mut node, dropped)?;
        }
    }

    /// The node ends here: end of input, newline, `;`, `}` (left for the
    /// block), or a `//` comment (which runs to the newline).
    fn at_node_end(&mut self) -> bool {
        match self.peek() {
            None | Some('}') => true,
            Some('\n' | ';') => {
                self.bump();
                true
            }
            Some('/') if self.peek_at(1) == Some('/') => {
                self.skip_line();
                true
            }
            _ => false,
        }
    }

    /// An argument or a `key=value` property.
    fn entry(&mut self, node: &mut Node, dropped: bool) -> Result<(), KdlError> {
        self.annotation()?;
        let start = self.pos;
        let first = self.value()?;
        if self.peek() != Some('=') {
            if !dropped {
                node.args.push(first);
            }
            return Ok(());
        }
        let Value::Str(key) = first else {
            self.pos = start;
            return self.fail("a property's name must be a word or a string");
        };
        self.bump();
        self.annotation()?;
        let value = self.value()?;
        if !dropped {
            node.props.push((key, value));
        }
        Ok(())
    }

    /// Skip a `(type)` annotation.
    fn annotation(&mut self) -> Result<(), KdlError> {
        if self.peek() != Some('(') {
            return Ok(());
        }
        self.bump();
        while let Some(c) = self.bump() {
            if c == ')' {
                return Ok(());
            }
            if c == '\n' {
                break;
            }
        }
        self.fail("a `(type)` annotation is never closed")
    }

    fn name(&mut self) -> Result<String, KdlError> {
        match self.value()? {
            Value::Str(name) => Ok(name),
            _ => self.fail("a node's name must be a word or a string"),
        }
    }

    fn value(&mut self) -> Result<Value, KdlError> {
        match self.peek() {
            Some('"') => self.quoted().map(Value::Str),
            Some('#') if self.peek_at(1).is_some_and(|c| c == '"' || c == '#') => self.raw(1).map(Value::Str),
            Some('#') => self.keyword(),
            Some('r') if matches!(self.peek_at(1), Some('"' | '#')) => self.raw(1).map(Value::Str),
            Some(c) if c.is_ascii_digit() => self.number(),
            Some('+' | '-') if self.peek_at(1).is_some_and(|c| c.is_ascii_digit()) => self.number(),
            Some(c) if !ends_word(c) => Ok(Self::bare(self.word())),
            _ => self.fail("expected a value"),
        }
    }

    fn word(&mut self) -> String {
        let mut word = String::new();
        while let Some(c) = self.peek().filter(|&c| !ends_word(c)) {
            word.push(c);
            self.bump();
        }
        word
    }

    /// KDL 1's bare keywords; any other bare word is a string (KDL 2).
    fn bare(word: String) -> Value {
        match word.as_str() {
            "true" => Value::Bool(true),
            "false" => Value::Bool(false),
            "null" => Value::Null,
            _ => Value::Str(word),
        }
    }

    /// KDL 2's `#true`, `#false`, `#null`.
    fn keyword(&mut self) -> Result<Value, KdlError> {
        self.bump();
        match self.word().as_str() {
            "true" => Ok(Value::Bool(true)),
            "false" => Ok(Value::Bool(false)),
            "null" => Ok(Value::Null),
            _ => self.fail("`#` must start #true, #false, #null or a raw string"),
        }
    }

    fn number(&mut self) -> Result<Value, KdlError> {
        let mut text = String::new();
        while let Some(c) = self.peek().filter(|&c| !ends_word(c)) {
            if c != '_' {
                text.push(c);
            }
            self.bump();
        }
        match text.parse::<f64>() {
            Ok(number) if number.is_finite() && !text.contains(['i', 'I', 'n', 'N']) => Ok(Value::Num(number)),
            _ => self.fail("not a number"),
        }
    }

    fn quoted(&mut self) -> Result<String, KdlError> {
        self.bump();
        let mut text = String::new();
        loop {
            match self.bump() {
                None => return self.fail("a string is never closed"),
                Some('"') => return Ok(text),
                Some('\\') => text.push(self.escape()?),
                Some(c) => text.push(c),
            }
        }
    }

    fn escape(&mut self) -> Result<char, KdlError> {
        match self.bump() {
            Some('n') => Ok('\n'),
            Some('t') => Ok('\t'),
            Some('r') => Ok('\r'),
            Some('b') => Ok('\u{8}'),
            Some('f') => Ok('\u{c}'),
            Some('s') => Ok(' '),
            Some(c @ ('\\' | '"' | '/')) => Ok(c),
            Some('u') => self.unicode(),
            _ => self.fail("an unknown `\\` escape"),
        }
    }

    /// `\u{XXXX}`, up to six hex digits.
    fn unicode(&mut self) -> Result<char, KdlError> {
        if self.bump() != Some('{') {
            return self.fail("`\\u` must be followed by `{`");
        }
        let mut hex = String::new();
        while let Some(c) = self.bump() {
            if c == '}' {
                return u32::from_str_radix(&hex, 16)
                    .ok()
                    .filter(|_| (1..=6).contains(&hex.len()))
                    .and_then(char::from_u32)
                    .map_or_else(|| self.fail("not a Unicode scalar"), Ok);
            }
            hex.push(c);
        }
        self.fail("a `\\u{` escape is never closed")
    }

    /// A raw string: `r#"…"#` (KDL 1) or `#"…"#` (KDL 2), any number of
    /// `#`, or `r"…"`; `skip` is how many characters come before the `#`s.
    fn raw(&mut self, skip: usize) -> Result<String, KdlError> {
        if self.peek() == Some('#') {
            return self.raw_hashes(0);
        }
        self.pos += skip;
        self.raw_hashes(0)
    }

    fn raw_hashes(&mut self, mut hashes: usize) -> Result<String, KdlError> {
        while self.peek() == Some('#') {
            self.bump();
            hashes += 1;
        }
        if self.bump() != Some('"') {
            return self.fail("a raw string needs `\"` after its `#`s");
        }
        let close: String = std::iter::once('"').chain(std::iter::repeat_n('#', hashes)).collect();
        let mut text = String::new();
        while !self.starts(&close) {
            match self.bump() {
                Some(c) => text.push(c),
                None => return self.fail("a raw string is never closed"),
            }
        }
        self.pos += close.chars().count();
        Ok(text)
    }
}

#[cfg(test)]
#[path = "kdl_tests.rs"]
mod tests;
