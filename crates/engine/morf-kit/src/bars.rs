//! AdwToolbarView's bars, kept by the Shell archetype: each edge's style
//! (`top_bar_style`, `bottom_bar_style`: "flat", "raised" or
//! "raised_border"), whether its bars are shown (`reveal_top_bars`,
//! `reveal_bottom_bars`) and whether the content reaches under them
//! (`extend_content_to_top_edge`, `extend_content_to_bottom_edge`).

use morf_value::IpcValue;

use crate::value::{expect_boolean, text};

/// AdwToolbarStyle's values.
pub(crate) const STYLES: [&str; 3] = ["flat", "raised", "raised_border"];

const FIELDS: [&str; 6] = [
    "top_bar_style",
    "bottom_bar_style",
    "reveal_top_bars",
    "reveal_bottom_bars",
    "extend_content_to_top_edge",
    "extend_content_to_bottom_edge",
];

#[derive(Clone, Debug, PartialEq)]
pub(crate) struct Bars {
    top_style: String,
    bottom_style: String,
    reveal_top: bool,
    reveal_bottom: bool,
    extend_top: bool,
    extend_bottom: bool,
}

impl Default for Bars {
    fn default() -> Self {
        Self {
            top_style: "raised".into(),
            bottom_style: "raised".into(),
            reveal_top: true,
            reveal_bottom: true,
            extend_top: false,
            extend_bottom: false,
        }
    }
}

impl Bars {
    /// Whether `field` is one of the bars' settings.
    pub(crate) fn knows(field: &str) -> bool {
        FIELDS.contains(&field)
    }

    pub(crate) fn configure(&mut self, field: &str, value: &IpcValue) -> Result<(), String> {
        let flag = || expect_boolean(Some(value), field);
        match field {
            "top_bar_style" | "bottom_bar_style" => {
                let style = text(Some(value)).unwrap_or("");
                if !STYLES.contains(&style) {
                    return Err(format!(
                        "{field} `{style}` is not flat, raised or raised_border"
                    ));
                }
                if field == "top_bar_style" {
                    self.top_style = style.into();
                } else {
                    self.bottom_style = style.into();
                }
            }
            "reveal_top_bars" => self.reveal_top = flag()?,
            "reveal_bottom_bars" => self.reveal_bottom = flag()?,
            "extend_content_to_top_edge" => self.extend_top = flag()?,
            "extend_content_to_bottom_edge" => self.extend_bottom = flag()?,
            _ => return Err(format!("no bar setting {field}")),
        }
        Ok(())
    }

    pub(crate) fn fields(&self) -> Vec<(String, IpcValue)> {
        vec![
            ("top_bar_style".into(), self.top_style.clone().into()),
            ("bottom_bar_style".into(), self.bottom_style.clone().into()),
            ("reveal_top_bars".into(), self.reveal_top.into()),
            ("reveal_bottom_bars".into(), self.reveal_bottom.into()),
            ("extend_content_to_top_edge".into(), self.extend_top.into()),
            (
                "extend_content_to_bottom_edge".into(),
                self.extend_bottom.into(),
            ),
        ]
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn get(bars: &Bars, name: &str) -> IpcValue {
        bars.fields()
            .into_iter()
            .find(|(f, _)| f == name)
            .map(|(_, v)| v)
            .unwrap()
    }

    #[test]
    fn styles_and_reveals_are_kept_and_checked() {
        let mut bars = Bars::default();
        assert_eq!(
            get(&bars, "top_bar_style"),
            IpcValue::String("raised".into())
        );
        bars.configure("top_bar_style", &IpcValue::String("raised_border".into()))
            .unwrap();
        bars.configure("reveal_bottom_bars", &IpcValue::Boolean(false))
            .unwrap();
        bars.configure("extend_content_to_top_edge", &IpcValue::Boolean(true))
            .unwrap();
        assert_eq!(
            get(&bars, "top_bar_style"),
            IpcValue::String("raised_border".into())
        );
        assert_eq!(get(&bars, "reveal_bottom_bars"), IpcValue::Boolean(false));
        assert_eq!(
            get(&bars, "extend_content_to_top_edge"),
            IpcValue::Boolean(true)
        );
        assert!(
            bars.configure("bottom_bar_style", &IpcValue::String("glass".into()))
                .is_err()
        );
        assert!(Bars::knows("reveal_top_bars") && !Bars::knows("width"));
    }
}
