//! Where a field covers a point, for an area hit by its shape: the hit
//! layer and the layers that opt in, composed on the CPU as the shader
//! composes them, an outline counted as the band it paints.

mod cover;

use std::cell::RefCell;

use morf_layout::{Layout, Transform2D, hit_shape};
use morf_scene::{Color, Element, NodeHandle, Scene};
use morf_value::region::{EdgeMode, Shape};

use super::BorderAlignment;
use super::fitted::{fitted_outline, fitted_twin, is_fitted};
use super::twin::{Prepared, Take, compose_by, layer_value, prepare, shape_distance};
use crate::commands::SdfLayer;
use crate::effects::{scene_gradient, stroke_alignment};
use crate::paint_fields::{FieldDefaults, field_layers_of};
use crate::sdf::RenderError;

thread_local! {
    /// Drawings read for outlines fitted before anything is drawn.
    static DRAWINGS: RefCell<morf_vector::svg::SvgOutlines> =
        RefCell::new(morf_vector::svg::SvgOutlines::new());
}

/// A registered shape's layer measured at one point: what its Lua `cpu`
/// twin is asked.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct CustomCall {
    pub id: u16,
    /// Its parameters, in the order it declared them.
    pub params: [f32; 4],
    /// The layer's half size, in logical pixels.
    pub half: [f32; 2],
    /// The point from the layer's centre, in its own frame.
    pub point: [f32; 2],
}

/// The part of a field an area is hit by, ready to be asked at points of
/// the surface.
pub struct HitTwin {
    layers: Vec<SdfLayer>,
    /// Each layer's outline band, as its offset from the edge and half its
    /// width, when it counts as the outline it paints.
    bands: Vec<Option<(f32, f32)>>,
    transform: Transform2D,
    edge: EdgeMode,
    /// The field's corner on the surface, where a grid of its own starts.
    origin: [f32; 2],
}

impl HitTwin {
    /// The twin of what `area` is hit by, or `None` when its box is what it
    /// is hit by: it names no field, or the one it names is not drawn in
    /// `layout`.
    pub fn of(
        scene: &Scene,
        layout: &Layout,
        area: NodeHandle,
    ) -> Result<Option<Self>, RenderError> {
        let Some(shape) = hit_shape(scene, area) else {
            return Ok(None);
        };
        let (field, hit) = match scene.element(shape)? {
            Element::Sdf => (shape, None),
            _ => match enclosing_field(scene, shape)? {
                Some(field) => (field, Some(shape)),
                None => return Ok(None),
            },
        };
        let Some(bounds) = layout.geometry(field) else {
            return Ok(None);
        };
        if !shown(scene, field)? {
            return Ok(None);
        }
        let Ok(transform) = layout.chain_transform(scene, field) else {
            return Ok(None);
        };
        let defaults = FieldDefaults::of(scene, field, transform, Color::rgba8(0, 0, 0, 0))?;
        let mut found = Vec::new();
        field_layers_of(scene, layout, field, defaults, &mut |node, layer| {
            found.push((node, layer))
        })?;
        let index = match hit {
            Some(hit) => found.iter().position(|(node, _)| *node == hit),
            None => (!found.is_empty()).then_some(0),
        };
        let Some(index) = index else {
            return Ok(None);
        };
        let outline = Outline::of(scene, field)?;
        let edge = EdgeMode::parse(
            scene.string_value(field, "edge")?,
            scene.number(field, "edge_grid")? as f32,
        )
        .unwrap_or_default();
        let mut twin = Self {
            layers: Vec::new(),
            bands: Vec::new(),
            transform,
            edge,
            origin: [bounds.x as f32, bounds.y as f32],
        };
        for (at, (node, layer)) in found.into_iter().enumerate() {
            let stroke = match scene.string_value(node, "hit").unwrap_or("auto") {
                "fill" => false,
                "stroke" => true,
                _ if at == index => outline.only(&layer),
                _ => continue,
            };
            if at != index && layer.opacity <= 0.0 {
                continue;
            }
            twin.bands.push(stroke.then(|| outline.band(&layer)));
            twin.layers.push(layer);
        }
        super::snap_layers(&mut twin.layers, edge, [bounds.x, bounds.y]);
        Ok(Some(twin))
    }

