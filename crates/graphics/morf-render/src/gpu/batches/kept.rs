//! The fields a frame gathered, kept for the next.
//!
//! Unchanged copied runs and translation-only deltas reuse last frame's
//! instances, layers, materials, tiles, and outlines with relocated indices
//! and patched physical offsets.

use morf_scene::{FastMap, NodeHandle};
use morf_text::TextSystem;

use super::FieldBatch;
use crate::gpu::glyph_batch::font_count;
use crate::{Copies, DrawCommand, RunCursor, SdfLayer};

/// What one frame's fields were gathered as, and what from.
#[derive(Default)]
pub(crate) struct KeptFields {
    frame: Option<u64>,
    scale_120: u32,
    fonts: usize,
    batch: FieldBatch,
    commands: Vec<Option<DrawCommand>>,
    by_node: FastMap<(NodeHandle, u32), usize>,
}

/// Reads the kept fields of the commands a list copied or translated.
pub(crate) struct FieldCopier<'a> {
    kept: &'a FieldBatch,
    commands: &'a [Option<DrawCommand>],
    by_node: &'a FastMap<(NodeHandle, u32), usize>,
    cursor: RunCursor<'a>,
    scale: f64,
    seen: FastMap<NodeHandle, u32>,
}

#[derive(Clone, Copy)]
struct InstancePatch {
    bounds_xy: [f32; 2],
    transform_offset_xy: [f32; 2],
    area: Option<[f32; 4]>,
}

impl KeptFields {
    /// Returns a copier for `copies` when scale, frame, and fonts still match.
    pub(crate) fn copier<'a>(
        &'a mut self,
        copies: Copies<'a>,
        scale_120: u32,
        text: &mut TextSystem,
    ) -> Option<FieldCopier<'a>> {
        let usable = self.frame.is_some()
            && self.frame == copies.from
            && self.scale_120 == scale_120
            && self.fonts == font_count(text)
            && self.batch.starts.len() == self.batch.indices.len() + 1;
        self.frame = None;
        usable.then(|| FieldCopier {
            kept: &self.batch,
            commands: &self.commands,
            by_node: &self.by_node,
            cursor: RunCursor::new(copies.runs),
            scale: scale_120.max(1) as f64 / 120.0,
            seen: FastMap::default(),
        })
    }

    /// Keeps what `frame` gathered, unless the fonts changed while it did.
    pub(crate) fn keep(
        &mut self,
        batch: FieldBatch,
        commands: &[DrawCommand],
        frame: Option<u64>,
        scale_120: u32,
        fonts: (usize, usize),
    ) {
        self.frame = frame.filter(|_| fonts.0 == fonts.1);
        self.scale_120 = scale_120;
        self.fonts = fonts.1;
        self.batch = batch;
        self.commands.clear();
        self.by_node.clear();
        if self.frame.is_some() {
            self.commands.reserve(commands.len());
            let mut counts: FastMap<NodeHandle, u32> = FastMap::default();
            for (index, command) in commands.iter().enumerate() {
                if matches!(
                    command,
                    DrawCommand::Quad { .. } | DrawCommand::Field { .. }
                ) {
                    let count = counts.entry(command.node()).or_insert(0);
                    let occurrence = *count;
                    *count += 1;
                    self.by_node.insert((command.node(), occurrence), index);
                    self.commands.push(Some(command.clone()));
                } else {
                    self.commands.push(None);
                }
            }
        }
    }
}

impl FieldCopier<'_> {
    /// Appends last frame's gathered data for `command` if copied or translation-only shifted.
    pub(super) fn copy(
        &mut self,
        index: usize,
        command: &DrawCommand,
        batch: &mut FieldBatch,
    ) -> bool {
        let occurrence = if matches!(
            command,
            DrawCommand::Quad { .. } | DrawCommand::Field { .. }
        ) {
            let count = self.seen.entry(command.node()).or_insert(0);
            let occ = *count;
            *count += 1;
            Some(occ)
        } else {
            None
        };
        if let Some(source) = self.cursor.source(index) {
            return self.copy_from(index, source, None, batch);
        }
        let Some(occ) = occurrence else {
            return false;
        };
        let Some(&source) = self.by_node.get(&(command.node(), occ)) else {
            return false;
        };
        let Some(Some(previous)) = self.commands.get(source) else {
            return false;
        };
        let Some(patch) = translation_patch(previous, command, self.scale) else {
            return false;
        };
        self.copy_from(index, source, Some(patch), batch)
    }

    fn copy_from(
        &self,
        index: usize,
        source: usize,
        patch: Option<InstancePatch>,
        batch: &mut FieldBatch,
    ) -> bool {
        let kept = self.kept;
        let (Some(from), Some(until)) = (kept.starts.get(source), kept.starts.get(source + 1))
        else {
            return false;
        };
        let [layers, materials, outlines] = *from;
        let to = [
            batch.layers.len(),
            batch.materials.len(),
            batch.outlines.len(),
        ];
        let moved = |at: f32, from: usize, to: usize| (at as usize - from + to) as f32;
        batch
            .layers
            .extend(kept.layers[layers..until[0]].iter().map(|layer| {
                let mut layer = *layer;
                if layer.extra[3] > 0.0 {
                    layer.params[0] = moved(layer.params[0], outlines, to[2]);
                }
                layer
            }));
        batch
            .materials
            .extend(kept.materials[materials..until[1]].iter().map(|material| {
                let mut material = *material;
                if material.trace[1] > 0.0 {
                    material.trace[0] = moved(material.trace[0], outlines, to[2]);
                }
                material
            }));
        batch
            .outlines
            .extend_from_slice(&kept.outlines[outlines..until[2]]);
        if let Some(range) = kept.indices[source].clone() {
            let start = batch.instances.len() as u32;
            let (from, until) = (range.start as usize, range.end as usize);
            let single = until - from == 1;
            batch
                .instances
                .extend(kept.instances[from..until].iter().map(|instance| {
                    let mut instance = *instance;
                    instance.style[2] = moved(instance.style[2], layers, to[0]);
                    instance.transform_offset[2] =
                        moved(instance.transform_offset[2], materials, to[1]);
                    if let Some(patch) = patch {
                        instance.bounds[0] = patch.bounds_xy[0];
                        instance.bounds[1] = patch.bounds_xy[1];
                        instance.transform_offset[0] = patch.transform_offset_xy[0];
                        instance.transform_offset[1] = patch.transform_offset_xy[1];
                        if single && let Some(area) = patch.area {
                            instance.area = area;
                        }
                    }
                    instance
                }));
            batch.shaders.extend_from_slice(&kept.shaders[from..until]);
            batch.indices[index] = Some(start..batch.instances.len() as u32);
        }
        true
    }
}

