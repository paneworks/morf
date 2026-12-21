//! Where a surface takes input: the boxes of its areas, for the
//! compositor's input region.

use morf_scene::{Element, NodeHandle, Scene};

use crate::geometry::{Geometry, Transform2D};
use crate::helpers::LayoutError;
use crate::hit_shape::hit_shape;
use crate::layout::Layout;
use crate::transform::node_transform;

/// One box of a surface's input region, and the area it is the box of when
/// that area is hit by its shape: then only where the shape covers is in.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct InputBox {
    pub bounds: Geometry,
    pub shaped: Option<NodeHandle>,
}

impl Layout {
    /// Collects enabled MouseArea and DropArea rectangles for the Wayland
    /// input region.
    pub fn input_geometry(&self, scene: &Scene) -> Result<Vec<Geometry>, LayoutError> {
        Ok(self
            .input_boxes(scene)?
            .into_iter()
            .map(|each| each.bounds)
            .collect())
    }

    /// The boxes [`Layout::input_geometry`] collects, each with its area when
    /// that area is hit by its shape.
    pub fn input_boxes(&self, scene: &Scene) -> Result<Vec<InputBox>, LayoutError> {
        let mut rectangles = Vec::new();
        for root in scene.roots() {
            self.collect_input_geometry(scene, root, Transform2D::IDENTITY, None, &mut rectangles)?;
        }
        Ok(rectangles)
    }

    fn collect_input_geometry(
        &self,
        scene: &Scene,
        node: NodeHandle,
        inherited: Transform2D,
        inherited_clip: Option<Geometry>,
        rectangles: &mut Vec<InputBox>,
    ) -> Result<(), LayoutError> {
        // A node on its way out is drawn, and nothing else: no input.
        if !scene.bool_value(node, "visible")?
            || !scene.bool_value(node, "enabled")?
            || scene.is_exiting(node)
        {
            return Ok(());
        }
        let Some(geometry) = self.geometry(node) else {
            return Ok(());
        };
        let transform = inherited.then(node_transform(scene, node, geometry)?);
        let clip = if scene.bool_value(node, "clip")? {
            let bounds = transform.bounds(geometry);
            Some(inherited_clip.map_or(bounds, |clip| intersect_input(clip, bounds)))
        } else {
            inherited_clip
        };
        // Clipped-away pages cannot take input; skip their controls as a group.
        if clip.is_some_and(|clip| clip.width <= 0.0 || clip.height <= 0.0) {
            return Ok(());
        }
        // A DropArea takes input too: the compositor sends a drag only to the
        // surface whose input region is under it; and a text input takes the
        // pointer itself.
        let element = scene.element(node)?;
        let interactive = matches!(
            element,
            Element::MouseArea | Element::DropArea | Element::TextInput | Element::Terminal
        );
        // A link in a label takes the pointer where it is laid out.
        let linked = element == Element::Text
            && matches!(scene.current(node, "links"), Ok(morf_scene::Value::List(links)) if !links.is_empty());
        if interactive || linked {
            let bounds = transform.bounds(geometry);
            let bounds = clip.map_or(bounds, |clip| intersect_input(clip, bounds));
            if bounds.width > 0.0 && bounds.height > 0.0 {
                let shaped = element == Element::MouseArea && hit_shape(scene, node).is_some();
                rectangles.push(InputBox {
                    bounds,
                    shaped: shaped.then_some(node),
                });
            }
        }
        for &child in scene.children(node)? {
            // A mask is drawn only as a mask, and takes no input.
            if scene.is_mask(child) {
                continue;
            }
            self.collect_input_geometry(scene, child, transform, clip, rectangles)?;
        }
        Ok(())
    }
}

fn intersect_input(left: Geometry, right: Geometry) -> Geometry {
    let x = left.x.max(right.x);
    let y = left.y.max(right.y);
    Geometry {
        x,
        y,
        width: ((left.x + left.width).min(right.x + right.width) - x).max(0.0),
        height: ((left.y + left.height).min(right.y + right.height) - y).max(0.0),
    }
}
