//! Areas hit by the field they are drawn with rather than by their box.
//!
//! Layout knows only boxes, so a hit test here hands back every area whose
//! box is under the point, topmost first, down to the first one hit by its
//! box: whoever holds the fields asks each shaped one in turn whether its
//! shape covers the point, and the first that does (or the box at the end)
//! takes it.

use morf_scene::{Element, NodeHandle, Scene};

use crate::helpers::LayoutError;
use crate::hit::Hit;
use crate::layout::Layout;

/// The drawing `area` is hit by, or `None` when it is hit by its box: its
/// `hit_shape` unless `hit` is `"box"`, and with `"shape"` the first field
/// drawn inside it when it names none.
pub fn hit_shape(scene: &Scene, area: NodeHandle) -> Option<NodeHandle> {
    if scene.element(area).ok()? != Element::MouseArea {
        return None;
    }
    match scene.string_value(area, "hit").ok()? {
        "box" => None,
        "shape" => scene.hit_shape(area).or_else(|| own_field(scene, area)),
        _ => scene.hit_shape(area),
    }
}

/// The first field drawn inside `node`, not inside another area in it.
fn own_field(scene: &Scene, node: NodeHandle) -> Option<NodeHandle> {
    for &child in scene.children(node).ok()? {
        if scene.is_mask(child) {
            continue;
        }
        match scene.element(child).ok()? {
            Element::Sdf => return Some(child),
            Element::MouseArea => {}
            _ => {
                if let Some(field) = own_field(scene, child) {
                    return Some(field);
                }
            }
        }
    }
    None
}

impl Layout {
    /// The enabled MouseAreas under a point that `accept` takes, topmost
    /// first, down to and including the first one hit by its box.
    pub fn hit_candidates(
        &self,
        scene: &Scene,
        x: f64,
        y: f64,
        accept: &dyn Fn(NodeHandle) -> bool,
    ) -> Result<Vec<Hit>, LayoutError> {
        self.candidates(scene, &[Element::MouseArea], (x, y), accept)
    }

    /// [`Layout::wheel_hit_test`]'s areas and Flickables as
    /// [`Layout::hit_candidates`] gives them.
    pub fn wheel_hit_candidates(
        &self,
        scene: &Scene,
        x: f64,
        y: f64,
        accept: &dyn Fn(NodeHandle) -> bool,
    ) -> Result<Vec<Hit>, LayoutError> {
        self.candidates(
            scene,
            &[Element::MouseArea, Element::Flickable],
            (x, y),
            accept,
        )
    }

    fn candidates(
        &self,
        scene: &Scene,
        elements: &[Element],
        point: (f64, f64),
        accept: &dyn Fn(NodeHandle) -> bool,
    ) -> Result<Vec<Hit>, LayoutError> {
        let mut hits = Vec::new();
        self.walk_hits(scene, elements, point, accept, &mut |hit| {
            hits.push(hit);
            hit_shape(scene, hit.node).is_none()
        })?;
        Ok(hits)
    }
}