    /// Whether a registered shape is among the layers, which only its Lua
    /// twin measures.
    pub fn has_custom(&self) -> bool {
        self.layers
            .iter()
            .any(|layer| layer.shape.is_custom() || layer.morph_to.is_custom())
    }

    /// Fits, at `scale`, the outlines `area` is hit by that have no twin
    /// yet, so a press finds them before anything is drawn.
    pub fn fit_for(
        scene: &Scene,
        layout: &Layout,
        area: NodeHandle,
        scale: f64,
        text: &mut morf_text::TextSystem,
    ) -> Result<(), RenderError> {
        let Some(shape) = hit_shape(scene, area) else {
            return Ok(());
        };
        let field = match scene.element(shape)? {
            Element::Sdf => Some(shape),
            _ => enclosing_field(scene, shape)?,
        };
        if !field.is_some_and(|field| holds_outline(scene, field)) {
            return Ok(());
        }
        for layer in Self::of(scene, layout, area)?
            .iter()
            .flat_map(|twin| &twin.layers)
        {
            if is_fitted(layer) && fitted_twin(layer).is_none() {
                DRAWINGS.with_borrow_mut(|drawings| fitted_outline(layer, scale, text, drawings));
            }
        }
        Ok(())
    }

    /// Whether the field covers a point of the surface: `custom` measures a
    /// registered shape, which is its box when it answers `None`.
    pub fn covers(
        &self,
        x: f64,
        y: f64,
        custom: &mut dyn FnMut(CustomCall) -> Option<f32>,
    ) -> bool {
        let Some((x, y)) = self.transform.inverse_point(x, y) else {
            return false;
        };
        let prepared = prepare(&self.layers);
        self.distance(&prepared, [x as f32, y as f32], custom) <= 0.0
    }

    /// Which logical pixels of `window` (`[x, y, width, height]` on the
    /// surface) the field covers, row by row: a pixel is in when any of
    /// `samples` by `samples` points spread over it is. A registered shape
    /// counts as its box.
    pub fn mask(&self, window: [i32; 4], samples: u32) -> Vec<bool> {
        let [left, top] = [window[0], window[1]].map(f64::from);
        let [width, height] = [window[2], window[3]].map(|value| value.max(0) as usize);
        let mut mask = vec![false; width * height];
        let Some(inverse) = self.transform.inverse() else {
            return mask;
        };
        let samples = samples.max(1) as usize;
        let prepared = prepare(&self.layers);
        // A sample far from the edge vouches for its neighbours that near;
        // on a grid, whose cells are measured at their centres, for those a
        // cell less near.
        let leaps = self.plain_inverse().is_some();
        let grid = self.edge.grid();
        let step = 1.0 / samples as f64;
        // What the last row of samples covered, and the row of cells it
        // was in: the next one in the same cells covers the same.
        let mut covered = vec![false; width];
        let mut cells = None;
        for row in 0..height * samples {
            let y = top + (row as f64 + 0.5) * step;
            let line = (row / samples) * width;
            let start = inverse.point(left + 0.5 * step, y);
            let cell = self
                .edge
                .snap([start.0 as f32, start.1 as f32], self.origin)[1];
            if !(leaps && grid > 0.0 && cells == Some(cell)) {
                cells = Some(cell);
                covered.fill(false);
                let mut column = 0;
                while column < width * samples {
                    let x = left + (column as f64 + 0.5) * step;
                    let (px, py) = inverse.point(x, y);
                    let distance = self.distance(&prepared, [px as f32, py as f32], &mut |_| None);
                    let reach = if leaps {
                        let near = (distance.abs() - grid).max(0.0);
                        ((near * samples as f32 * 0.5).floor() as usize).max(1)
                    } else {
                        1
                    };
                    let end = (column + reach).min(width * samples);
                    if distance <= 0.0 {
                        covered[column / samples..=(end - 1) / samples].fill(true);
                    }
                    column = end;
                }
            }
            for (inside, covered) in mask[line..line + width].iter_mut().zip(&covered) {
                *inside |= covered;
            }
        }
        mask
    }

