//! The style manager: which colour scheme applies and which accent, as
//! AdwStyleManager decides them.
//!
//! - `style_dark(scheme, system) -> bool`: whether the dark style applies.
//! - `style_accents() -> { names }`: the named accents, in Adw's order.
//! - `accent_rgba(name) -> color`: a named accent's background colour.
//! - `accent_nearest(color) -> name`: the named accent nearest a colour.
//! - `rgba_to_standalone(color, dark) -> color`: an accent for text.

use std::rc::Rc;

use morf_value::{Color, IpcTable, IpcValue};

use crate::module::NativeFunction;
use crate::value::text;

/// The schemes an application asks for.
pub const COLOR_SCHEMES: [&str; 5] = [
    "default",
    "force_light",
    "prefer_light",
    "prefer_dark",
    "force_dark",
];

/// libadwaita's named accents and their background colours.
pub const ACCENTS: [(&str, u32); 9] = [
    ("blue", 0x3584e4),
    ("teal", 0x2190a4),
    ("green", 0x3a944a),
    ("yellow", 0xc88800),
    ("orange", 0xed5b00),
    ("red", 0xe62d42),
    ("pink", 0xd56199),
    ("purple", 0x9141ac),
    ("slate", 0x6f8396),
];

/// Whether the dark style applies for the application's `scheme` and the
/// desktop's preference `system` ("dark", "light" or "none").
pub fn is_dark(scheme: &str, system: &str) -> Result<bool, String> {
    Ok(match scheme {
        "force_light" => false,
        "force_dark" => true,
        "default" | "prefer_light" => system == "dark",
        "prefer_dark" => system != "light",
        other => {
            return Err(format!(
                "color scheme {other:?} is not one of {}",
                COLOR_SCHEMES.join(", ")
            ));
        }
    })
}

/// A named accent's background colour.
pub fn accent(name: &str) -> Option<Color> {
    ACCENTS
        .iter()
        .find(|(n, _)| *n == name)
        .map(|(_, rgb)| Color::rgba8((rgb >> 16) as u8, (rgb >> 8) as u8, *rgb as u8, 255))
}

/// The named accent nearest `color` in Oklab.
pub fn nearest_accent(color: Color) -> &'static str {
    let at = oklab(color);
    let distance = |c: Color| {
        let o = oklab(c);
        (0..3).map(|i| (o[i] - at[i]).powi(2)).sum::<f32>()
    };
    ACCENTS
        .iter()
        .map(|(name, _)| (*name, distance(accent(name).unwrap_or(color))))
        .min_by(|a, b| a.1.total_cmp(&b.1))
        .map_or("blue", |(name, _)| name)
}

/// An accent made legible as text on the window: its Oklab lightness held
/// at most 0.5 on a light window and at least 0.85 on a dark one.
pub fn standalone(color: Color, dark: bool) -> Color {
    let [l, a, b] = oklab(color);
    let l = if dark { l.max(0.85) } else { l.min(0.5) };
    let mut out = from_oklab([l, a, b]);
    out.alpha = color.alpha;
    out
}

fn linear(c: f32) -> f32 {
    if c <= 0.04045 {
        c / 12.92
    } else {
        ((c + 0.055) / 1.055).powf(2.4)
    }
}

fn gamma(c: f32) -> f32 {
    let c = c.clamp(0.0, 1.0);
    if c <= 0.003_130_8 {
        12.92 * c
    } else {
        1.055 * c.powf(1.0 / 2.4) - 0.055
    }
}

fn oklab(color: Color) -> [f32; 3] {
    let (r, g, b) = (linear(color.red), linear(color.green), linear(color.blue));
    let l = (0.412_221_46 * r + 0.536_332_55 * g + 0.051_445_995 * b).cbrt();
    let m = (0.211_903_5 * r + 0.680_699_5 * g + 0.107_396_96 * b).cbrt();
    let s = (0.088_302_46 * r + 0.281_718_85 * g + 0.629_978_7 * b).cbrt();
    [
        0.210_454_26 * l + 0.793_617_8 * m - 0.004_072_047 * s,
        1.977_998_5 * l - 2.428_592_2 * m + 0.450_593_7 * s,
        0.025_904_037 * l + 0.782_771_77 * m - 0.808_675_77 * s,
    ]
}

