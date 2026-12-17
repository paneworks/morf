//! Easing curves for property behaviours.

use crate::color::{ColorSpace, HueDirection};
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
}

impl Easing {
    /// A spline easing from its flat point list, checked and interned.
    pub fn spline(points: &[f64]) -> Result<Self, String> {
        crate::spline::intern_spline(points).map(Self::Spline)
    }

    pub fn value_at(self, progress: f64) -> f64 {
        if let Self::Spline(points) = self {
            return crate::spline::spline_value(points, progress);
        }
        if let Self::Steps { count, start } = self {
            return steps_value(count, start, progress);
        }
        f64::from(self.animato().apply(progress.clamp(0.0, 1.0) as f32))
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

    pub(crate) fn animato(self) -> animato::Easing {
        match self {
            Self::Linear => animato::Easing::Linear,
            Self::InQuad => animato::Easing::EaseInQuad,
            Self::OutQuad => animato::Easing::EaseOutQuad,
            Self::InOutQuad => animato::Easing::EaseInOutQuad,
            Self::InCubic => animato::Easing::EaseInCubic,
            Self::OutCubic => animato::Easing::EaseOutCubic,
            Self::InOutCubic => animato::Easing::EaseInOutCubic,
            Self::InQuart => animato::Easing::EaseInQuart,
            Self::OutQuart => animato::Easing::EaseOutQuart,
            Self::InOutQuart => animato::Easing::EaseInOutQuart,
            Self::InQuint => animato::Easing::EaseInQuint,
            Self::OutQuint => animato::Easing::EaseOutQuint,
            Self::InOutQuint => animato::Easing::EaseInOutQuint,
            Self::InSine => animato::Easing::EaseInSine,
            Self::OutSine => animato::Easing::EaseOutSine,
            Self::InOutSine => animato::Easing::EaseInOutSine,
            Self::InExpo => animato::Easing::EaseInExpo,
            Self::OutExpo => animato::Easing::EaseOutExpo,
            Self::InOutExpo => animato::Easing::EaseInOutExpo,
            Self::InCirc => animato::Easing::EaseInCirc,
            Self::OutCirc => animato::Easing::EaseOutCirc,
            Self::InOutCirc => animato::Easing::EaseInOutCirc,
            Self::InBack => animato::Easing::EaseInBack,
            Self::OutBack => animato::Easing::EaseOutBack,
            Self::InOutBack => animato::Easing::EaseInOutBack,
            Self::InBounce => animato::Easing::EaseInBounce,
            Self::OutBounce => animato::Easing::EaseOutBounce,
            Self::InOutBounce => animato::Easing::EaseInOutBounce,
            Self::CubicBezier { x1, y1, x2, y2 } => {
                animato::Easing::CubicBezier(x1 as f32, y1 as f32, x2 as f32, y2 as f32)
            }
            // The clock runs straight and the curve is applied on top of it:
            // animato's own easings are function pointers and a spline is data.
            Self::Spline(_) | Self::Steps { .. } => animato::Easing::Linear,
        }
    }
}

/// CSS `steps(count, start | end)` at `progress`.
fn steps_value(count: u32, start: bool, progress: f64) -> f64 {
    let p = progress.clamp(0.0, 1.0);
    if p >= 1.0 {
        return 1.0;
    }
    let n = f64::from(count.max(1));
    let jumps = (p * n).floor() + if start { 1.0 } else { 0.0 };
    (jumps / n).min(1.0)
}
