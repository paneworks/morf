//! The fields areas are hit by: their outlines fitted as soon as they are
//! laid out, and where they cover as the input region a compositor is
//! given.

use morf_app::InputRect;
use morf_layout::Layout;
use morf_render::field::HitTwin;
use morf_scene::{NodeHandle, Scene};
use morf_value::region::{Rect, mask_rects};

/// Fits the outlines of the fields the areas laid out in `layout` are hit
/// by, those not fitted yet, so a press finds them before anything is drawn.
pub(crate) fn fit_hit_twins(
    scene: &Scene,
    layout: &Layout,
    text: &mut morf_text::TextSystem,
) -> Result<(), String> {
    let areas: Vec<NodeHandle> = scene
        .hit_shaped_areas()
        .filter(|area| layout.geometry(*area).is_some())
        .collect();
    for area in areas {
        HitTwin::fit_for(scene, layout, area, 1.0, text).map_err(|error| error.to_string())?;
    }
    Ok(())
}

/// The input region of a surface laid out as `layout`: each area's box, or
/// for one hit by its shape the pixels its field covers, sampled
/// `samples` times across each.
pub(crate) fn input_rects(
    scene: &Scene,
    layout: &Layout,
    samples: u32,
) -> Result<Vec<InputRect>, String> {
    let mut rects = Vec::new();
    for each in layout
        .input_boxes(scene)
        .map_err(|error| error.to_string())?
    {
        let left = each.bounds.x.floor() as i32;
        let top = each.bounds.y.floor() as i32;
        let right = (each.bounds.x + each.bounds.width).ceil() as i32;
        let bottom = (each.bounds.y + each.bounds.height).ceil() as i32;
        let window = Rect {
            x: left,
            y: top,
            width: right - left,
            height: bottom - top,
        };
        let twin = match each.shaped {
            Some(area) => HitTwin::of(scene, layout, area).map_err(|error| error.to_string())?,
            None => None,
        };
        let covered = match twin {
            Some(twin) => {
                let mask = twin.mask([left, top, window.width, window.height], samples);
                mask_rects(window, &mask).unwrap_or_else(|_| vec![window])
            }
            None => vec![window],
        };
        rects.extend(covered.into_iter().map(|rect| InputRect {
            x: rect.x,
            y: rect.y,
            width: rect.width,
            height: rect.height,
        }));
    }
    Ok(rects)
}
