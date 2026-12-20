//! Easing curves for property behaviours: the one table of named curves
//! every caller reads, and their values.

use std::time::Duration;

use super::curves::*;
use crate::color::{ColorSpace, HueDirection};
use crate::spring::SpringCurve;
use crate::{motion_values::*, types::*};

/// Easing applied to a property behavior.
#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub enum Easing {
    /// Constant interpolation rate.
    #[default]
    Linear,
    InQuad,
    OutQuad,
    InOutQuad,
    /// Cubic acceleration.
    InCubic,
    /// Cubic deceleration.
    OutCubic,
    /// Cubic acceleration followed by deceleration.
    InOutCubic,
    InQuart,
    OutQuart,
    InOutQuart,
    InQuint,
    OutQuint,
    InOutQuint,
    InSine,
    OutSine,
    InOutSine,
    InExpo,
    OutExpo,
    InOutExpo,
    InCirc,
    OutCirc,
    InOutCirc,
    InBack,
    OutBack,
    InOutBack,
    InElastic,
    OutElastic,
    InOutElastic,
    InBounce,
    OutBounce,
    InOutBounce,
    /// CSS-style cubic Bezier timing curve.
    CubicBezier {
        /// First control point x coordinate.
        x1: f64,
        /// First control point y coordinate.
        y1: f64,
        /// Second control point x coordinate.
        x2: f64,
        /// Second control point y coordinate.
        y2: f64,
    },
    /// Time cut into `count` equal intervals the value holds through, as
    /// CSS `steps()`: each jump at the start of its interval when `start`,
    /// otherwise at its end.
    Steps {
        /// How many intervals.
        count: u32,
        /// Whether each jump comes at the start of its interval.
        start: bool,
    },
    /// Cubic segments end to end from `(0, 0)` to `(1, 1)`: `x1, y1, x2,
    /// y2, x, y` per segment, as Qt's `BezierSpline` takes them. `y` may
    /// leave `[0, 1]`, which is how a curve overshoots. Interned by
    /// [`crate::intern_spline`], so the curve is shared and `Easing` stays
    /// `Copy`.
    Spline(&'static [f64]),
    /// A spring's path from 0 to 1 (see [`SpringCurve`]).
    Spring(SpringCurve),
}

/// The CSS keyword curves as cubic Beziers.
const fn css(x1: f64, y1: f64, x2: f64, y2: f64) -> Easing {
    Easing::CubicBezier { x1, y1, x2, y2 }
}

/// Every named curve by the name an `easing` takes, in the order
/// libadwaita's AdwEasing lists them.
pub const NAMED_EASINGS: [(&str, Easing); 35] = [
    ("linear", Easing::Linear),
    ("in_quad", Easing::InQuad),
    ("out_quad", Easing::OutQuad),
    ("in_out_quad", Easing::InOutQuad),
    ("in_cubic", Easing::InCubic),
    ("out_cubic", Easing::OutCubic),
    ("in_out_cubic", Easing::InOutCubic),
    ("in_quart", Easing::InQuart),
    ("out_quart", Easing::OutQuart),
    ("in_out_quart", Easing::InOutQuart),
    ("in_quint", Easing::InQuint),
    ("out_quint", Easing::OutQuint),
    ("in_out_quint", Easing::InOutQuint),
    ("in_sine", Easing::InSine),
    ("out_sine", Easing::OutSine),
    ("in_out_sine", Easing::InOutSine),
    ("in_expo", Easing::InExpo),
    ("out_expo", Easing::OutExpo),
    ("in_out_expo", Easing::InOutExpo),
    ("in_circ", Easing::InCirc),
    ("out_circ", Easing::OutCirc),
    ("in_out_circ", Easing::InOutCirc),
    ("in_elastic", Easing::InElastic),
    ("out_elastic", Easing::OutElastic),
    ("in_out_elastic", Easing::InOutElastic),
    ("in_back", Easing::InBack),
    ("out_back", Easing::OutBack),
    ("in_out_back", Easing::InOutBack),
    ("in_bounce", Easing::InBounce),
    ("out_bounce", Easing::OutBounce),
    ("in_out_bounce", Easing::InOutBounce),
    ("ease", css(0.25, 0.1, 0.25, 1.0)),
    ("ease_in", css(0.42, 0.0, 1.0, 1.0)),
    ("ease_out", css(0.0, 0.0, 0.58, 1.0)),
    ("ease_in_out", css(0.42, 0.0, 0.58, 1.0)),
];

impl Easing {
    /// A spline easing from its flat point list, checked and interned.
    pub fn spline(points: &[f64]) -> Result<Self, String> {
        crate::spline::intern_spline(points).map(Self::Spline)
    }

    /// A curve by the name an `easing` takes: one of [`NAMED_EASINGS`], or
    /// CSS's `steps(n)`, `steps(n, start)` or `steps(n, end)` (`jump-start`
    /// and `jump-end` too).
    pub fn named(name: &str) -> Result<Self, String> {
        if let Some(rest) = name.strip_prefix("steps(") {
            return steps_named(rest);
        }
        NAMED_EASINGS
            .iter()
            .find(|(known, _)| *known == name)
            .map(|(_, easing)| *easing)
            .ok_or_else(|| format!("unknown easing `{name}`"))
    }

