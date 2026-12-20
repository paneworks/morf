//! Timing curves given as a scene value: a name (morf-scene's
//! [`Easing::named`]), a cubic Bezier, a spline, steps or a spring -- what a
//! behaviour's, a loop's and a theme token's `easing` say.

use morf_scene::{Easing, SpringCurve, Value};

use super::behaviors::*;

/// A cubic Bezier timing curve; its x controls must stay in 0..1 so time
/// runs one way.
pub fn cubic_bezier(x1: f64, y1: f64, x2: f64, y2: f64) -> Result<Easing, String> {
    if !(0.0..=1.0).contains(&x1) || !(0.0..=1.0).contains(&x2) {
        return Err("easing x1 and x2 must be between 0 and 1".into());
    }
    Ok(Easing::CubicBezier { x1, y1, x2, y2 })
}

/// A spring's path as a curve: `{ mass, stiffness, damping | damping_ratio,
/// velocity, epsilon, clamp }`, over the time it takes to settle.
fn spring_curve(fields: &std::collections::BTreeMap<String, Value>) -> Result<Easing, String> {
    let number = |field: &str, default: f64| match fields.get(field) {
        None | Some(Value::Nil) => Ok(default),
        Some(Value::Number(value)) if value.is_finite() => Ok(*value),
        _ => Err(format!("easing spring {field} must be a finite number")),
    };
    let optional = |field: &str| match fields.get(field) {
        None | Some(Value::Nil) => Ok(None),
        _ => number(field, 0.0).map(Some),
    };
    let spring = spring_settings(
        number("mass", SPRING_MASS)?,
        number("stiffness", SPRING_STIFFNESS)?,
        optional("damping")?,
        optional("damping_ratio")?,
    )?;
    let epsilon = number("epsilon", SPRING_EPSILON)?;
    if epsilon <= 0.0 {
        return Err("easing spring epsilon must be greater than zero".to_owned());
    }
    let clamp = match fields.get("clamp") {
        None | Some(Value::Nil) => false,
        Some(Value::Bool(clamp)) => *clamp,
        _ => return Err("easing spring clamp must be boolean".to_owned()),
    };
    Ok(Easing::Spring(SpringCurve::settling(
        spring,
        number("velocity", 0.0)?,
        epsilon,
        clamp,
    )))
}

/// A timing curve from a value a binding returned: a name, or a cubic Bezier
/// as `{ x1 = .., y1 = .., x2 = .., y2 = .. }` or four numbers in that order.
pub fn easing_from_scene(value: &Value) -> Result<Easing, String> {
    match value {
        Value::Nil => Ok(Easing::Linear),
        Value::String(name) => Easing::named(name),
        Value::Map(fields) if fields.contains_key("spring") => match fields.get("spring") {
            Some(Value::Map(spring)) => spring_curve(spring),
            _ => Err("easing spring must be a table of its settings".to_owned()),
        },
        Value::Map(fields) if fields.contains_key("steps") => {
            let count = match fields.get("steps") {
                Some(Value::Number(n)) if n.is_finite() && *n >= 1.0 && n.fract() == 0.0 => {
                    *n as u32
                }
                _ => return Err("easing steps must be a whole number above 0".to_owned()),
            };
            let start = match fields.get("jump") {
                None | Some(Value::Nil) => false,
                Some(Value::String(side)) if side == "end" => false,
                Some(Value::String(side)) if side == "start" => true,
                _ => return Err("easing jump must be \"start\" or \"end\"".to_owned()),
            };
            Ok(Easing::Steps { count, start })
        }
        Value::Map(fields) if fields.contains_key("spline") => {
            let Some(Value::List(points)) = fields.get("spline") else {
                return Err("easing spline must be a list of numbers".to_owned());
            };
            let points = points
                .iter()
                .map(|point| match point {
                    Value::Number(value) => Ok(*value),
                    _ => Err("easing spline must be a list of numbers".to_owned()),
                })
                .collect::<Result<Vec<f64>, String>>()?;
            Easing::spline(&points)
        }
        Value::Map(fields) => {
            let read = |field: &str| match fields.get(field) {
                Some(Value::Number(value)) if value.is_finite() => Ok(*value),
                _ => Err(format!("easing {field} must be a finite number")),
            };
            cubic_bezier(read("x1")?, read("y1")?, read("x2")?, read("y2")?)
        }
        Value::List(points) => {
            let read = |index: usize, field: &str| match points.get(index) {
                Some(Value::Number(value)) if value.is_finite() => Ok(*value),
                _ => Err(format!("easing {field} must be a finite number")),
            };
            if points.len() != 4 {
                return Err("a cubic Bezier easing is four numbers: x1, y1, x2, y2".to_owned());
            }
            cubic_bezier(
                read(0, "x1")?,
                read(1, "y1")?,
                read(2, "x2")?,
                read(3, "y2")?,
            )
        }
        _ => Err(
            "easing must be a string, a cubic Bezier table, { spline = { ... } }, { steps = n } \
             or { spring = { ... } }"
                .to_owned(),
        ),
    }
}
