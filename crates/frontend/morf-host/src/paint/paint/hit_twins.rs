//! The fields areas are hit by: their outlines fitted as soon as they are
//! laid out, and where they cover as the input region a compositor is
//! given.

use morf_app::InputRect;
use morf_layout::Layout;
use morf_render::field::HitTwin;
use morf_scene::{NodeHandle, Scene};
use morf_value::region::Rect;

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
/// `samples` times across each. A shape within what is already in is not
/// measured: the boxes come first, then the shapes from the largest down.
pub(crate) fn input_rects(
    scene: &Scene,
    layout: &Layout,
    samples: u32,
) -> Result<Vec<InputRect>, String> {
    let mut boxes: Vec<_> = layout
        .input_boxes(scene)
        .map_err(|error| error.to_string())?
        .into_iter()
        .map(|each| {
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
            (each, window)
        })
        .collect();
    boxes.sort_by_key(|(each, window)| {
        let area = i64::from(window.width) * i64::from(window.height);
        each.shaped.map(|_| std::cmp::Reverse(area))
    });
    let mut rects: Vec<InputRect> = Vec::new();
    for (each, window) in boxes {
        if each.shaped.is_some() && rects.iter().any(|rect| holds(rect, &window)) {
            continue;
        }
        let twin = match each.shaped {
            Some(area) => HitTwin::of(scene, layout, area).map_err(|error| error.to_string())?,
            None => None,
        };
        let covered = match twin {
            Some(twin) => twin.rects(window, samples),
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

/// Whether `rect` holds the whole of `window`.
fn holds(rect: &InputRect, window: &Rect) -> bool {
    rect.x <= window.x
        && rect.y <= window.y
        && rect.x + rect.width >= window.x + window.width
        && rect.y + rect.height >= window.y + window.height
}
