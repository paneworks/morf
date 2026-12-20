use morf_text::TextSystem;
use morf_vector::svg::SvgOutlines;

use crate::{DrawList, SdfFieldInstance, SdfFieldLayer, SdfFieldMaterial, ShaderBinding};

mod kept;

pub(crate) use kept::{FieldCopier, KeptFields};

/// Everything one frame's fields need, gathered in one walk of the list.
#[derive(Default)]
pub(crate) struct FieldBatch {
    /// The instances each draw command is drawn as — one, or a large field's
    /// tiles — or `None` if the command is not a field.
    pub(crate) indices: Vec<Option<std::ops::Range<u32>>>,
    pub(crate) instances: Vec<SdfFieldInstance>,
    pub(crate) layers: Vec<SdfFieldLayer>,
    pub(crate) materials: Vec<SdfFieldMaterial>,
    /// Outline points for every polygon layer in the frame, end to end. A
    /// layer records where its own run begins and how long it is.
    pub(crate) outlines: Vec<[f32; 2]>,
    /// Parallel to `instances`: which pipeline draws each, which is not
    /// instance data because it selects the pipeline rather than riding in it.
    pub(crate) shaders: Vec<Option<ShaderBinding>>,
    /// Per command, and once past the last: where its layers, materials and
    /// outlines begin.
    pub(crate) starts: Vec<[usize; 3]>,
}

impl FieldBatch {
    fn mark(&mut self) {
        self.starts
            .push([self.layers.len(), self.materials.len(), self.outlines.len()]);
    }
}

/// Groups every field and quad command, and the layers and materials they
/// carry, into one set of buffers.
///
/// A rectangle is a field of one layer, so there is one collector rather than
/// two: each instance records where its own run of layers begins, and its
/// material is found by its own instance index. A command `copier` has from
/// the last frame is read from there instead of made again.
pub(crate) fn collect_field_instances(
    list: &DrawList,
    scale_120: u32,
    text: &mut TextSystem,
    drawings: &mut SvgOutlines,
    mut copier: Option<FieldCopier<'_>>,
) -> FieldBatch {
    let mut batch = FieldBatch {
        indices: vec![None; list.commands.len()],
        starts: Vec::with_capacity(list.commands.len() + 1),
        ..FieldBatch::default()
    };
    for (command_index, command) in list.commands.iter().enumerate() {
        batch.mark();
        if let Some(copier) = &mut copier
            && copier.copy(command_index, command, &mut batch)
        {
            continue;
        }
        // Shading a rectangle that shows nothing would cost its whole area.
        if command.draws_nothing() {
            continue;
        }
        let FieldBatch {
            indices,
            instances,
            layers,
            materials,
            outlines,
            shaders,
            ..
        } = &mut batch;
        if let Some(instance) = SdfFieldInstance::from_command(
            command, scale_120, layers, materials, outlines, text, drawings,
        ) {
            // Both a field and a rectangle can carry one: a rectangle is a
            // field of one layer, and that is the shape most configurations
            // reach for first.
            let shader = match command {
                crate::DrawCommand::Field { shader, .. }
                | crate::DrawCommand::Quad { shader, .. } => shader.clone(),
                _ => None,
            };
            let scale = scale_120.max(1) as f64 / 120.0;
            let tiles = match command {
                crate::DrawCommand::Field {
                    bounds,
                    layers: sources,
                    shadow_color,
                    shadow_inner,
                    shadow_blur,
                    shadow_spread,
                    shadow_offset_x,
                    shadow_offset_y,
                    shader: None,
                    look,
                    ..
                } => crate::field_tiles(
                    sources,
                    *bounds,
                    instance.area,
                    scale,
                    crate::Spill {
                        edge: command
                            .field_extent()
                            .map_or(0.0, |(stroke, softness)| stroke + softness.max(0.0))
                            + 2.0,
                        shadow: (shadow_color.alpha > 0.0 && !*shadow_inner).then_some(
                            crate::ShadowReach {
                                offset_x: *shadow_offset_x,
                                offset_y: *shadow_offset_y,
                                blur: *shadow_blur,
                                spread: *shadow_spread,
                            },
                        ),
                        solid: !*shadow_inner
                            && !look.as_ref().is_some_and(|look| look.lights_inside())
                            && morf_paint::field::same_fill(sources),
                    },
                ),
                crate::DrawCommand::Quad { .. } => {
                    hollow_quad_tiles(command, &instance, scale).map(|strips| strips.to_vec())
                }
                _ => None,
            };
            let start = instances.len() as u32;
            match tiles {
                Some(tiles) => {
                    for tile in tiles {
                        let mut drawn = SdfFieldInstance {
                            area: tile.area,
                            ..instance
                        };
                        // The shader's cue to fill the tile without walking
                        // the layers.
                        drawn.transform_offset[3] = if tile.solid { 1.0 } else { 0.0 };
                        instances.push(drawn);
                        shaders.push(shader.clone());
                    }
                }
                None => {
                    instances.push(instance);
                    shaders.push(shader);
                }
            }
            indices[command_index] = Some(start..instances.len() as u32);
        }
    }
    batch.mark();
    batch
}

