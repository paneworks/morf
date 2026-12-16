//! Layout by libadwaita's rules, for `ui.Layout` containers: AdwClamp's
//! eased tightening and AdwWrapBox's lines.
//!
//! - `clamp_child(maximum, threshold, child_min, for_size) -> size`
//! - `clamp_natural(maximum, threshold, child_min, child_natural) -> size`
//! - `wrap_measure(spec, width, height, children) -> width, height` (a
//!   negative room is unconstrained)
//! - `wrap_place(spec, width, height, children) -> { {x, y, width, height} }`
//!
//! A wrap `spec` holds `child_spacing`, `line_spacing`, `justify` ("none",
//! "fill", "spread"), `justify_last_line`, `line_homogeneous`,
//! `natural_line_length`, `orientation`, `pack_direction`
//! ("start_to_end", "end_to_start"), `align` (0 to 1), `wrap_reverse`,
//! `wrap_policy` ("minimum", "natural") and `mirrored`; `children` are
//! `{ width, height, min_width, min_height }`.

use std::collections::BTreeMap;
use std::rc::Rc;
use std::sync::Arc;

use morf_value::{IpcTable, IpcValue};

use crate::module::NativeFunction;
use crate::value::{number, text};

/// AdwClamp's maximum size and tightening threshold.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Clamp {
    pub maximum: f64,
    pub threshold: f64,
}

impl Clamp {
    fn bounds(&self, child_min: f64) -> (f64, f64, f64) {
        let lower = self.threshold.min(self.maximum).max(child_min);
        let max = lower.max(self.maximum);
        (lower, max, lower + 3.0 * (max - lower))
    }

    /// The child's size when the clamp is `for_size` long.
    pub fn child(&self, child_min: f64, for_size: f64) -> f64 {
        let (lower, max, upper) = self.bounds(child_min);
        if for_size <= lower {
            return for_size;
        }
        if for_size >= upper {
            return max;
        }
        let t = (for_size - lower) / (upper - lower);
        (1.0 - (1.0 - t).powi(3)) * (max - lower) + lower
    }

    /// The clamp's natural size for a child that wants `natural`.
    pub fn natural(&self, child_min: f64, natural: f64) -> f64 {
        let (lower, max, upper) = self.bounds(child_min);
        if natural <= lower {
            return natural;
        }
        let progress = if natural >= max {
            1.0
        } else {
            1.0 + ((natural - lower) / (max - lower) - 1.0).cbrt()
        };
        (lower + (upper - lower) * progress).ceil()
    }
}

/// AdwJustifyMode.
#[derive(Clone, Copy, Debug, PartialEq)]
pub enum Justify {
    None,
    Fill,
    Spread,
}

/// A child of a wrap box: its natural and minimum size.
#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct Child {
    pub width: f64,
    pub height: f64,
    pub min_width: f64,
    pub min_height: f64,
}

/// AdwWrapLayout's settings.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Wrap {
    pub child_spacing: f64,
    pub line_spacing: f64,
    pub justify: Justify,
    pub justify_last_line: bool,
    pub line_homogeneous: bool,
    pub natural_line_length: Option<f64>,
    pub vertical: bool,
    pub end_to_start: bool,
    pub align: f64,
    pub wrap_reverse: bool,
    pub minimum: bool,
    pub mirrored: bool,
}

impl Default for Wrap {
    fn default() -> Self {
        Self {
            child_spacing: 0.0,
            line_spacing: 0.0,
            justify: Justify::None,
            justify_last_line: false,
            line_homogeneous: false,
            natural_line_length: None,
            vertical: false,
            end_to_start: false,
            align: 0.0,
            wrap_reverse: false,
            minimum: false,
            mirrored: false,
        }
    }
}

impl Wrap {
    /// Minimum, natural and across, for a child along the box's axis.
    fn axis(&self, c: &Child) -> (f64, f64, f64) {
        let (min, nat, cross) = if self.vertical {
            (c.min_height, c.height, c.width)
        } else {
            (c.min_width, c.width, c.height)
        };
        (min.min(nat), nat, cross)
    }

    fn lines(&self, length: f64, children: &[Child]) -> Vec<Vec<usize>> {
        let mut lines: Vec<Vec<usize>> = Vec::new();
        let mut used = 0.0;
        for (i, child) in children.iter().enumerate() {
            let (min, nat, _) = self.axis(child);
            let size = if self.minimum { min } else { nat };
            match lines.last_mut() {
                Some(line) if used + self.child_spacing + size <= length + 1e-6 => {
                    line.push(i);
                    used += self.child_spacing + size;
                }
                _ => {
                    lines.push(vec![i]);
                    used = size;
                }
            }
        }
        lines
    }

