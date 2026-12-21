//! Where each command of a frame can put pixels, and whether its clip can be
//! left out.

use crate::{DamageRect, DrawList, SdfFieldInstance};
use morf_paint::effects::physical_damage;

use super::super::{
    backdrops::BackdropDraw,
    backend_types::WgpuBackend,
    batches::FieldBatch,
    glyphs::{GlyphBatch, GlyphInstance},
    targets::*,
    textures::TextureBatch,
};

fn field_instance_reach(instance: &SdfFieldInstance) -> DamageRect {
    let [bx, by, _, _] = instance.bounds;
    let [a, b, c, d] = instance.transform;
    let [tx, ty, _, _] = instance.transform_offset;
    let [x0, y0, x1, y1] = instance.area;
    let corners = [(x0, y0), (x1, y0), (x0, y1), (x1, y1)];
    let (mut left, mut top, mut right, mut bottom) = (f32::MAX, f32::MAX, f32::MIN, f32::MIN);
    for (cx, cy) in corners {
        let px = bx + cx;
        let py = by + cy;
        let sx = a * px + c * py + tx;
        let sy = b * px + d * py + ty;
        left = left.min(sx);
        top = top.min(sy);
        right = right.max(sx);
        bottom = bottom.max(sy);
    }
    let left = (left.floor() - 1.0).max(0.0) as u32;
    let top = (top.floor() - 1.0).max(0.0) as u32;
    let right = (right.ceil() + 1.0).max(0.0) as u32;
    let bottom = (bottom.ceil() + 1.0).max(0.0) as u32;
    DamageRect {
        x: left,
        y: top,
        width: right.saturating_sub(left),
        height: bottom.saturating_sub(top),
    }
}

/// Computes each command's pixel reach and whether its clip encloses its unclipped geometry.
pub(super) fn command_reach(
    backend: &WgpuBackend,
    list: &DrawList,
    scale_120: u32,
    fields: &FieldBatch,
    texture_batch: &TextureBatch,
    backdrop_draws: &[Option<BackdropDraw>],
    glyph_batch: Option<&GlyphBatch>,
) -> (Vec<Option<DamageRect>>, Vec<bool>) {
    let field_indices = &fields.indices;
    let field_instances = &fields.instances;
    let field_shaders = &fields.shaders;
    let target = (backend.width, backend.height);
    let mut reach: Vec<Option<DamageRect>> = list
        .commands
        .iter()
        .enumerate()
        .map(|(index, command)| {
            let shaded = field_indices[index].as_ref().is_some_and(|instances| {
                !instances.is_empty() && field_shaders[instances.start as usize].is_some()
            });
            if shaded {
                return Some(DamageRect {
                    x: 0,
                    y: 0,
                    width: backend.width,
                    height: backend.height,
                });
            }
            physical_damage(command.bounds(), scale_120).map(grow_damage)
        })
        .collect();
    let mut unclipped: Vec<Option<DamageRect>> = vec![None; list.commands.len()];
    let mut widen_unclipped = |index: usize, rect: DamageRect| {
        unclipped[index] = Some(unclipped[index].map_or(rect, |seen| union_damage(seen, rect)));
    };
    for (index, range) in field_indices.iter().enumerate() {
        if let Some(range) = range
            && !range.is_empty()
            && field_shaders[range.start as usize].is_none()
        {
            for instance in &field_instances[range.start as usize..range.end as usize] {
                widen_unclipped(index, field_instance_reach(instance));
            }
        }
    }
    let mut widen = |index: usize, instance: &GlyphInstance| {
        let quad = quad_reach(instance, target);
        reach[index] = Some(reach[index].map_or(quad, |seen| union_damage(seen, quad)));
        unclipped[index] = Some(unclipped[index].map_or(quad, |seen| union_damage(seen, quad)));
    };
    for (index, instance) in texture_batch.command_instances.iter().enumerate() {
        if let Some(instance) = instance {
            widen(index, &texture_batch.instances[*instance as usize]);
        }
    }
    for (index, draw) in backdrop_draws.iter().enumerate() {
        if let Some(draw) = draw {
            widen(index, &texture_batch.instances[draw.instance as usize]);
        }
    }
    if let Some(batch) = glyph_batch {
        for (index, spans) in batch.command_spans.iter().enumerate() {
            for span in spans {
                for instance in &batch.instances[span.range.start as usize..span.range.end as usize]
                {
                    widen(index, instance);
                }
            }
        }
    }
    let clip_elided = list
        .commands
        .iter()
        .enumerate()
        .map(|(index, command)| match command.clip() {
            None => true,
            Some(clip) => {
                let shaded = field_indices[index]
                    .as_ref()
                    .is_some_and(|instances| field_shaders[instances.start as usize].is_some());
                if shaded {
                    return false;
                }
                let (Some(clip_px), Some(raw)) =
                    (physical_damage(clip, scale_120), unclipped[index])
                else {
                    return false;
                };
                damage_contains(clip_px, raw)
            }
        })
        .collect();
    (reach, clip_elided)
}
