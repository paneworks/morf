//! `Breakpoint`: AdwBreakpoint's conditions, parsed in Adw's syntax and
//! matched against a container's size; the last breakpoint that matches
//! applies.
//!
//! Conditions: `min-width`, `max-width`, `min-height`, `max-height` with
//! a length in `px` (the default), `pt` or `sp` (scaled with the text);
//! `min-aspect-ratio`, `max-aspect-ratio` as `4/3` or `1.5`; joined by
//! `and`, which binds tighter, and `or`, grouped with parentheses.
//!
//! Settings: `conditions` (a list of strings, in the order the breakpoints
//! were added), `width`, `height`, `text_scale` (what `sp` is scaled by).
//! State: `current` (the breakpoint that applies, from 1; 0 for none).
//! Events: `"resize"` (width, height). Signals: `unapply` (index), then
//! `apply` (index), when the breakpoint that applies changes.

use std::fmt;
use std::rc::Rc;

use morf_value::{IpcTable, IpcValue};

use crate::control::ControlState;
use crate::module::NativeFunction;
use crate::value::{expect_number, number, text};
use crate::{Archetype, Effects};

/// AdwLengthUnit.
#[derive(Clone, Copy, Debug, PartialEq)]
pub enum Unit {
    Px,
    Pt,
    Sp,
}

impl Unit {
    pub fn parse(name: &str) -> Option<Self> {
        match name {
            "" | "px" => Some(Self::Px),
            "pt" => Some(Self::Pt),
            "sp" => Some(Self::Sp),
            _ => None,
        }
    }

    pub fn to_px(self, value: f64, text_scale: f64) -> f64 {
        match self {
            Self::Px => value,
            Self::Pt => value * 96.0 / 72.0,
            Self::Sp => value * text_scale,
        }
    }

    pub fn of_px(self, px: f64, text_scale: f64) -> f64 {
        match self {
            Self::Px => px,
            Self::Pt => px * 72.0 / 96.0,
            Self::Sp => px / text_scale.max(f64::EPSILON),
        }
    }

    fn name(self) -> &'static str {
        match self {
            Self::Px => "px",
            Self::Pt => "pt",
            Self::Sp => "sp",
        }
    }
}

/// AdwBreakpointConditionLengthType and AdwBreakpointConditionRatioType.
#[derive(Clone, Copy, Debug, PartialEq)]
pub enum Feature {
    MinWidth,
    MaxWidth,
    MinHeight,
    MaxHeight,
    MinAspectRatio,
    MaxAspectRatio,
}

const FEATURES: [(&str, Feature); 6] = [
    ("min-width", Feature::MinWidth),
    ("max-width", Feature::MaxWidth),
    ("min-height", Feature::MinHeight),
    ("max-height", Feature::MaxHeight),
    ("min-aspect-ratio", Feature::MinAspectRatio),
    ("max-aspect-ratio", Feature::MaxAspectRatio),
];

/// AdwBreakpointCondition.
#[derive(Clone, Debug, PartialEq)]
pub enum Condition {
    Length(Feature, f64, Unit),
    Ratio(Feature, f64, f64),
    And(Box<Condition>, Box<Condition>),
    Or(Box<Condition>, Box<Condition>),
}

impl Condition {
    pub fn parse(source: &str) -> Result<Self, String> {
        let mut parser = Parser {
            tokens: tokenize(source)?,
            at: 0,
        };
        let condition = parser.any()?;
        match parser.tokens.get(parser.at) {
            None => Ok(condition),
            Some(token) => Err(format!("unexpected {token:?} in {source:?}")),
        }
    }

    pub fn matches(&self, width: f64, height: f64, text_scale: f64) -> bool {
        match self {
            Self::Length(feature, value, unit) => {
                let px = unit.to_px(*value, text_scale);
                match feature {
                    Feature::MinWidth => width >= px,
                    Feature::MaxWidth => width <= px,
                    Feature::MinHeight => height >= px,
                    _ => height <= px,
                }
            }
            Self::Ratio(feature, n, d) => match feature {
                Feature::MinAspectRatio => width * d >= height * n,
                _ => width * d <= height * n,
            },
            Self::And(a, b) => {
                a.matches(width, height, text_scale) && b.matches(width, height, text_scale)
            }
            Self::Or(a, b) => {
                a.matches(width, height, text_scale) || b.matches(width, height, text_scale)
            }
        }
    }
}

impl fmt::Display for Condition {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        let name = |feature: &Feature| {
            FEATURES
                .iter()
                .find(|(_, x)| x == feature)
                .map_or("", |(n, _)| n)
        };
        let grouped = |c: &Condition| match c {
            Self::And(..) | Self::Or(..) => format!("({c})"),
            _ => c.to_string(),
        };
        match self {
            Self::Length(feature, value, unit) => {
                write!(f, "{}: {}{}", name(feature), value, unit.name())
            }
            Self::Ratio(feature, n, d) if *d == 1.0 => write!(f, "{}: {}", name(feature), n),
            Self::Ratio(feature, n, d) => write!(f, "{}: {}/{}", name(feature), n, d),
            Self::And(a, b) => write!(f, "{} and {}", grouped(a), grouped(b)),
            Self::Or(a, b) => write!(f, "{} or {}", grouped(a), grouped(b)),
        }
    }
}

