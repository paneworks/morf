//! Where a layer's outline comes from when it is a run of text.

use morf_layout::FontAxis;
use morf_scene::{NodeHandle, Scene};

use crate::commands::GlyphRun;
use crate::sdf::RenderError;

/// The run of text an `SdfShape` names in `text`, in its face, weight and
/// axes; `None` when it names none.
pub(super) fn glyph_run(
    scene: &Scene,
    node: NodeHandle,
) -> Result<Option<Box<GlyphRun>>, RenderError> {
    let text = scene.string_value(node, "text")?;
    if text.is_empty() {
        return Ok(None);
    }
    let axes = FontAxis::parse_map(scene.current(node, "axes")?).map_err(RenderError::Scene)?;
    Ok(Some(Box::new(GlyphRun {
        text: text.into(),
        family: weighted(
            scene.string_value(node, "font_family")?,
            scene.number(node, "font_weight")?,
        ),
        axes,
    })))
}

/// A face as the text system is asked for an outline: the family, and a
/// weight other than regular after a NUL.
pub(super) fn weighted(family: &str, weight: f64) -> Box<str> {
    let weight = weight.round().clamp(1.0, 1000.0) as u16;
    if weight == 400 {
        family.into()
    } else {
        format!("{family}\0{weight}").into()
    }
}
