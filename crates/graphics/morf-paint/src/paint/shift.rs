//! Tracked-target snapshots and pure-translation `(dx, dy)` command/layer shifting.

use morf_layout::{Geometry, Layout, Transform2D, node_transform};
use morf_scene::{NodeHandle, Scene};

use crate::commands::{AlphaMask, DrawCommand, DrawList, Layer};

/// Snapshot of a tracked node's resolved layout geometry and surface transform.
#[derive(Clone, Copy, Debug, PartialEq)]
pub(super) struct TrackedTarget {
    pub(super) target: NodeHandle,
    pub(super) geometry: Option<Geometry>,
    pub(super) transform: Option<Transform2D>,
}

/// Captures the visibility, geometry, and composed surface transform of `target`.
pub(super) fn tracked_state(scene: &Scene, layout: &Layout, target: NodeHandle) -> TrackedTarget {
    let geometry = layout.geometry(target);
    let mut transform = Transform2D::IDENTITY;
    let mut visible = true;
    let mut current = Some(target);
    while let Some(node) = current {
        if !scene.bool_value(node, "visible").unwrap_or(false) {
            visible = false;
            break;
        }
        let Some(geom) = layout.geometry(node) else {
            visible = false;
            break;
        };
        let Ok(own) = node_transform(scene, node, geom) else {
            visible = false;
            break;
        };
        transform = own.then(transform);
        current = scene.parent(node).ok().flatten();
    }
    TrackedTarget {
        target,
        geometry,
        transform: visible.then_some(transform),
    }
}

/// Reports whether every tracked dependency still matches its recorded snapshot.
pub(super) fn tracked_matches(scene: &Scene, layout: &Layout, deps: &[TrackedTarget]) -> bool {
    deps.iter()
        .all(|dep| tracked_state(scene, layout, dep.target) == *dep)
}

/// Pushes `dep` into `out` if no entry for `dep.target` is present in `out[start..]`.
pub(super) fn push_unique_dep(out: &mut Vec<TrackedTarget>, start: usize, dep: TrackedTarget) {
    if !out[start..]
        .iter()
        .any(|existing| existing.target == dep.target)
    {
        out.push(dep);
    }
}

/// Reports whether `transform` has an identity linear part (pure translation).
pub(super) fn is_pure_translation(transform: Transform2D) -> bool {
    let [a, b, c, d, _, _] = transform.matrix;
    a == 1.0 && b == 0.0 && c == 0.0 && d == 1.0
}

fn command_transform(command: &DrawCommand) -> Transform2D {
    match command {
        DrawCommand::Quad { transform, .. }
        | DrawCommand::Text { transform, .. }
        | DrawCommand::Texture { transform, .. }
        | DrawCommand::Path { transform, .. }
        | DrawCommand::Field { transform, .. }
        | DrawCommand::Backdrop { transform, .. }
        | DrawCommand::Terminal { transform, .. } => *transform,
    }
}

/// Checks whether a rect `inner` can shift by `(dx, dy)` inside `enclosing` without clipping changes.
/// Returns `Some((touched_x, touched_y))` when shift-safe.
fn check_rect_shift(
    inner: Geometry,
    enclosing: Geometry,
    dx: f64,
    dy: f64,
) -> Option<(bool, bool)> {
    let mut touched_x = false;
    let mut touched_y = false;
    if dx != 0.0 {
        let right = inner.x + inner.width;
        let enc_right = enclosing.x + enclosing.width;
        if inner.x <= enclosing.x || right >= enc_right {
            return None;
        }
        let shifted_x = inner.x + dx;
        let shifted_right = right + dx;
        if shifted_x < enclosing.x || shifted_right > enc_right {
            return None;
        }
        touched_x = shifted_x <= enclosing.x || shifted_right >= enc_right;
    }
    if dy != 0.0 {
        let bottom = inner.y + inner.height;
        let enc_bottom = enclosing.y + enclosing.height;
        if inner.y <= enclosing.y || bottom >= enc_bottom {
            return None;
        }
        let shifted_y = inner.y + dy;
        let shifted_bottom = bottom + dy;
        if shifted_y < enclosing.y || shifted_bottom > enc_bottom {
            return None;
        }
        touched_y = shifted_y <= enclosing.y || shifted_bottom >= enc_bottom;
    }
    Some((touched_x, touched_y))
}

/// Validates that `source_commands` and `source_layers` can be shifted in place by `(dx, dy)`.
/// Returns `Some((touched_x, touched_y))` when shift-safe.
pub(super) fn can_shift_span(
    source_commands: &[DrawCommand],
    source_layers: &[Layer],
    around_clip: Option<Geometry>,
    dx: f64,
    dy: f64,
) -> Option<(bool, bool)> {
    let mut touched_x = false;
    let mut touched_y = false;
    for command in source_commands {
        if !is_pure_translation(command_transform(command)) {
            return None;
        }
        if let (Some(enclosing), Some(clip)) = (around_clip, command.clip())
            && clip != enclosing
        {
            let (tx, ty) = check_rect_shift(clip, enclosing, dx, dy)?;
            touched_x |= tx;
            touched_y |= ty;
        }
    }
    for layer in source_layers {
        if let Some(mask) = layer.mask
            && !is_pure_translation(mask.transform)
        {
            return None;
        }
        if let Some(enclosing) = around_clip {
            if layer.bounds.width <= 0.0 || layer.bounds.height <= 0.0 {
                return None;
            }
            let (tx, ty) = check_rect_shift(layer.bounds, enclosing, dx, dy)?;
            touched_x |= tx;
            touched_y |= ty;
        }
    }
    Some((touched_x, touched_y))
}