/// The breakpoint that applies: the last whose condition matches.
pub fn applying(
    conditions: &[Condition],
    width: f64,
    height: f64,
    text_scale: f64,
) -> Option<usize> {
    conditions
        .iter()
        .rposition(|c| c.matches(width, height, text_scale))
}

#[derive(Clone, Debug, PartialEq)]
enum Token {
    Open,
    Close,
    Colon,
    Slash,
    Word(String),
    Number(f64, String),
}

fn tokenize(source: &str) -> Result<Vec<Token>, String> {
    let chars: Vec<char> = source.chars().collect();
    let mut tokens = Vec::new();
    let mut i = 0;
    let take = |i: &mut usize, keep: &dyn Fn(char) -> bool| {
        let start = *i;
        while *i < chars.len() && keep(chars[*i]) {
            *i += 1;
        }
        chars[start..*i].iter().collect::<String>()
    };
    while i < chars.len() {
        let c = chars[i];
        match c {
            _ if c.is_whitespace() => i += 1,
            '(' | ')' | ':' | '/' => {
                tokens.push(match c {
                    '(' => Token::Open,
                    ')' => Token::Close,
                    ':' => Token::Colon,
                    _ => Token::Slash,
                });
                i += 1;
            }
            _ if c.is_ascii_digit() || c == '.' => {
                let digits = take(&mut i, &|c| c.is_ascii_digit() || c == '.');
                let unit = take(&mut i, &|c| c.is_ascii_alphabetic());
                let value = digits
                    .parse()
                    .map_err(|_| format!("{digits:?} is not a number"))?;
                tokens.push(Token::Number(value, unit));
            }
            _ if c.is_ascii_alphabetic() => tokens.push(Token::Word(take(&mut i, &|c| {
                c.is_ascii_alphabetic() || c == '-'
            }))),
            _ => return Err(format!("unexpected {c:?} in {source:?}")),
        }
    }
    Ok(tokens)
}

struct Parser {
    tokens: Vec<Token>,
    at: usize,
}

impl Parser {
    fn next(&mut self) -> Option<Token> {
        let token = self.tokens.get(self.at).cloned();
        self.at += 1;
        token
    }

    fn word(&mut self, word: &str) -> bool {
        let found = matches!(self.tokens.get(self.at), Some(Token::Word(w)) if w == word);
        if found {
            self.at += 1;
        }
        found
    }

    fn any(&mut self) -> Result<Condition, String> {
        let mut left = self.all()?;
        while self.word("or") {
            left = Condition::Or(Box::new(left), Box::new(self.all()?));
        }
        Ok(left)
    }

    fn all(&mut self) -> Result<Condition, String> {
        let mut left = self.one()?;
        while self.word("and") {
            left = Condition::And(Box::new(left), Box::new(self.one()?));
        }
        Ok(left)
    }

    fn one(&mut self) -> Result<Condition, String> {
        match self.next() {
            Some(Token::Open) => {
                let inner = self.any()?;
                match self.next() {
                    Some(Token::Close) => Ok(inner),
                    other => Err(format!("expected ) but found {other:?}")),
                }
            }
            Some(Token::Word(name)) => {
                let feature = FEATURES.iter().find(|(n, _)| *n == name).map(|(_, f)| *f);
                let feature = feature.ok_or_else(|| format!("no condition {name:?}"))?;
                if self.next() != Some(Token::Colon) {
                    return Err(format!("expected : after {name}"));
                }
                let Some(Token::Number(value, unit)) = self.next() else {
                    return Err(format!("{name} wants a value"));
                };
                if matches!(feature, Feature::MinAspectRatio | Feature::MaxAspectRatio) {
                    if !unit.is_empty() {
                        return Err(format!("{name} takes a ratio, not {unit}"));
                    }
                    let mut d = 1.0;
                    if self.tokens.get(self.at) == Some(&Token::Slash) {
                        self.at += 1;
                        match self.next() {
                            Some(Token::Number(n, u)) if u.is_empty() && n > 0.0 => d = n,
                            other => return Err(format!("{name} wants a ratio, found {other:?}")),
                        }
                    }
                    return Ok(Condition::Ratio(feature, value, d));
                }
                let unit = Unit::parse(&unit).ok_or_else(|| format!("no unit {unit:?}"))?;
                Ok(Condition::Length(feature, value, unit))
            }
            other => Err(format!("expected a condition, found {other:?}")),
        }
    }
}

