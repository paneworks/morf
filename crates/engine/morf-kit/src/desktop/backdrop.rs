//! `Backdrop`: a wallpaper -- an image laid over an output by its fit,
//! under a dimming scrim; a new image counts up its serial, which a skin
//! may cross-fade by.
//!
//! Settings: `fit` (`"fill"` covers the output, cropping; `"fit"` shows
//! the whole image; `"stretch"`; `"center"` at its own size; `"tile"`),
//! `dim` (0 to 1), `blur` (px), `width` and `height` (the output's),
//! `source_width` and `source_height` (the image's).
//!
//! State: `fit`, `dim`, `blur`, `width`, `height`, `source_width`,
//! `source_height`, `x`, `y`, `image_width`, `image_height` (where the
//! image goes, over the output), `scale`, `serial` (counts images).
//!
//! Events: the base's, `"source"` (width, height: a new image),
//! `"resize"` (width, height: the output's). Signals: `changed` (serial).

use morf_value::IpcValue;

use super::{choice, settle};
use crate::control::ControlState;
use crate::value::number;
use crate::{Archetype, Effects};

const FITS: &[&str] = &["fill", "fit", "stretch", "center", "tile"];

pub(crate) struct Backdrop {
    base: ControlState,
    fit: &'static str,
    dim: f64,
    blur: f64,
    output: (f64, f64),
    source: (f64, f64),
    serial: i64,
}

impl Backdrop {
    pub(crate) fn new() -> Self {
        Self {
            base: ControlState::default(),
            fit: "fill",
            dim: 0.0,
            blur: 0.0,
            output: (0.0, 0.0),
            source: (0.0, 0.0),
            serial: 0,
        }
    }

    /// Where the image goes: x, y, width, height and the scale it is drawn at.
    fn placement(&self) -> (f64, f64, f64, f64, f64) {
        let (ow, oh) = self.output;
        let (sw, sh) = self.source;
        if sw <= 0.0 || sh <= 0.0 {
            return (0.0, 0.0, ow, oh, 1.0);
        }
        let scale = match self.fit {
            "fill" => (ow / sw).max(oh / sh),
            "fit" => (ow / sw).min(oh / sh),
            "stretch" => return (0.0, 0.0, ow, oh, 1.0),
            "tile" => return (0.0, 0.0, sw, sh, 1.0),
            _ => 1.0,
        };
        let (w, h) = (sw * scale, sh * scale);
        ((ow - w) / 2.0, (oh - h) / 2.0, w, h, scale)
    }

    fn fields(&self) -> Vec<(String, IpcValue)> {
        let (x, y, w, h, scale) = self.placement();
        vec![
            ("fit".into(), self.fit.into()),
            ("dim".into(), self.dim.into()),
            ("blur".into(), self.blur.into()),
            ("width".into(), self.output.0.into()),
            ("height".into(), self.output.1.into()),
            ("source_width".into(), self.source.0.into()),
            ("source_height".into(), self.source.1.into()),
            ("x".into(), x.into()),
            ("y".into(), y.into()),
            ("image_width".into(), w.into()),
            ("image_height".into(), h.into()),
            ("scale".into(), scale.into()),
            ("serial".into(), self.serial.into()),
        ]
    }
}

fn size(arguments: &[IpcValue]) -> (f64, f64) {
    let n = |i: usize| number(arguments.get(i)).unwrap_or(0.0).max(0.0);
    (n(0), n(1))
}

impl Archetype for Backdrop {
    fn name(&self) -> &'static str {
        "Backdrop"
    }

    fn base(&self) -> Option<&ControlState> {
        Some(&self.base)
    }

    fn state(&self) -> Vec<(String, IpcValue)> {
        let mut fields = self.base.fields();
        fields.extend(self.fields());
        fields
    }

    fn handle(&mut self, event: &str, arguments: &[IpcValue]) -> Result<Effects, String> {
        let mut effects = Effects::default();
        match event {
            "source" => {
                self.source = size(arguments);
                self.serial += 1;
                effects.raise("changed", vec![self.serial.into()]);
            }
            "resize" => self.output = size(arguments),
            "clicked" | "key" => return Ok(effects),
            _ => {
                return self
                    .base
                    .handle(event, arguments)
                    .ok_or_else(|| format!("Backdrop has no event `{event}`"));
            }
        }
        settle(&mut effects, self.fields());
        Ok(effects)
    }

    fn configure(&mut self, field: &str, value: &IpcValue) -> Result<Effects, String> {
        if let Some(result) = self.base.configure(field, value) {
            return result;
        }
        let mut effects = Effects::default();
        let n = number(Some(value)).unwrap_or(0.0).max(0.0);
        match field {
            "fit" => self.fit = choice(value, FITS, "fill", "backdrop fit")?,
            "dim" => self.dim = n.min(1.0),
            "blur" => self.blur = n,
            "width" => self.output.0 = n,
            "height" => self.output.1 = n,
            "source_width" => self.source.0 = n,
            "source_height" => self.source.1 = n,
            _ => return Err(format!("Backdrop has no setting `{field}`")),
        }
        settle(&mut effects, self.fields());
        Ok(effects)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn placed(fit: &str) -> (f64, f64, f64, f64, f64) {
        let mut b = Backdrop::new();
        b.configure("fit", &fit.into()).unwrap();
        b.handle("resize", &[1920.into(), 1080.into()]).unwrap();
        b.handle("source", &[1000.into(), 1000.into()]).unwrap();
        b.placement()
    }

    #[test]
    fn each_fit_places_the_image() {
        assert_eq!(placed("fill"), (0.0, -420.0, 1920.0, 1920.0, 1.92));
        assert_eq!(placed("fit"), (420.0, 0.0, 1080.0, 1080.0, 1.08));
        assert_eq!(placed("stretch"), (0.0, 0.0, 1920.0, 1080.0, 1.0));
        assert_eq!(placed("center"), (460.0, 40.0, 1000.0, 1000.0, 1.0));
        assert_eq!(placed("tile"), (0.0, 0.0, 1000.0, 1000.0, 1.0));
    }

    #[test]
    fn a_new_image_counts_up_and_dim_is_held_to_one() {
        let mut b = Backdrop::new();
        let effects = b.handle("source", &[10.into(), 10.into()]).unwrap();
        assert_eq!(effects.signals, vec![("changed".into(), vec![1.into()])]);
        b.configure("dim", &3.into()).unwrap();
        assert_eq!(b.dim, 1.0);
        assert!(b.configure("fit", &"zoom".into()).is_err());
    }
}
