//! Minimal JSON object support for policy and audit files.
//!
//! The crate intentionally has no third-party dependencies: the OWS payment
//! adapter is offline and the audited fields are a small fixed schema.

use std::collections::BTreeMap;
use std::fmt;
use std::str;

#[derive(Debug, Clone, PartialEq)]
pub enum JsonValue {
    String(String),
    Number(String),
    Bool(bool),
    Null,
    /// Parsed and discarded: used for unknown policy fields such as `rules`.
    Ignored,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct JsonError {
    message: String,
}

impl JsonError {
    fn new(message: impl Into<String>) -> Self {
        Self {
            message: message.into(),
        }
    }
}

impl fmt::Display for JsonError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.write_str(&self.message)
    }
}

impl std::error::Error for JsonError {}

pub fn parse_object(input: &str) -> Result<BTreeMap<String, JsonValue>, JsonError> {
    let mut parser = Parser {
        bytes: input.as_bytes(),
        pos: 0,
    };
    parser.ws();
    parser.expect(b'{')?;
    parser.ws();

    let mut map = BTreeMap::new();
    if parser.peek() == Some(b'}') {
        parser.bump();
    } else {
        loop {
            parser.ws();
            let key = parser.parse_string()?;
            parser.ws();
            parser.expect(b':')?;
            parser.ws();
            let value = parser.parse_value()?;
            map.insert(key, value);
            parser.ws();
            match parser.bump() {
                Some(b',') => continue,
                Some(b'}') => break,
                Some(other) => {
                    return Err(JsonError::new(format!(
                        "expected ',' or '}}' in object, found '{}'",
                        other as char
                    )))
                }
                None => return Err(JsonError::new("unterminated JSON object")),
            }
        }
    }

    parser.ws();
    if parser.pos != parser.bytes.len() {
        return Err(JsonError::new("unexpected trailing JSON content"));
    }
    Ok(map)
}

fn flush_raw(raw: &mut Vec<u8>, out: &mut String) -> Result<(), JsonError> {
    if raw.is_empty() {
        return Ok(());
    }
    let text = str::from_utf8(raw).map_err(|_| JsonError::new("invalid UTF-8 in JSON string"))?;
    out.push_str(text);
    raw.clear();
    Ok(())
}

struct Parser<'a> {
    bytes: &'a [u8],
    pos: usize,
}

impl Parser<'_> {
    fn peek(&self) -> Option<u8> {
        self.bytes.get(self.pos).copied()
    }

    fn bump(&mut self) -> Option<u8> {
        let byte = self.peek()?;
        self.pos += 1;
        Some(byte)
    }

    fn ws(&mut self) {
        while matches!(self.peek(), Some(b' ' | b'\t' | b'\n' | b'\r')) {
            self.pos += 1;
        }
    }

    fn expect(&mut self, expected: u8) -> Result<(), JsonError> {
        match self.bump() {
            Some(actual) if actual == expected => Ok(()),
            Some(actual) => Err(JsonError::new(format!(
                "expected '{}', found '{}'",
                expected as char, actual as char
            ))),
            None => Err(JsonError::new("unexpected end of JSON")),
        }
    }

    fn parse_value(&mut self) -> Result<JsonValue, JsonError> {
        match self.peek() {
            Some(b'"') => Ok(JsonValue::String(self.parse_string()?)),
            Some(b'{') => {
                self.skip_composite(b'{', b'}')?;
                Ok(JsonValue::Ignored)
            }
            Some(b'[') => {
                self.skip_composite(b'[', b']')?;
                Ok(JsonValue::Ignored)
            }
            Some(b't') => {
                self.expect_literal(b"true")?;
                Ok(JsonValue::Bool(true))
            }
            Some(b'f') => {
                self.expect_literal(b"false")?;
                Ok(JsonValue::Bool(false))
            }
            Some(b'n') => {
                self.expect_literal(b"null")?;
                Ok(JsonValue::Null)
            }
            Some(b'-' | b'0'..=b'9') => Ok(JsonValue::Number(self.parse_number()?)),
            Some(other) => Err(JsonError::new(format!(
                "unsupported JSON value starting with '{}'",
                other as char
            ))),
            None => Err(JsonError::new("unexpected end of JSON")),
        }
    }

    fn skip_composite(&mut self, open: u8, close: u8) -> Result<(), JsonError> {
        self.expect(open)?;
        let mut depth = 1usize;
        let mut in_string = false;
        let mut escaped = false;
        while let Some(byte) = self.bump() {
            if in_string {
                if escaped {
                    escaped = false;
                } else if byte == b'\\' {
                    escaped = true;
                } else if byte == b'"' {
                    in_string = false;
                }
                continue;
            }
            match byte {
                b'"' => in_string = true,
                value if value == open => depth += 1,
                value if value == close => {
                    depth -= 1;
                    if depth == 0 {
                        return Ok(());
                    }
                }
                0..=0x1f => return Err(JsonError::new("control character in JSON value")),
                _ => {}
            }
        }
        Err(JsonError::new("unterminated JSON composite value"))
    }

    fn expect_literal(&mut self, literal: &[u8]) -> Result<(), JsonError> {
        for expected in literal {
            match self.bump() {
                Some(actual) if actual == *expected => {}
                _ => return Err(JsonError::new("invalid JSON literal")),
            }
        }
        Ok(())
    }

    fn parse_number(&mut self) -> Result<String, JsonError> {
        let start = self.pos;
        if self.peek() == Some(b'-') {
            self.pos += 1;
        }
        match self.peek() {
            Some(b'0'..=b'9') => {}
            _ => return Err(JsonError::new("invalid JSON number")),
        }
        while matches!(
            self.peek(),
            Some(b'0'..=b'9' | b'.' | b'e' | b'E' | b'+' | b'-')
        ) {
            self.pos += 1;
        }
        let raw = &self.bytes[start..self.pos];
        str::from_utf8(raw)
            .map(ToString::to_string)
            .map_err(|_| JsonError::new("invalid UTF-8 in JSON number"))
    }

    fn parse_string(&mut self) -> Result<String, JsonError> {
        self.expect(b'"')?;
        let mut out = String::new();
        let mut raw = Vec::new();

        loop {
            let byte = self.bump().ok_or_else(|| JsonError::new("unterminated JSON string"))?;
            match byte {
                b'"' => {
                    flush_raw(&mut raw, &mut out)?;
                    return Ok(out);
                }
                b'\\' => {
                    flush_raw(&mut raw, &mut out)?;
                    let escaped = self
                        .bump()
                        .ok_or_else(|| JsonError::new("unterminated JSON escape"))?;
                    match escaped {
                        b'"' => out.push('"'),
                        b'\\' => out.push('\\'),
                        b'/' => out.push('/'),
                        b'b' => out.push('\u{8}'),
                        b'f' => out.push('\u{c}'),
                        b'n' => out.push('\n'),
                        b'r' => out.push('\r'),
                        b't' => out.push('\t'),
                        b'u' => {
                            let first = self.parse_hex4()?;
                            self.push_codepoint(first, &mut out)?;
                        }
                        other => {
                            return Err(JsonError::new(format!(
                                "unsupported JSON escape '\\{}'",
                                other as char
                            )))
                        }
                    }
                }
                0..=0x1f => return Err(JsonError::new("control character in JSON string")),
                _ => raw.push(byte),
            }
        }
    }

    fn parse_hex4(&mut self) -> Result<u16, JsonError> {
        let mut value = 0u16;
        for _ in 0..4 {
            let byte = self.bump().ok_or_else(|| JsonError::new("short JSON unicode escape"))?;
            let digit = (byte as char)
                .to_digit(16)
                .ok_or_else(|| JsonError::new("invalid JSON unicode escape"))?;
            value = (value << 4) | digit as u16;
        }
        Ok(value)
    }

    fn push_codepoint(&mut self, first: u16, out: &mut String) -> Result<(), JsonError> {
        let codepoint = if (0xD800..=0xDBFF).contains(&first) {
            if self.bump() != Some(b'\\') || self.bump() != Some(b'u') {
                return Err(JsonError::new("missing low surrogate in JSON string"));
            }
            let second = self.parse_hex4()?;
            if !(0xDC00..=0xDFFF).contains(&second) {
                return Err(JsonError::new("invalid low surrogate in JSON string"));
            }
            0x1_0000 + (((first as u32) - 0xD800) << 10) + ((second as u32) - 0xDC00)
        } else if (0xDC00..=0xDFFF).contains(&first) {
            return Err(JsonError::new("unpaired low surrogate in JSON string"));
        } else {
            first as u32
        };
        let character = char::from_u32(codepoint)
            .ok_or_else(|| JsonError::new("invalid JSON unicode codepoint"))?;
        out.push(character);
        Ok(())
    }
}