/// Emits 4 non-overlapping edge strips for large hollow-bordered quads.
fn hollow_quad_tiles(
    command: &crate::DrawCommand,
    instance: &SdfFieldInstance,
    scale: f64,
) -> Option<[crate::FieldTile; 4]> {
    let crate::DrawCommand::Quad {
        color,
        gradient: None,
        radii,
        border_width,
        border_color,
        shadow_color,
        shader: None,
        transform,
        ..
    } = command
    else {
        return None;
    };
    if color.alpha > 0.0
        || shadow_color.alpha > 0.0
        || *border_width <= 0.0
        || border_color.alpha <= 0.0
        || transform.matrix[0..4] != [1.0, 0.0, 0.0, 1.0]
    {
        return None;
    }
    let w = instance.bounds[2];
    let h = instance.bounds[3];
    if w <= 32.0 || h <= 32.0 {
        return None;
    }
    let border_px = instance.style[0].max(0.0);
    let max_r = (radii.iter().copied().fold(0.0_f64, f64::max).max(0.0) * scale) as f32;
    let r_px = max_r.min(w * 0.5).min(h * 0.5);
    let soft_px = instance.style[1].max(0.0) + 2.0;
    let thickness = border_px.max(r_px) + soft_px;
    let [ax0, ay0, ax1, ay1] = instance.area;
    let ix0 = thickness.ceil().max(ax0);
    let ix1 = (w - thickness).floor().min(ax1);
    let iy0 = thickness.ceil().max(ay0);
    let iy1 = (h - thickness).floor().min(ay1);
    if ix1 <= ix0 + 4.0 || iy1 <= iy0 + 4.0 {
        return None;
    }
    Some([
        crate::FieldTile {
            area: [ax0, ay0, ax1, iy0],
            solid: false,
        },
        crate::FieldTile {
            area: [ax0, iy1, ax1, ay1],
            solid: false,
        },
        crate::FieldTile {
            area: [ax0, iy0, ix0, iy1],
            solid: false,
        },
        crate::FieldTile {
            area: [ix1, iy0, ax1, iy1],
            solid: false,
        },
    ])
}

#[cfg(test)]
mod hollow_tests {
    use super::*;
    use crate::DrawCommand;
    use morf_layout::{Geometry, Transform2D};
    use morf_scene::{Color, Element, Scene};

    fn make_quad(w: f64, h: f64, fill_a: u8, border_w: f64) -> DrawCommand {
        let mut scene = Scene::new();
        let node = scene.create(Element::Rect);
        DrawCommand::Quad {
            node,
            bounds: Geometry {
                x: 0.0,
                y: 0.0,
                width: w,
                height: h,
            },
            transform: Transform2D::default(),
            clip: None,
            color: Color::rgba8(0, 0, 0, fill_a),
            color_overlay: Color::rgba8(0, 0, 0, 0),
            gradient: None,
            radii: [8.0; 4],
            border_width: border_w,
            antialiasing: true,
            border_pixel_aligned: false,
            border_color: Color::rgba8(255, 255, 255, 255),
            blur: 0.0,
            shadow_color: Color::rgba8(0, 0, 0, 0),
            shadow_blur: 0.0,
            shadow_spread: 0.0,
            shadow_offset_x: 0.0,
            shadow_offset_y: 0.0,
            shadow_inner: false,
            shader: None,
        }
    }

    #[test]
    fn large_hollow_bordered_quad_emits_four_non_overlapping_strips() {
        let cmd = make_quad(400.0, 300.0, 0, 2.0);
        let list = DrawList {
            commands: vec![cmd],
            layers: Vec::new(),
        };
        let (mut text, mut drawings) = (TextSystem::new(), SvgOutlines::new());
        let batch = collect_field_instances(&list, 120, &mut text, &mut drawings, None);
        assert_eq!(batch.indices[0], Some(0..4));
        assert_eq!(batch.instances.len(), 4);
        let tiled_area: f32 = batch
            .instances
            .iter()
            .map(|inst| (inst.area[2] - inst.area[0]) * (inst.area[3] - inst.area[1]))
            .sum();
        assert!(tiled_area < 400.0 * 300.0 * 0.2);
    }

    #[test]
    fn filled_or_small_quad_stays_single_instance() {
        let list = DrawList {
            commands: vec![
                make_quad(400.0, 300.0, 255, 2.0),
                make_quad(24.0, 24.0, 0, 2.0),
            ],
            layers: Vec::new(),
        };
        let (mut text, mut drawings) = (TextSystem::new(), SvgOutlines::new());
        let batch = collect_field_instances(&list, 120, &mut text, &mut drawings, None);
        assert_eq!(batch.indices[0], Some(0..1));
        assert_eq!(batch.indices[1], Some(1..2));
    }
}
