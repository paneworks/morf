//! The math functions a shape may call, as the CPU works them out: WGSL's
//! own definitions, over four lanes.

use crate::ir::Builtin;
use crate::shape_steps::Lanes;

/// Whether a shape may call `builtin`.
pub(crate) fn provides(builtin: Builtin) -> bool {
    use Builtin as B;
    matches!(
        builtin,
        B::Abs
            | B::Acos
            | B::Acosh
            | B::Asin
            | B::Asinh
            | B::Atan
            | B::Atanh
            | B::Atan2
            | B::Ceil
            | B::Clamp
            | B::Cos
            | B::Cosh
            | B::Degrees
            | B::Distance
            | B::Dot
            | B::Exp
            | B::Exp2
            | B::Floor
            | B::FloorDiv
            | B::Fma
            | B::Fract
            | B::InverseSqrt
            | B::Length
            | B::Log
            | B::Log2
            | B::Max
            | B::Min
            | B::Mix
            | B::Normalize
            | B::Pow
            | B::Radians
            | B::Round
            | B::Saturate
            | B::Select
            | B::Sign
            | B::Sin
            | B::Sinh
            | B::Smoothstep
            | B::Sqrt
            | B::Step
            | B::Tan
            | B::Tanh
            | B::Trunc
            | B::Convert
    )
}

fn dot(a: Lanes, b: Lanes, width: usize) -> f32 {
    a.iter().zip(&b).take(width).map(|(a, b)| a * b).sum()
}

/// `builtin` of up to three arguments, the widest `width` components wide.
pub(crate) fn apply(builtin: Builtin, width: usize, [a, b, c]: [Lanes; 3]) -> Lanes {
    use Builtin as B;
    let one = |f: fn(f32) -> f32| a.map(f);
    let two = |f: fn(f32, f32) -> f32| std::array::from_fn(|i| f(a[i], b[i]));
    let three = |f: fn(f32, f32, f32) -> f32| std::array::from_fn(|i| f(a[i], b[i], c[i]));
    match builtin {
        B::Abs => one(f32::abs),
        B::Acos => one(f32::acos),
        B::Acosh => one(f32::acosh),
        B::Asin => one(f32::asin),
        B::Asinh => one(f32::asinh),
        B::Atan => one(f32::atan),
        B::Atanh => one(f32::atanh),
        B::Atan2 => two(f32::atan2),
        B::Ceil => one(f32::ceil),
        B::Clamp => three(|x, low, high| x.max(low).min(high)),
        B::Cos => one(f32::cos),
        B::Cosh => one(f32::cosh),
        B::Degrees => one(f32::to_degrees),
        B::Distance => {
            let apart = two(|a, b| a - b);
            [dot(apart, apart, width).sqrt(); 4]
        }
        B::Dot => [dot(a, b, width); 4],
        B::Exp => one(f32::exp),
        B::Exp2 => one(f32::exp2),
        B::Floor | B::FloorDiv => one(f32::floor),
        B::Fma => three(|a, b, c| a * b + c),
        B::Fract => one(|x| x - x.floor()),
        B::InverseSqrt => one(|x| 1.0 / x.sqrt()),
        B::Length => [dot(a, a, width).sqrt(); 4],
        B::Log => one(f32::ln),
        B::Log2 => one(f32::log2),
        B::Max => two(f32::max),
        B::Min => two(f32::min),
        B::Mix => three(|a, b, t| a * (1.0 - t) + b * t),
        B::Normalize => {
            let length = dot(a, a, width).sqrt();
            a.map(|x| x / length)
        }
        B::Pow => two(f32::powf),
        B::Radians => one(f32::to_radians),
        B::Round => one(f32::round_ties_even),
        B::Saturate => one(|x| x.clamp(0.0, 1.0)),
        B::Select => {
            if c[0] != 0.0 {
                b
            } else {
                a
            }
        }
        B::Sign => one(|x| if x == 0.0 { 0.0 } else { x.signum() }),
        B::Sin => one(f32::sin),
        B::Sinh => one(f32::sinh),
        B::Smoothstep => three(|low, high, x| {
            let t = ((x - low) / (high - low)).clamp(0.0, 1.0);
            t * t * (3.0 - 2.0 * t)
        }),
        B::Sqrt => one(f32::sqrt),
        B::Step => two(|edge, x| if x >= edge { 1.0 } else { 0.0 }),
        B::Tan => one(f32::tan),
        B::Tanh => one(f32::tanh),
        B::Trunc => one(f32::trunc),
        _ => a,
    }
}
