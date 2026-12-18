//! Offscreen layer creation, rounded-clip elision, and bounds finalization.

use morf_layout::{Geometry, Layout, Transform2D};
use morf_scene::{Color, Element, NodeHandle, Scene};

use super::properties::{MaskSource, gradient_mask, plain_layer};
use super::{PaintContext, Reuse, append_node};
use crate::commands::*;
use crate::effects::*;
use crate::sdf::RenderError;

const CONTAINMENT_EPSILON: f64 = 1e-6;

/// Evaluates the signed distance from `point` to a rounded rectangle in local coordinates.
pub(super) fn sd_rounded_box(point: (f64, f64), bounds: Geometry, radii: [f64; 4]) -> f64 {
    let half_w = bounds.width * 0.5;
    let half_h = bounds.height * 0.5;
    let px = point.0 - (bounds.x + half_w);
    let py = point.1 - (bounds.y + half_h);
    let r = if px >= 0.0 {
        if py >= 0.0 { radii[2] } else { radii[1] }
    } else if py >= 0.0 {
        radii[3]
    } else {
        radii[0]
    };
    let r = r.clamp(0.0, half_w.min(half_h).max(0.0));
    let qx = px.abs() - half_w + r;
    let qy = py.abs() - half_h + r;
    qx.max(0.0).hypot(qy.max(0.0)) + qx.max(qy).min(0.0) - r
}

fn rect_contained_in_rounded_box(
    rect: Geometry,
    mask_bounds: Geometry,
    mask_transform: Transform2D,
    radii: [f64; 4],
) -> bool {
    if rect.width <= 0.0 || rect.height <= 0.0 {
        return true;
    }
    let corners = [
        (rect.x, rect.y),
        (rect.x + rect.width, rect.y),
        (rect.x, rect.y + rect.height),
        (rect.x + rect.width, rect.y + rect.height),
    ];
    for (cx, cy) in corners {
        let Some(local) = mask_transform.inverse_point(cx, cy) else {
            return false;
        };
        if sd_rounded_box(local, mask_bounds, radii) > CONTAINMENT_EPSILON {
            return false;
        }
    }
    true
}

fn rounded_quad_contained(
    child_bounds: Geometry,
    child_radii: [f64; 4],
    mask_bounds: Geometry,
    mask_radii: [f64; 4],
) -> bool {
    if child_bounds.width <= 0.0 || child_bounds.height <= 0.0 {
        return true;
    }
    let max_r = (child_bounds.width * 0.5)
        .min(child_bounds.height * 0.5)
        .max(0.0);
    let r = child_radii.map(|v| v.clamp(0.0, max_r));
    let checks = [
        ((child_bounds.x + r[0], child_bounds.y + r[0]), r[0]),
        (
            (
                child_bounds.x + child_bounds.width - r[1],
                child_bounds.y + r[1],
            ),
            r[1],
        ),
        (
            (
                child_bounds.x + child_bounds.width - r[2],
                child_bounds.y + child_bounds.height - r[2],
            ),
            r[2],
        ),
        (
            (
                child_bounds.x + r[3],
                child_bounds.y + child_bounds.height - r[3],
            ),
            r[3],
        ),
    ];
    checks.into_iter().all(|(center, radius)| {
        sd_rounded_box(center, mask_bounds, mask_radii) + radius <= CONTAINMENT_EPSILON
    })
}

fn command_contained_in_rounded_clip(
    owner: NodeHandle,
    command: &DrawCommand,
    mask_bounds: Geometry,
    mask_transform: Transform2D,
    mask_radii: [f64; 4],
) -> bool {
    if command.draws_nothing() {
        return true;
    }
    match command {
        DrawCommand::Quad {
            bounds,
            transform,
            radii,
            blur,
            shadow_color,
            shadow_inner,
            ..
        } if *transform == mask_transform
            && *blur <= 0.0
            && (shadow_color.alpha <= 0.0 || *shadow_inner) =>
        {
            if *bounds == mask_bounds
                && radii
                    .iter()
                    .zip(mask_radii)
                    .all(|(child_r, parent_r)| *child_r >= parent_r)
            {
                return true;
            }
            if rounded_quad_contained(*bounds, *radii, mask_bounds, mask_radii) {
                return true;
            }
            rect_contained_in_rounded_box(command.bounds(), mask_bounds, mask_transform, mask_radii)
        }
        DrawCommand::Backdrop {
            node,
            bounds,
            transform,
            radii,
            ..
        } if *node == owner
            && *bounds == mask_bounds
            && *transform == mask_transform
            && *radii == mask_radii =>
        {
            true
        }
        _ => {
            rect_contained_in_rounded_box(command.bounds(), mask_bounds, mask_transform, mask_radii)
        }
    }
}

/// Reports whether a deferred rounded-clip layer can be omitted without changing output.
pub(super) fn can_elide_rounded_clip(
    owner: NodeHandle,
    commands: &[DrawCommand],
    child_layers: &[Layer],
    content_layer_offset: Option<usize>,
    bounds: Geometry,
    transform: Transform2D,
    radii: [f64; 4],
) -> bool {
    for command in commands {
        if !command_contained_in_rounded_clip(owner, command, bounds, transform, radii) {
            return false;
        }
    }
    for (offset, child_layer) in child_layers.iter().enumerate() {
        if content_layer_offset == Some(offset) || child_layer.mask_for.is_some() {
            continue;
        }
        if !rect_contained_in_rounded_box(child_layer.bounds, bounds, transform, radii) {
            return false;
        }
    }
    true
}

