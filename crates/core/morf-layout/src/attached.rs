//! The attached `layout` map, read one way by every container.
//!
//! A child says how it wants to be treated in the map its parent reads:
//! `grow` for a share of the leftover space, `shrink`, `basis`,
//! `align_self`, `margin`, a `width` or `height` the container may give
//! it, `minimum_*` and `maximum_*` as numbers or percent strings, and for
//! a grid `column`, `row` and the spans. One parser, so a word means the
//! same thing under every parent.

use std::collections::BTreeMap;

use morf_scene::Value;

use crate::helpers::LayoutError;

/// A size bound: pixels, or a fraction of the parent's extent.
#[derive(Clone, Copy, Debug, PartialEq)]
pub(crate) enum Bound {
    Length(f64),
    Percent(f64),
}

fn bound(value: &Value, key: &str) -> Result<Option<Bound>, LayoutError> {
    match value {
        Value::Nil => Ok(None),
        Value::Number(pixels) if pixels.is_finite() && *pixels >= 0.0 => {
            Ok(Some(Bound::Length(*pixels)))
        }
        Value::String(word) => word
            .strip_suffix('%')
            .and_then(|number| number.trim().parse::<f64>().ok())
            .map(|percent| Some(Bound::Percent(percent / 100.0)))
            .ok_or_else(|| LayoutError::Scene(format!("layout.{key}: unknown size `{word}`"))),
        other => Err(LayoutError::Scene(format!(
            "layout.{key} must be a number or a percent, not {other:?}"
        ))),
    }
}

/// What a child asked of its container.
#[derive(Clone, Debug, Default, PartialEq)]
pub(crate) struct Attached {
    pub(crate) grow: f64,
    pub(crate) shrink: f64,
    pub(crate) align_self: Option<String>,
    pub(crate) preferred_width: Option<Bound>,
    pub(crate) preferred_height: Option<Bound>,
    pub(crate) minimum_width: Option<Bound>,
    pub(crate) minimum_height: Option<Bound>,
    pub(crate) maximum_width: Option<Bound>,
    pub(crate) maximum_height: Option<Bound>,
}

impl Attached {
    /// Parses a node's attached `layout` map, rejecting unknown keys.
    pub(crate) fn read(map: &BTreeMap<String, Value>) -> Result<Self, LayoutError> {
        let mut attached = Self {
            shrink: 1.0,
            ..Self::default()
        };
        if map.is_empty() {
            return Ok(attached);
        }
        const KNOWN: &str = "grow, shrink, basis, align_self, margin, width, height, \
            minimum_width, minimum_height, maximum_width, maximum_height, \
            column, row, column_span, row_span";
        for (key, value) in map {
            match key.as_str() {
                "grow" => {
                    if let Value::Number(v) = value
                        && v.is_finite()
                    {
                        attached.grow = v.max(0.0);
                    }
                }
                "shrink" => {
                    if let Value::Number(v) = value
                        && v.is_finite()
                    {
                        attached.shrink = v.max(0.0);
                    }
                }
                "align_self" => {
                    if let Value::String(word) = value {
                        attached.align_self = Some(word.clone());
                    }
                }
                "width" => attached.preferred_width = bound(value, "width")?,
                "height" => attached.preferred_height = bound(value, "height")?,
                "minimum_width" => attached.minimum_width = bound(value, "minimum_width")?,
                "minimum_height" => attached.minimum_height = bound(value, "minimum_height")?,
                "maximum_width" => attached.maximum_width = bound(value, "maximum_width")?,
                "maximum_height" => attached.maximum_height = bound(value, "maximum_height")?,
                "basis" | "margin" | "column" | "row" | "column_span" | "row_span" => {}
                unknown => {
                    return Err(LayoutError::Scene(format!(
                        "unknown layout key `{unknown}`: the keys are {KNOWN}"
                    )));
                }
            }
        }
        Ok(attached)
    }
}
