//! Hit tests that take an area's shape: layout finds the areas whose boxes
//! are under a point, topmost first, and one hit by the field it is drawn
//! with takes the point only where that field covers it.

use morf_layout::{Hit, Layout};
use morf_lua::Runtime;
use morf_render::field::HitTwin;
use morf_scene::NodeHandle;

/// What a hit test asks of each area it finds: whether that area takes
/// this point at all.
pub type Accept<'a> = &'a dyn Fn(&Runtime, NodeHandle) -> bool;

/// The topmost enabled MouseArea under a point that `accept` takes, each
/// hit by its shape where it has one.
pub fn hit_at(
    runtime: &mut Runtime,
    layout: &Layout,
    (x, y): (f64, f64),
    accept: Accept<'_>,
) -> Result<Option<Hit>, String> {
    let shared: &Runtime = runtime;
    let candidates = layout
        .hit_candidates(&shared.scene(), x, y, &|node| accept(shared, node))
        .map_err(|error| error.to_string())?;
    first_covering(runtime, layout, (x, y), candidates)
}

/// Where a wheel turn goes, as [`Layout::wheel_hit_test`] finds it, each
/// area hit by its shape where it has one.
pub fn wheel_hit_at(
    runtime: &mut Runtime,
    layout: &Layout,
    (x, y): (f64, f64),
    accept: Accept<'_>,
) -> Result<Option<Hit>, String> {
    let shared: &Runtime = runtime;
    let candidates = layout
        .wheel_hit_candidates(&shared.scene(), x, y, &|node| accept(shared, node))
        .map_err(|error| error.to_string())?;
    first_covering(runtime, layout, (x, y), candidates)
}

fn first_covering(
    runtime: &mut Runtime,
    layout: &Layout,
    point: (f64, f64),
    candidates: Vec<Hit>,
) -> Result<Option<Hit>, String> {
    for hit in candidates {
        if covers(runtime, layout, hit.node, point)? {
            return Ok(Some(hit));
        }
    }
    Ok(None)
}

/// Whether `area` takes a point inside its box: anywhere when it is hit by
/// its box, else where its field covers it.
pub fn covers(
    runtime: &mut Runtime,
    layout: &Layout,
    area: NodeHandle,
    (x, y): (f64, f64),
) -> Result<bool, String> {
    let twin = HitTwin::of(&runtime.scene(), layout, area).map_err(|error| error.to_string())?;
    Ok(twin.is_none_or(|twin| {
        twin.covers(x, y, &mut |call| {
            runtime.sdf_shape_distance(call.id, call.params, call.half, call.point)
        })
    }))
}