/// Inserts a deferred rounded-clip layer at `layer_start` and updates descendant layer links.
pub(super) fn materialize_rounded_clip_layer(
    list: &mut DrawList,
    node: NodeHandle,
    command_start: usize,
    layer_start: usize,
    inherited_layer: Option<usize>,
    opacity: f32,
    mask: LayerMask,
) -> usize {
    list.layers.insert(
        layer_start,
        Layer {
            node,
            shader: None,
            commands: command_start..list.commands.len(),
            parent: inherited_layer,
            opacity,
            blur: 0.0,
            shadow_color: Color::rgba8(0, 0, 0, 0),
            shadow_blur: 0.0,
            shadow_offset: [0.0, 0.0],
            mask: Some(mask),
            bounds: Geometry::default(),
            alpha_mask: None,
            mask_for: None,
        },
    );
    for child_layer in &mut list.layers[layer_start + 1..] {
        child_layer.parent = match child_layer.parent {
            Some(parent) if parent >= layer_start => Some(parent + 1),
            parent if parent == inherited_layer => Some(layer_start),
            parent => parent,
        };
        if let Some(alpha_mask) = &mut child_layer.alpha_mask
            && alpha_mask.layer >= layer_start
        {
            alpha_mask.layer += 1;
        }
        if let Some(mask_for) = &mut child_layer.mask_for
            && *mask_for >= layer_start
        {
            *mask_for += 1;
        }
    }
    layer_start
}

/// Opens the inner content-clip layer for a bordered `ClipRect`, when enabled.
#[allow(clippy::too_many_arguments)]
pub(super) fn start_content_layer(
    scene: &Scene,
    node: NodeHandle,
    element: Element,
    bounds: Geometry,
    transform: Transform2D,
    radii: [f64; 4],
    parent_layer: Option<usize>,
    list: &mut DrawList,
) -> Result<Option<(usize, Geometry)>, RenderError> {
    if element != Element::ClipRect
        || scene.number(node, "border_width")? <= 0.0
        || scene.bool_value(node, "content_under_border")?
    {
        return Ok(None);
    }
    let border = scene.number(node, "border_width")?.max(0.0);
    let inner = Geometry {
        x: bounds.x + border,
        y: bounds.y + border,
        width: (bounds.width - border * 2.0).max(0.0),
        height: (bounds.height - border * 2.0).max(0.0),
    };
    let index = list.layers.len();
    list.layers.push(Layer {
        node,
        commands: list.commands.len()..list.commands.len(),
        parent: parent_layer,
        opacity: 1.0,
        blur: 0.0,
        shadow_color: Color::rgba8(0, 0, 0, 0),
        shadow_blur: 0.0,
        shadow_offset: [0.0, 0.0],
        shader: None,
        mask: Some(LayerMask {
            bounds: inner,
            transform,
            radii: radii.map(|radius| (radius - border).max(0.0)),
        }),
        alpha_mask: None,
        mask_for: None,
        bounds: transform.bounds(inner),
    });
    Ok(Some((index, inner)))
}

/// Finalizes a layer's command span and bounds, clamped to any enclosing clip.
pub(super) fn finalize_layer(
    list: &mut DrawList,
    layer: usize,
    bounds: Geometry,
    transform: Transform2D,
    layer_blur: f64,
    layer_config: LayerConfig,
    enclosing_clip: Option<Geometry>,
) {
    let start = list.layers[layer].commands.start;
    let end = list.commands.len();
    list.layers[layer].commands.end = end;
    let bounds =
        command_union(&list.commands[start..end]).unwrap_or_else(|| transform.bounds(bounds));
    let blurred = expand_geometry(bounds, layer_blur * 2.0);
    let mut layer_bounds = if layer_config.shadow_color.alpha > 0.0 {
        union_geometry(
            blurred,
            offset_geometry(
                expand_geometry(bounds, layer_config.shadow_blur * 2.0),
                layer_config.shadow_offset_x,
                layer_config.shadow_offset_y,
            ),
        )
    } else {
        blurred
    };
    if let Some(enclosing) = enclosing_clip {
        layer_bounds = intersect_geometry(layer_bounds, enclosing);
    }
    list.layers[layer].bounds = layer_bounds;
}

/// Emits and attaches the alpha-mask layer for a masked node.
#[allow(clippy::too_many_arguments)]
pub(super) fn attach_alpha_mask(
    scene: &Scene,
    layout: &Layout,
    node: NodeHandle,
    source: MaskSource,
    own: usize,
    outer_mask_layer: Option<usize>,
    bounds: Geometry,
    transform: Transform2D,
    clip: Option<Geometry>,
    inherited: PaintContext,
    list: &mut DrawList,
    reuse: Option<&mut Reuse<'_>>,
) -> Result<(), RenderError> {
    let host = outer_mask_layer.unwrap_or(own);
    if let Some(outer) = outer_mask_layer {
        list.layers[outer].commands.end = list.commands.len();
        list.layers[outer].bounds = list.layers[own].bounds;
    }
    let invert = scene.bool_value(node, "mask_invert")?;
    let index = list.layers.len();
    list.layers.push(Layer {
        mask_for: Some(host),
        ..plain_layer(
            node,
            list.commands.len(),
            list.layers[host].parent,
            list.layers[host].bounds,
        )
    });
    match source {
        MaskSource::Gradient(gradient) => list
            .commands
            .push(gradient_mask(node, bounds, transform, clip, gradient)),
        MaskSource::Node(mask) => append_node(
            scene,
            layout,
            mask,
            PaintContext {
                transform,
                clip,
                overlay: Color::rgba8(0, 0, 0, 0),
                layer: Some(index),
                in_field: false,
                color: None,
                ..inherited
            },
            list,
            reuse,
        )?,
    }
    list.layers[index].commands.end = list.commands.len();
    list.layers[host].alpha_mask = Some(AlphaMask {
        layer: index,
        invert,
    });
    Ok(())
}