    /// How far a point of the surface moves into the field, when that is all
    /// it does: then distances are kept, and one answers for those near it.
    fn plain_inverse(&self) -> Option<[f64; 2]> {
        let [a, b, c, d, x, y] = self.transform.inverse()?.matrix;
        let plain = (a, b, c, d) == (1.0, 0.0, 0.0, 1.0)
            && self.layers.iter().all(|layer| layer.modifiers.is_empty());
        plain.then_some([x, y])
    }

    fn distance(
        &self,
        prepared: &[Prepared<'_>],
        point: [f32; 2],
        custom: &mut dyn FnMut(CustomCall) -> Option<f32>,
    ) -> f32 {
        let point = self.edge.snap(point, self.origin);
        compose_by(prepared, point, Take::All, &mut |index, prepared, local| {
            let value = layer_value(prepared, local, &mut |prepared, shape, local| match shape {
                Shape::Custom(id) => custom(CustomCall {
                    id,
                    params: prepared.layer.custom,
                    half: prepared.half,
                    point: local,
                })
                .unwrap_or_else(|| shape_distance(prepared, shape, local)),
                _ => shape_distance(prepared, shape, local),
            });
            match self.bands[index] {
                Some((offset, half)) => (value - offset).abs() - half,
                None => value,
            }
        })
    }
}

/// The field a layer is composed in: the nearest field above it.
fn enclosing_field(scene: &Scene, node: NodeHandle) -> Result<Option<NodeHandle>, RenderError> {
    let mut current = scene.parent(node)?;
    while let Some(parent) = current {
        if scene.element(parent)? == Element::Sdf {
            return Ok(Some(parent));
        }
        current = scene.parent(parent)?;
    }
    Ok(None)
}

/// Whether a layer of the field `node` is a run of text or a drawing.
fn holds_outline(scene: &Scene, node: NodeHandle) -> bool {
    scene.children(node).is_ok_and(|children| {
        children.iter().any(|&child| match scene.element(child) {
            Ok(Element::SdfShape) => ["text", "source"].iter().any(|name| {
                scene
                    .string_value(child, name)
                    .is_ok_and(|value| !value.is_empty())
            }),
            Ok(Element::Sdf) | Err(_) => false,
            Ok(_) => holds_outline(scene, child),
        })
    })
}

/// Whether a node and every node above it are shown.
fn shown(scene: &Scene, node: NodeHandle) -> Result<bool, RenderError> {
    let mut current = Some(node);
    while let Some(link) = current {
        if !scene.bool_value(link, "visible")? || scene.is_exiting(link) {
            return Ok(false);
        }
        current = scene.parent(link)?;
    }
    Ok(true)
}

/// The field's own fill and outline, which a layer naming none is drawn
/// with.
struct Outline {
    width: f32,
    seen: bool,
    alignment: BorderAlignment,
    filled: bool,
}

impl Outline {
    fn of(scene: &Scene, field: NodeHandle) -> Result<Self, RenderError> {
        Ok(Self {
            width: scene.number(field, "stroke_width")?.max(0.0) as f32,
            seen: scene.color_value(field, "stroke_color")?.alpha > 0.0,
            alignment: stroke_alignment(scene.string_value(field, "stroke_alignment")?)?,
            filled: scene_gradient(scene, field)?.is_some(),
        })
    }

    /// Whether a layer paints an outline and no fill.
    fn only(&self, layer: &SdfLayer) -> bool {
        let width = self.width_of(layer);
        let seen = layer.stroke_color.alpha > 0.0 || self.seen;
        layer.color.alpha <= 0.0 && !self.filled && width > 0.0 && seen
    }

    fn width_of(&self, layer: &SdfLayer) -> f32 {
        if layer.stroke_width >= 0.0 {
            layer.stroke_width
        } else {
            self.width
        }
    }

    /// The band a layer's outline paints: its offset from the edge and half
    /// its width.
    fn band(&self, layer: &SdfLayer) -> (f32, f32) {
        let half = self.width_of(layer) / 2.0;
        let offset = match self.alignment {
            BorderAlignment::Inside => -half,
            BorderAlignment::Centred => 0.0,
            BorderAlignment::Outside => half,
        };
        (offset, half)
    }
}