    fn natural_length(&self, children: &[Child]) -> f64 {
        self.natural_line_length.unwrap_or_else(|| {
            let sum: f64 = children.iter().map(|c| self.axis(c).1).sum();
            sum + self.child_spacing * children.len().saturating_sub(1) as f64
        })
    }

    fn thickness(&self, lines: &[Vec<usize>], children: &[Child]) -> Vec<f64> {
        let mut each: Vec<f64> = lines
            .iter()
            .map(|line| {
                line.iter()
                    .map(|i| self.axis(&children[*i]).2)
                    .fold(0.0, f64::max)
            })
            .collect();
        if self.line_homogeneous {
            let most = each.iter().copied().fold(0.0, f64::max);
            each.iter_mut().for_each(|t| *t = most);
        }
        each
    }

    /// The box's size in `available` room (infinite when unconstrained).
    pub fn measure(&self, available: (f64, f64), children: &[Child]) -> (f64, f64) {
        let room = if self.vertical {
            available.1
        } else {
            available.0
        };
        let length = if room.is_finite() {
            room
        } else {
            self.natural_length(children)
        };
        let lines = self.lines(length, children);
        let thick = self.thickness(&lines, children);
        let across =
            thick.iter().sum::<f64>() + self.line_spacing * lines.len().saturating_sub(1) as f64;
        if self.vertical {
            (across, length)
        } else {
            (length, across)
        }
    }

    /// Each child's rectangle, `[x, y, width, height]`, in `bounds`.
    pub fn place(&self, bounds: (f64, f64), children: &[Child]) -> Vec<[f64; 4]> {
        let (length, room_across) = if self.vertical {
            (bounds.1, bounds.0)
        } else {
            (bounds.0, bounds.1)
        };
        let lines = self.lines(length, children);
        let thick = self.thickness(&lines, children);
        let total =
            thick.iter().sum::<f64>() + self.line_spacing * lines.len().saturating_sub(1) as f64;
        let mut out = vec![[0.0; 4]; children.len()];
        let mut line_start = 0.0;
        for (n, line) in lines.iter().enumerate() {
            let last = n + 1 == lines.len();
            let mut sizes: Vec<f64> = line
                .iter()
                .map(|i| {
                    let (min, nat, _) = self.axis(&children[*i]);
                    if self.minimum {
                        min
                    } else {
                        nat.min(length.max(min))
                    }
                })
                .collect();
            let gaps = self.child_spacing * (line.len() - 1) as f64;
            let mut free = (length - sizes.iter().sum::<f64>() - gaps).max(0.0);
            if self.minimum {
                free = self.grow_to_natural(line, &mut sizes, free, children);
            }
            let mut spread = 0.0;
            if !last || self.justify_last_line {
                match self.justify {
                    Justify::Fill => {
                        let share = free / line.len() as f64;
                        sizes.iter_mut().for_each(|s| *s += share);
                        free = 0.0;
                    }
                    Justify::Spread if line.len() > 1 => {
                        spread = free / (line.len() - 1) as f64;
                        free = 0.0;
                    }
                    _ => {}
                }
            }
            let mut cursor = free * self.align.clamp(0.0, 1.0);
            let order: Vec<usize> = if self.end_to_start {
                (0..line.len()).rev().collect()
            } else {
                (0..line.len()).collect()
            };
            let start = if self.wrap_reverse {
                total.max(room_across) - line_start - thick[n]
            } else {
                line_start
            };
            for k in order {
                let i = line[k];
                let (_, _, cross) = self.axis(&children[i]);
                let mut main = cursor;
                if self.mirrored && !self.vertical {
                    main = length - cursor - sizes[k];
                }
                let across = start + (thick[n] - cross) / 2.0;
                out[i] = if self.vertical {
                    [across, main, cross, sizes[k]]
                } else {
                    [main, across, sizes[k], cross]
                };
                cursor += sizes[k] + self.child_spacing + spread;
            }
            line_start += thick[n] + self.line_spacing;
        }
        out
    }

    /// Hands `free` to the children still under their natural size, the
    /// nearest first, as GTK does; returns what is left.
    fn grow_to_natural(
        &self,
        line: &[usize],
        sizes: &mut [f64],
        mut free: f64,
        children: &[Child],
    ) -> f64 {
        let mut wanting: Vec<usize> = (0..line.len()).collect();
        let want = |k: usize, sizes: &[f64]| self.axis(&children[line[k]]).1 - sizes[k];
        wanting.sort_by(|a, b| want(*a, sizes).total_cmp(&want(*b, sizes)));
        let count = wanting.len();
        for (done, k) in wanting.into_iter().enumerate() {
            let share = (free / (count - done) as f64).min(want(k, sizes).max(0.0));
            sizes[k] += share;
            free -= share;
        }
        free
    }
}