fn from_oklab([l, a, b]: [f32; 3]) -> Color {
    let l_ = (l + 0.396_337_78 * a + 0.215_803_76 * b).powi(3);
    let m_ = (l - 0.105_561_346 * a - 0.063_854_17 * b).powi(3);
    let s_ = (l - 0.089_484_18 * a - 1.291_485_5 * b).powi(3);
    Color {
        red: gamma(4.076_741_7 * l_ - 3.307_711_6 * m_ + 0.230_969_94 * s_),
        green: gamma(-1.268_438 * l_ + 2.609_757_4 * m_ - 0.341_319_38 * s_),
        blue: gamma(-0.004_196_086_3 * l_ - 0.703_418_6 * m_ + 1.707_614_7 * s_),
        alpha: 1.0,
    }
}

fn color_of(value: Option<&IpcValue>) -> Result<Color, String> {
    match value {
        Some(IpcValue::Color(color)) => Ok(*color),
        Some(IpcValue::String(s)) => {
            Color::parse(s).ok_or_else(|| format!("{s:?} is not a colour"))
        }
        _ => Err("expected a colour".into()),
    }
}

/// The style manager's functions of `morf.kit.native`.
pub(crate) fn functions() -> Vec<(&'static str, NativeFunction)> {
    vec![
        (
            "style_dark",
            Rc::new(|arguments: Vec<IpcValue>| {
                let scheme = text(arguments.first()).unwrap_or("default");
                let system = text(arguments.get(1)).unwrap_or("none");
                Ok(vec![is_dark(scheme, system)?.into()])
            }),
        ),
        (
            "style_accents",
            Rc::new(|_| {
                let names = ACCENTS.iter().map(|(n, _)| IpcValue::from(*n)).collect();
                Ok(vec![IpcValue::Table(std::sync::Arc::new(IpcTable::List(
                    names,
                )))])
            }),
        ),
        (
            "accent_rgba",
            Rc::new(|arguments: Vec<IpcValue>| {
                let name = text(arguments.first()).unwrap_or("blue");
                let color = accent(name).ok_or_else(|| format!("no accent colour {name:?}"))?;
                Ok(vec![IpcValue::Color(color)])
            }),
        ),
        (
            "accent_nearest",
            Rc::new(|arguments: Vec<IpcValue>| {
                Ok(vec![nearest_accent(color_of(arguments.first())?).into()])
            }),
        ),
        (
            "rgba_to_standalone",
            Rc::new(|arguments: Vec<IpcValue>| {
                let dark = matches!(arguments.get(1), Some(IpcValue::Boolean(true)));
                Ok(vec![IpcValue::Color(standalone(
                    color_of(arguments.first())?,
                    dark,
                ))])
            }),
        ),
    ]
}

#[cfg(test)]
mod tests {
    use super::*;

    fn hex(color: Color) -> String {
        let byte = |c: f32| (c.clamp(0.0, 1.0) * 255.0).round() as u8;
        format!(
            "#{:02x}{:02x}{:02x}",
            byte(color.red),
            byte(color.green),
            byte(color.blue)
        )
    }

    #[test]
    fn each_scheme_resolves_against_the_desktop_as_adw_does() {
        let table = [
            ("default", [false, false, true]),
            ("force_light", [false, false, false]),
            ("prefer_light", [false, false, true]),
            ("prefer_dark", [true, false, true]),
            ("force_dark", [true, true, true]),
        ];
        for (scheme, expected) in table {
            for (system, dark) in ["none", "light", "dark"].iter().zip(expected) {
                assert_eq!(is_dark(scheme, system), Ok(dark), "{scheme} on {system}");
            }
        }
        assert!(is_dark("sepia", "none").is_err());
    }

    #[test]
    fn the_named_accents_carry_adw_colours_and_the_nearest_is_found() {
        assert_eq!(hex(accent("blue").unwrap()), "#3584e4");
        assert_eq!(hex(accent("slate").unwrap()), "#6f8396");
        assert!(accent("beige").is_none());
        assert_eq!(nearest_accent(Color::rgba8(0x1c, 0x71, 0xd8, 255)), "blue");
        assert_eq!(nearest_accent(Color::rgba8(0x26, 0xa2, 0x69, 255)), "green");
        assert_eq!(nearest_accent(Color::rgba8(0xff, 0x00, 0x00, 255)), "red");
    }

    #[test]
    fn a_standalone_accent_is_darker_on_light_and_lighter_on_dark() {
        let blue = accent("blue").unwrap();
        assert_eq!(hex(standalone(blue, false)), "#0461be");
        assert_eq!(hex(standalone(blue, true)), "#81d0ff");
        let back = from_oklab(oklab(blue));
        assert_eq!(hex(back), "#3584e4", "Oklab round-trips");
    }
}