pub fn escape_string(input: &str) -> String {
    let mut out = String::with_capacity(input.len() + 2);
    out.push('"');
    for character in input.chars() {
        match character {
            '"' => out.push_str("\\\""),
            '\\' => out.push_str("\\\\"),
            '\u{8}' => out.push_str("\\b"),
            '\u{c}' => out.push_str("\\f"),
            '\n' => out.push_str("\\n"),
            '\r' => out.push_str("\\r"),
            '\t' => out.push_str("\\t"),
            '\u{0}'..='\u{1f}' => out.push_str(&format!("\\u{:04x}", character as u32)),
            c if c.is_ascii() => out.push(c),
            c => {
                let codepoint = c as u32;
                if codepoint <= 0xFFFF {
                    out.push_str(&format!("\\u{codepoint:04x}"));
                } else {
                    let adjusted = codepoint - 0x1_0000;
                    let high = 0xD800 + (adjusted >> 10);
                    let low = 0xDC00 + (adjusted & 0x3FF);
                    out.push_str(&format!("\\u{high:04x}\\u{low:04x}"));
                }
            }
        }
    }
    out.push('"');
    out
}

pub fn required_string(
    map: &BTreeMap<String, JsonValue>,
    key: &str,
) -> Result<String, JsonError> {
    match map.get(key) {
        Some(JsonValue::String(value)) => Ok(value.clone()),
        Some(_) => Err(JsonError::new(format!("field '{key}' must be a string"))),
        None => Err(JsonError::new(format!("missing field '{key}'"))),
    }
}

pub fn optional_string(
    map: &BTreeMap<String, JsonValue>,
    key: &str,
) -> Result<Option<String>, JsonError> {
    match map.get(key) {
        None | Some(JsonValue::Null) => Ok(None),
        Some(JsonValue::String(value)) => Ok(Some(value.clone())),
        Some(_) => Err(JsonError::new(format!("field '{key}' must be a string"))),
    }
}

pub fn required_u128(map: &BTreeMap<String, JsonValue>, key: &str) -> Result<u128, JsonError> {
    let raw = match map.get(key) {
        Some(JsonValue::Number(value)) => value.clone(),
        Some(JsonValue::String(value)) => value.clone(),
        Some(_) => {
            return Err(JsonError::new(format!(
                "field '{key}' must be an unsigned integer"
            )))
        }
        None => return Err(JsonError::new(format!("missing field '{key}'"))),
    };
    raw.parse::<u128>()
        .map_err(|_| JsonError::new(format!("field '{key}' is not a valid unsigned integer")))
}