fn translation_patch(
    previous: &DrawCommand,
    current: &DrawCommand,
    scale: f64,
) -> Option<InstancePatch> {
    match (previous, current) {
        (
            DrawCommand::Quad {
                bounds: prev_bounds,
                transform: prev_transform,
                color: prev_color,
                color_overlay: prev_overlay,
                gradient: prev_gradient,
                radii: prev_radii,
                border_width: prev_bw,
                antialiasing: prev_aa,
                border_pixel_aligned: prev_bpa,
                border_color: prev_bc,
                blur: prev_blur,
                shadow_color: prev_sc,
                shadow_blur: prev_sb,
                shadow_spread: prev_ss,
                shadow_offset_x: prev_sx,
                shadow_offset_y: prev_sy,
                shadow_inner: prev_si,
                shader: prev_shader,
                ..
            },
            DrawCommand::Quad {
                bounds,
                transform,
                color,
                color_overlay,
                gradient,
                radii,
                border_width,
                antialiasing,
                border_pixel_aligned,
                border_color,
                blur,
                shadow_color,
                shadow_blur,
                shadow_spread,
                shadow_offset_x,
                shadow_offset_y,
                shadow_inner,
                shader,
                ..
            },
        ) => {
            if prev_bounds.width != bounds.width
                || prev_bounds.height != bounds.height
                || prev_transform.matrix[0..4] != transform.matrix[0..4]
                || prev_color != color
                || prev_overlay != color_overlay
                || prev_gradient != gradient
                || prev_radii != radii
                || prev_bw != border_width
                || prev_aa != antialiasing
                || prev_bpa != border_pixel_aligned
                || prev_bc != border_color
                || prev_blur != blur
                || prev_sc != shadow_color
                || prev_sb != shadow_blur
                || prev_ss != shadow_spread
                || prev_sx != shadow_offset_x
                || prev_sy != shadow_offset_y
                || prev_si != shadow_inner
                || prev_shader != shader
            {
                return None;
            }
            let bounds_moved = prev_bounds.x != bounds.x || prev_bounds.y != bounds.y;
            let area = if bounds_moved {
                let has_outer_effects = *blur != 0.0
                    || (!*shadow_inner
                        && (*shadow_blur != 0.0
                            || *shadow_spread != 0.0
                            || *shadow_offset_x != 0.0
                            || *shadow_offset_y != 0.0));
                if has_outer_effects {
                    if shader.as_ref().is_some_and(|s| s.owns_coverage) {
                        None
                    } else {
                        let b = blur.max(0.0);
                        let s = if *shadow_inner {
                            0.0
                        } else {
                            (shadow_blur.max(0.0) + shadow_spread.max(0.0)).max(0.0)
                        };
                        let sx = if *shadow_inner { 0.0 } else { *shadow_offset_x };
                        let sy = if *shadow_inner { 0.0 } else { *shadow_offset_y };
                        let left = b.max(s - sx);
                        let right = b.max(s + sx);
                        let top = b.max(s - sy);
                        let bottom = b.max(s + sy);
                        let ex = bounds.x - left;
                        let ey = bounds.y - top;
                        let ew = bounds.width + left + right;
                        let eh = bounds.height + top + bottom;
                        Some([
                            ((ex - bounds.x) * scale) as f32,
                            ((ey - bounds.y) * scale) as f32,
                            ((ex + ew - bounds.x) * scale) as f32,
                            ((ey + eh - bounds.y) * scale) as f32,
                        ])
                    }
                } else {
                    None
                }
            } else {
                None
            };
            Some(InstancePatch {
                bounds_xy: [(bounds.x * scale) as f32, (bounds.y * scale) as f32],
                transform_offset_xy: [
                    (transform.matrix[4] * scale) as f32,
                    (transform.matrix[5] * scale) as f32,
                ],
                area,
            })
        }
        (
            DrawCommand::Field {
                bounds: prev_bounds,
                transform: prev_transform,
                fill_color: prev_fill,
                stroke_color: prev_stroke,
                stroke_width: prev_sw,
                stroke_alignment: prev_sa,
                softness: prev_soft,
                edge: prev_edge,
                gradient: prev_gradient,
                color_overlay: prev_overlay,
                shadow_color: prev_sc,
                shadow_blur: prev_sb,
                shadow_spread: prev_ss,
                shadow_offset_x: prev_sx,
                shadow_offset_y: prev_sy,
                shadow_inner: prev_si,
                shader: prev_shader,
                layers: prev_layers,
                look: prev_look,
                ..
            },
            DrawCommand::Field {
                bounds,
                transform,
                fill_color,
                stroke_color,
                stroke_width,
                stroke_alignment,
                softness,
                edge,
                gradient,
                color_overlay,
                shadow_color,
                shadow_blur,
                shadow_spread,
                shadow_offset_x,
                shadow_offset_y,
                shadow_inner,
                shader,
                layers,
                look,
                ..
            },
        ) => {
            if prev_bounds.width != bounds.width
                || prev_bounds.height != bounds.height
                || prev_transform.matrix[0..4] != transform.matrix[0..4]
                || prev_fill != fill_color
                || prev_stroke != stroke_color
                || prev_sw != stroke_width
                || prev_sa != stroke_alignment
                || prev_soft != softness
                || prev_edge != edge
                || prev_gradient != gradient
                || prev_overlay != color_overlay
                || prev_sc != shadow_color
                || prev_sb != shadow_blur
                || prev_ss != shadow_spread
                || prev_sx != shadow_offset_x
                || prev_sy != shadow_offset_y
                || prev_si != shadow_inner
                || prev_shader != shader
                || prev_look != look
                || prev_layers.len() != layers.len()
            {
                return None;
            }
            if prev_bounds.x == bounds.x && prev_bounds.y == bounds.y {
                if prev_layers != layers {
                    return None;
                }
            } else {
                let same_layers = prev_layers.iter().zip(layers).all(|(prev_l, next_l)| {
                    same_layer_shifted(prev_l, *prev_bounds, next_l, *bounds)
                });
                if !same_layers {
                    return None;
                }
            }
            Some(InstancePatch {
                bounds_xy: [(bounds.x * scale) as f32, (bounds.y * scale) as f32],
                transform_offset_xy: [
                    (transform.matrix[4] * scale) as f32,
                    (transform.matrix[5] * scale) as f32,
                ],
                area: None,
            })
        }
        _ => None,
    }
}