    pub fn value_at(self, progress: f64) -> f64 {
        let t = progress.clamp(0.0, 1.0);
        match self {
            Self::Linear => t,
            Self::InQuad => power(t, 2),
            Self::OutQuad => out(t, |u| power(u, 2)),
            Self::InOutQuad => in_out(t, |u| power(u, 2)),
            Self::InCubic => power(t, 3),
            Self::OutCubic => out(t, |u| power(u, 3)),
            Self::InOutCubic => in_out(t, |u| power(u, 3)),
            Self::InQuart => power(t, 4),
            Self::OutQuart => out(t, |u| power(u, 4)),
            Self::InOutQuart => in_out(t, |u| power(u, 4)),
            Self::InQuint => power(t, 5),
            Self::OutQuint => out(t, |u| power(u, 5)),
            Self::InOutQuint => in_out(t, |u| power(u, 5)),
            Self::InSine => sine(t),
            Self::OutSine => out(t, sine),
            Self::InOutSine => in_out_sine(t),
            Self::InExpo => expo(t),
            Self::OutExpo => out_expo(t),
            Self::InOutExpo => in_out(t, expo),
            Self::InCirc => circ(t),
            Self::OutCirc => out(t, circ),
            Self::InOutCirc => in_out(t, circ),
            Self::InElastic => in_elastic(t),
            Self::OutElastic => out(t, in_elastic),
            Self::InOutElastic => in_out_elastic(t),
            Self::InBack => in_back(t),
            Self::OutBack => out(t, in_back),
            Self::InOutBack => in_out_back(t),
            Self::InBounce => in_bounce(t),
            Self::OutBounce => out_bounce(t),
            Self::InOutBounce => in_out(t, in_bounce),
            Self::CubicBezier { x1, y1, x2, y2 } => cubic_bezier(x1, y1, x2, y2, t),
            Self::Steps { count, start } => steps(count, start, progress),
            Self::Spline(points) => crate::spline::spline_value(points, progress),
            Self::Spring(curve) => curve.value_at(t),
        }
    }

    /// The time a spring curve takes to settle; nothing for a curve that
    /// takes whatever time it is given.
    pub fn natural_duration(self) -> Option<Duration> {
        match self {
            Self::Spring(curve) => Some(Duration::from_secs_f64(curve.span)),
            _ => None,
        }
    }

    /// This curve run over `duration`: a spring follows its path in real
    /// time and rests on 1 when `duration` ends; any other curve is
    /// stretched to it unchanged.
    pub fn over(self, duration: Duration) -> Self {
        match self {
            Self::Spring(curve) => Self::Spring(SpringCurve {
                span: duration.as_secs_f64(),
                ..curve
            }),
            other => other,
        }
    }

    pub fn interpolate(self, progress: f64, start: f64, end: f64) -> f64 {
        start + (end - start) * self.value_at(progress)
    }

    /// Applies the curve once and interpolates both point components with it.
    pub fn interpolate_point(self, progress: f64, start: [f64; 2], end: [f64; 2]) -> [f64; 2] {
        let eased = self.value_at(progress);
        std::array::from_fn(|axis| start[axis] + (end[axis] - start[axis]) * eased)
    }

    /// Applies the curve once and interpolates an x, y, width, height rectangle.
    pub fn interpolate_rect(self, progress: f64, start: [f64; 4], end: [f64; 4]) -> [f64; 4] {
        let eased = self.value_at(progress);
        std::array::from_fn(|axis| start[axis] + (end[axis] - start[axis]) * eased)
    }

    /// Applies the curve once and interpolates every colour channel with it.
    /// A colour part way from `start` to `end`, travelling in `space`.
    pub fn interpolate_color(
        self,
        progress: f64,
        start: Color,
        end: Color,
        space: ColorSpace,
        hue: HueDirection,
    ) -> Color {
        let eased = self.value_at(progress);
        let Value::Color(color) =
            interpolate_in(&Value::Color(start), &Value::Color(end), eased, space, hue)
        else {
            unreachable!("colour interpolation produced a non-colour value")
        };
        color
    }
}

/// CSS's stepped timing: what follows `steps(` in a curve's name.
fn steps_named(text: &str) -> Result<Easing, String> {
    let inner = text
        .strip_suffix(')')
        .ok_or_else(|| format!("easing `steps({text}` is missing its `)`"))?;
    let mut parts = inner.split(',').map(str::trim);
    let count = parts
        .next()
        .and_then(|n| n.parse::<u32>().ok())
        .filter(|n| *n > 0)
        .ok_or_else(|| "easing steps() takes a whole number of steps above 0".to_owned())?;
    let start = match parts.next() {
        None | Some("end" | "jump-end") => false,
        Some("start" | "jump-start") => true,
        Some(other) => return Err(format!("easing steps() does not take `{other}`")),
    };
    if parts.next().is_some() {
        return Err("easing steps() takes a count and a side".to_owned());
    }
    Ok(Easing::Steps { count, start })
}