/// The conditions in a Lua list: strings in Adw's syntax, or numbers, each a
/// `min-width` in px.
pub(crate) fn conditions(value: &IpcValue) -> Result<Vec<Condition>, String> {
    let IpcValue::Table(table) = value else {
        return Err("breakpoints are a list".into());
    };
    let IpcTable::List(items) = table.as_ref() else {
        return Err("breakpoints are a list".into());
    };
    items
        .iter()
        .map(|item| match (text(Some(item)), number(Some(item))) {
            (Some(source), _) => Condition::parse(source),
            (_, Some(width)) => Ok(Condition::Length(Feature::MinWidth, width, Unit::Px)),
            _ => Err("a breakpoint is a condition or a width".into()),
        })
        .collect()
}

pub(crate) struct Breakpoints {
    base: ControlState,
    conditions: Vec<Condition>,
    width: f64,
    height: f64,
    text_scale: f64,
    sized: bool,
    current: Option<usize>,
}

impl Breakpoints {
    pub(crate) fn new() -> Self {
        Self {
            base: ControlState::default(),
            conditions: Vec::new(),
            width: 0.0,
            height: 0.0,
            text_scale: 1.0,
            sized: false,
            current: None,
        }
    }

    fn settle(&mut self) -> Effects {
        let mut effects = Effects::default();
        let now = if self.sized {
            applying(&self.conditions, self.width, self.height, self.text_scale)
        } else {
            None
        };
        if now != self.current {
            if let Some(old) = self.current {
                effects.raise("unapply", vec![(old as i64 + 1).into()]);
            }
            self.current = now;
            effects.set("current", now.map_or(0, |i| i as i64 + 1));
            if let Some(new) = now {
                effects.raise("apply", vec![(new as i64 + 1).into()]);
            }
        }
        effects
    }
}

impl Archetype for Breakpoints {
    fn name(&self) -> &'static str {
        "Breakpoint"
    }

    fn base(&self) -> Option<&crate::ControlState> {
        Some(&self.base)
    }

    fn state(&self) -> Vec<(String, IpcValue)> {
        let mut fields = self.base.fields();
        fields.push((
            "current".into(),
            self.current.map_or(0, |i| i as i64 + 1).into(),
        ));
        fields
    }

    fn handle(&mut self, event: &str, arguments: &[IpcValue]) -> Result<Effects, String> {
        match event {
            "resize" => {
                self.width = expect_number(arguments.first(), "width")?.max(0.0);
                self.height = number(arguments.get(1)).unwrap_or(self.height).max(0.0);
                self.sized = true;
                Ok(self.settle())
            }
            "key" | "clicked" => Ok(Effects::default()),
            _ => Ok(self.base.handle(event, arguments).unwrap_or_default()),
        }
    }

    fn configure(&mut self, field: &str, value: &IpcValue) -> Result<Effects, String> {
        if let Some(result) = self.base.configure(field, value) {
            return result;
        }
        match field {
            "conditions" => self.conditions = conditions(value)?,
            "width" => {
                self.width = expect_number(Some(value), field)?.max(0.0);
                self.sized = true;
            }
            "height" => self.height = expect_number(Some(value), field)?.max(0.0),
            "text_scale" => self.text_scale = expect_number(Some(value), field)?.max(f64::EPSILON),
            _ => return Err(format!("Breakpoint has no setting `{field}`")),
        }
        Ok(self.settle())
    }
}

fn unit_of(value: Option<&IpcValue>) -> Result<Unit, String> {
    let name = text(value).unwrap_or("px");
    Unit::parse(name).ok_or_else(|| format!("no unit {name:?}"))
}

/// The length functions of `morf.kit.native`: `length_to_px(value, unit,
/// text_scale)`, `length_from_px(px, unit, text_scale)`, and
/// `breakpoint_condition(source)`, the condition written back or an error.
pub(crate) fn functions() -> Vec<(&'static str, NativeFunction)> {
    let scale = |arguments: &[IpcValue]| number(arguments.get(2)).unwrap_or(1.0);
    vec![
        (
            "length_to_px",
            Rc::new(move |arguments: Vec<IpcValue>| {
                let value = number(arguments.first()).unwrap_or(0.0);
                Ok(vec![
                    unit_of(arguments.get(1))?
                        .to_px(value, scale(&arguments))
                        .into(),
                ])
            }),
        ),
        (
            "length_from_px",
            Rc::new(move |arguments: Vec<IpcValue>| {
                let px = number(arguments.first()).unwrap_or(0.0);
                Ok(vec![
                    unit_of(arguments.get(1))?
                        .of_px(px, scale(&arguments))
                        .into(),
                ])
            }),
        ),
        (
            "breakpoint_condition",
            Rc::new(|arguments: Vec<IpcValue>| {
                let source = text(arguments.first()).unwrap_or("");
                Ok(vec![Condition::parse(source)?.to_string().into()])
            }),
        ),
    ]
}

#[cfg(test)]
#[path = "breakpoint_tests.rs"]
mod tests;