fn same_layer_shifted(
    prev: &SdfLayer,
    prev_bounds: morf_layout::Geometry,
    next: &SdfLayer,
    next_bounds: morf_layout::Geometry,
) -> bool {
    // Every field named: a new one does not compile until it is compared.
    let SdfLayer {
        bounds,
        color,
        shape,
        morph_to,
        morph,
        operation,
        blend,
        opacity,
        rotation,
        matrix,
        blend_group,
        profile,
        blend_steps,
        corners,
        modifiers,
        scanlines,
        stroke_color,
        stroke_width,
        radii,
        points,
        inner_radius,
        thickness,
        angle,
        custom,
        glyph,
        glyph_morph_to,
        svg_source,
        svg_source_morph_to,
        font_family,
        font_family_morph_to,
        run,
        fit_canvas,
    } = prev;
    bounds.width == next.bounds.width
        && bounds.height == next.bounds.height
        && (bounds.x - prev_bounds.x) == (next.bounds.x - next_bounds.x)
        && (bounds.y - prev_bounds.y) == (next.bounds.y - next_bounds.y)
        && *color == next.color
        && *shape == next.shape
        && *morph_to == next.morph_to
        && *morph == next.morph
        && *operation == next.operation
        && *blend == next.blend
        && *opacity == next.opacity
        && *rotation == next.rotation
        && *matrix == next.matrix
        && *blend_group == next.blend_group
        && *profile == next.profile
        && *blend_steps == next.blend_steps
        && *corners == next.corners
        && *modifiers == next.modifiers
        && *scanlines == next.scanlines
        && *stroke_color == next.stroke_color
        && *stroke_width == next.stroke_width
        && *radii == next.radii
        && *points == next.points
        && *inner_radius == next.inner_radius
        && *thickness == next.thickness
        && *angle == next.angle
        && *custom == next.custom
        && *glyph == next.glyph
        && *glyph_morph_to == next.glyph_morph_to
        && *svg_source == next.svg_source
        && *svg_source_morph_to == next.svg_source_morph_to
        && *font_family == next.font_family
        && *font_family_morph_to == next.font_family_morph_to
        && *run == next.run
        && *fit_canvas == next.fit_canvas
}