/// Translates `command` in place by `(dx, dy)`, preserving `around_clip` when inherited.
pub(super) fn shift_command(
    command: &mut DrawCommand,
    around_clip: Option<Geometry>,
    dx: f64,
    dy: f64,
) {
    let shift_clip = |clip: &mut Option<Geometry>| {
        if let Some(rect) = clip
            && around_clip != Some(*rect)
        {
            rect.x += dx;
            rect.y += dy;
        }
    };
    match command {
        DrawCommand::Quad { bounds, clip, .. }
        | DrawCommand::Text { bounds, clip, .. }
        | DrawCommand::Texture { bounds, clip, .. }
        | DrawCommand::Path { bounds, clip, .. }
        | DrawCommand::Backdrop { bounds, clip, .. }
        | DrawCommand::Terminal { bounds, clip, .. } => {
            bounds.x += dx;
            bounds.y += dy;
            shift_clip(clip);
        }
        DrawCommand::Field {
            bounds,
            clip,
            layers,
            ..
        } => {
            bounds.x += dx;
            bounds.y += dy;
            shift_clip(clip);
            for layer in layers {
                layer.bounds.x += dx;
                layer.bounds.y += dy;
            }
        }
    }
}

/// Translates `layer`'s bounds and mask bounds in place by `(dx, dy)`.
pub(super) fn shift_layer(layer: &mut Layer, dx: f64, dy: f64) {
    layer.bounds.x += dx;
    layer.bounds.y += dy;
    if let Some(mask) = &mut layer.mask {
        mask.bounds.x += dx;
        mask.bounds.y += dy;
    }
}

/// Reports whether every layer in `source_layers` references only commands and layers inside its span.
pub(super) fn layers_self_contained(
    source_layers: &[Layer],
    command_range: &std::ops::Range<usize>,
    layer_range: &std::ops::Range<usize>,
) -> bool {
    source_layers.iter().all(|layer| {
        layer.commands.start >= command_range.start
            && layer.commands.end <= command_range.end
            && layer
                .alpha_mask
                .is_none_or(|mask| layer_range.contains(&mask.layer))
            && layer
                .mask_for
                .is_none_or(|index| layer_range.contains(&index))
    })
}

/// Appends cloned layers with remapped command/layer indices and optional `(dx, dy)` translation.
pub(super) fn append_remapped_layers(
    source_layers: &[Layer],
    layer_range: &std::ops::Range<usize>,
    (from_command, to_command): (usize, usize),
    (from_layer, to_layer): (usize, usize),
    parent_layer: Option<usize>,
    out: &mut Vec<Layer>,
    shift: Option<(f64, f64)>,
) {
    let moved = |index: usize| index - from_layer + to_layer;
    for source in source_layers {
        let mut copied = source.clone();
        copied.commands = source.commands.start - from_command + to_command
            ..source.commands.end - from_command + to_command;
        copied.parent = match source.parent {
            Some(parent) if layer_range.contains(&parent) => Some(moved(parent)),
            _ => parent_layer,
        };
        copied.alpha_mask = source.alpha_mask.map(|mask| AlphaMask {
            layer: moved(mask.layer),
            ..mask
        });
        copied.mask_for = source.mask_for.map(moved);
        if let Some((dx, dy)) = shift {
            shift_layer(&mut copied, dx, dy);
        }
        out.push(copied);
    }
}

/// Copies a span from `previous` into `list`, shifting commands and layers by `(dx, dy)`.
#[allow(clippy::too_many_arguments)]
pub(super) fn copy_shifted(
    previous: &DrawList,
    list: &mut DrawList,
    (commands, layers): (usize, usize),
    (command_len, layer_len): (usize, usize),
    layer: Option<usize>,
    around_clip: Option<Geometry>,
    dx: f64,
    dy: f64,
) -> Option<(bool, bool)> {
    let command_range = commands..commands + command_len;
    let layer_range = layers..layers + layer_len;
    let source_commands = previous.commands.get(command_range.clone())?;
    let source_layers = previous.layers.get(layer_range.clone())?;
    if !layers_self_contained(source_layers, &command_range, &layer_range) {
        return None;
    }
    let touched = can_shift_span(source_commands, source_layers, around_clip, dx, dy)?;
    let (to_command, to_layer) = (list.commands.len(), list.layers.len());
    list.commands.reserve(source_commands.len());
    for source in source_commands {
        let mut copied = source.clone();
        shift_command(&mut copied, around_clip, dx, dy);
        list.commands.push(copied);
    }
    append_remapped_layers(
        source_layers,
        &layer_range,
        (commands, to_command),
        (layers, to_layer),
        layer,
        &mut list.layers,
        Some((dx, dy)),
    );
    Some(touched)
}