fn map(value: Option<&IpcValue>) -> Option<&BTreeMap<String, IpcValue>> {
    match value? {
        IpcValue::Table(t) => match t.as_ref() {
            IpcTable::Map(fields) => Some(fields),
            _ => None,
        },
        _ => None,
    }
}

fn wrap_of(value: Option<&IpcValue>) -> Wrap {
    let mut w = Wrap::default();
    let Some(f) = map(value) else { return w };
    let n = |k: &str| number(f.get(k));
    let on = |k: &str| matches!(f.get(k), Some(IpcValue::Boolean(true)));
    w.child_spacing = n("child_spacing").unwrap_or(0.0);
    w.line_spacing = n("line_spacing").unwrap_or(0.0);
    w.justify = match text(f.get("justify")) {
        Some("fill") => Justify::Fill,
        Some("spread") => Justify::Spread,
        _ => Justify::None,
    };
    w.justify_last_line = on("justify_last_line");
    w.line_homogeneous = on("line_homogeneous");
    w.natural_line_length = n("natural_line_length").filter(|v| *v >= 0.0);
    w.vertical = text(f.get("orientation")) == Some("vertical");
    w.end_to_start = text(f.get("pack_direction")) == Some("end_to_start");
    w.align = n("align").unwrap_or(0.0);
    w.wrap_reverse = on("wrap_reverse");
    w.minimum = text(f.get("wrap_policy")) == Some("minimum");
    w.mirrored = on("mirrored");
    w
}

fn children_of(value: Option<&IpcValue>) -> Vec<Child> {
    let Some(IpcValue::Table(t)) = value else {
        return Vec::new();
    };
    let IpcTable::List(items) = t.as_ref() else {
        return Vec::new();
    };
    items
        .iter()
        .map(|item| {
            let f = map(Some(item));
            let n = |k: &str| f.and_then(|f| number(f.get(k)));
            let (width, height) = (n("width").unwrap_or(0.0), n("height").unwrap_or(0.0));
            Child {
                width,
                height,
                min_width: n("min_width").unwrap_or(width),
                min_height: n("min_height").unwrap_or(height),
            }
        })
        .collect()
}

/// The layout functions of `morf.kit.native`.
pub(crate) fn functions() -> Vec<(&'static str, NativeFunction)> {
    let clamp = |arguments: &[IpcValue]| Clamp {
        maximum: number(arguments.first()).unwrap_or(600.0),
        threshold: number(arguments.get(1)).unwrap_or(400.0),
    };
    let n = |arguments: &[IpcValue], i: usize| number(arguments.get(i)).unwrap_or(0.0);
    vec![
        (
            "clamp_child",
            Rc::new(move |a: Vec<IpcValue>| Ok(vec![clamp(&a).child(n(&a, 2), n(&a, 3)).into()])),
        ),
        (
            "clamp_natural",
            Rc::new(move |a: Vec<IpcValue>| Ok(vec![clamp(&a).natural(n(&a, 2), n(&a, 3)).into()])),
        ),
        (
            "wrap_measure",
            Rc::new(move |a: Vec<IpcValue>| {
                let room = |i: usize| {
                    if n(&a, i) < 0.0 {
                        f64::INFINITY
                    } else {
                        n(&a, i)
                    }
                };
                let size = wrap_of(a.first()).measure((room(1), room(2)), &children_of(a.get(3)));
                Ok(vec![size.0.into(), size.1.into()])
            }),
        ),
        (
            "wrap_place",
            Rc::new(move |a: Vec<IpcValue>| {
                let rects = wrap_of(a.first()).place((n(&a, 1), n(&a, 2)), &children_of(a.get(3)));
                let list = rects
                    .into_iter()
                    .map(|[x, y, w, h]| {
                        let fields = [("x", x), ("y", y), ("width", w), ("height", h)]
                            .into_iter()
                            .map(|(k, v)| (k.to_owned(), IpcValue::Number(v)))
                            .collect();
                        IpcValue::Table(Arc::new(IpcTable::Map(fields)))
                    })
                    .collect();
                Ok(vec![IpcValue::Table(Arc::new(IpcTable::List(list)))])
            }),
        ),
    ]
}

#[cfg(test)]
#[path = "flow_tests.rs"]
mod tests;
