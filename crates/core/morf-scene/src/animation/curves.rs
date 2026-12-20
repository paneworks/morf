//! The named timing curves as functions of progress in 0..1: Penner's
//! polynomial, sine, exponential, circular, back, elastic and bounce
//! curves, CSS's cubic Bezier and `steps()`.

use std::f64::consts::PI;

const BACK: f64 = 1.701_58;

/// The ease-in half of a curve family run in, then mirrored out.
pub(crate) fn in_out(t: f64, ease_in: impl Fn(f64) -> f64) -> f64 {
    if t < 0.5 {
        ease_in(t * 2.0) / 2.0
    } else {
        1.0 - ease_in((1.0 - t) * 2.0) / 2.0
    }
}

/// An ease-in curve played backwards: fast first, slow at the end.
pub(crate) fn out(t: f64, ease_in: impl Fn(f64) -> f64) -> f64 {
    1.0 - ease_in(1.0 - t)
}

pub(crate) fn power(t: f64, n: i32) -> f64 {
    t.powi(n)
}

pub(crate) fn sine(t: f64) -> f64 {
    1.0 - (t * PI / 2.0).cos()
}

pub(crate) fn in_out_sine(t: f64) -> f64 {
    -((PI * t).cos() - 1.0) / 2.0
}

pub(crate) fn expo(t: f64) -> f64 {
    if t <= 0.0 {
        0.0
    } else {
        2f64.powf(10.0 * (t - 1.0))
    }
}

pub(crate) fn out_expo(t: f64) -> f64 {
    if t >= 1.0 {
        1.0
    } else {
        1.0 - 2f64.powf(-10.0 * t)
    }
}

pub(crate) fn circ(t: f64) -> f64 {
    1.0 - (1.0 - t * t).max(0.0).sqrt()
}

/// Overshoots backwards by `s` before it goes.
pub(crate) fn back(t: f64, s: f64) -> f64 {
    t * t * ((s + 1.0) * t - s)
}

pub(crate) fn in_back(t: f64) -> f64 {
    back(t, BACK)
}

pub(crate) fn in_out_back(t: f64) -> f64 {
    in_out(t, |u| back(u, BACK * 1.525))
}

/// A decaying oscillation of period `p` that ends on 1.
pub(crate) fn elastic(t: f64, p: f64) -> f64 {
    if t <= 0.0 || t >= 1.0 {
        return t;
    }
    let q = t - 1.0;
    -(2f64.powf(10.0 * q) * ((q - p / 4.0) * 2.0 * PI / p).sin())
}

pub(crate) fn in_elastic(t: f64) -> f64 {
    elastic(t, 0.3)
}

pub(crate) fn in_out_elastic(t: f64) -> f64 {
    in_out(t, |u| elastic(u, 0.45))
}

pub(crate) fn out_bounce(t: f64) -> f64 {
    const K: f64 = 7.5625;
    if t < 1.0 / 2.75 {
        K * t * t
    } else if t < 2.0 / 2.75 {
        let t = t - 1.5 / 2.75;
        K * t * t + 0.75
    } else if t < 2.5 / 2.75 {
        let t = t - 2.25 / 2.75;
        K * t * t + 0.9375
    } else {
        let t = t - 2.625 / 2.75;
        K * t * t + 0.984_375
    }
}

pub(crate) fn in_bounce(t: f64) -> f64 {
    out(t, out_bounce)
}

/// The CSS cubic Bezier through `(x1, y1)` and `(x2, y2)` at time `x`,
/// its parameter found by bisection.
pub(crate) fn cubic_bezier(x1: f64, y1: f64, x2: f64, y2: f64, x: f64) -> f64 {
    let curve = |a: f64, b: f64, s: f64| {
        3.0 * a * s * (1.0 - s).powi(2) + 3.0 * b * s * s * (1.0 - s) + s.powi(3)
    };
    if x <= 0.0 || x >= 1.0 {
        return x.clamp(0.0, 1.0);
    }
    let (mut lo, mut hi) = (0.0, 1.0);
    for _ in 0..60 {
        let mid = (lo + hi) / 2.0;
        if curve(x1, x2, mid) < x {
            lo = mid
        } else {
            hi = mid
        }
    }
    curve(y1, y2, (lo + hi) / 2.0)
}

/// CSS `steps(count, start | end)` at `progress`.
pub(crate) fn steps(count: u32, start: bool, progress: f64) -> f64 {
    let p = progress.clamp(0.0, 1.0);
    if p >= 1.0 {
        return 1.0;
    }
    let n = f64::from(count.max(1));
    let jumps = (p * n).floor() + if start { 1.0 } else { 0.0 };
    (jumps / n).min(1.0)
}
