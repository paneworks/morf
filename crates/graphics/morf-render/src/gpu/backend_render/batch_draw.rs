//! Z-preserving instanced draw batching with AABB overlap barriers.

use std::ops::Range;

use crate::DamageRect;

use super::super::field_pass::FieldVariant;
use super::super::targets::{intersect_damage, union_damage};
use super::frame_draw::{FrameDraw, PassState};

const MAX_PENDING_GROUPS: usize = 32;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(super) enum BatchKey {
    Field {
        variant: FieldVariant,
        scissor: (u32, u32, u32, u32),
    },
    Glyph {
        lcd: bool,
        color: bool,
        scissor: (u32, u32, u32, u32),
    },
}

struct PendingBatch {
    key: BatchKey,
    range: Range<u32>,
    union: DamageRect,
    rects: Vec<DamageRect>,
}

/// Coalesces contiguous `Field`/`Quad` and `Glyph` instance ranges while preserving painter's order.
#[derive(Default)]
pub(super) struct BatchDrawer {
    pending: Vec<PendingBatch>,
}

impl BatchDrawer {
    /// Queues one batchable draw range, merging into an earlier matching batch when no later group overlaps `rect`.
    pub(super) fn push(
        &mut self,
        draw: &FrameDraw<'_>,
        pass: &mut wgpu::RenderPass<'_>,
        state: &mut PassState,
        key: BatchKey,
        range: Range<u32>,
        rect: DamageRect,
    ) {
        if range.is_empty() {
            return;
        }
        if self.try_merge(key, &range, rect) {
            return;
        }
        if self.pending.len() >= MAX_PENDING_GROUPS {
            self.flush(draw, pass, state);
        }
        self.pending.push(PendingBatch {
            key,
            range,
            union: rect,
            rects: vec![rect],
        });
    }

    fn try_merge(&mut self, key: BatchKey, range: &Range<u32>, rect: DamageRect) -> bool {
        for index in (0..self.pending.len()).rev() {
            let group = &mut self.pending[index];
            if group.key == key && group.range.end == range.start {
                group.range.end = range.end;
                group.union = union_damage(group.union, rect);
                group.rects.push(rect);
                return true;
            }
            if intersect_damage(group.union, rect).is_some()
                && group
                    .rects
                    .iter()
                    .any(|seen| intersect_damage(*seen, rect).is_some())
            {
                return false;
            }
        }
        false
    }

    /// Emits every pending batch in painter's order and clears the queue.
    pub(super) fn flush(
        &mut self,
        draw: &FrameDraw<'_>,
        pass: &mut wgpu::RenderPass<'_>,
        state: &mut PassState,
    ) {
        for batch in self.pending.drain(..) {
            match batch.key {
                BatchKey::Field { variant, scissor } => {
                    state.set_scissor(pass, scissor);
                    state.set_pipeline(pass, draw.backend.field_variant(variant));
                    state.set_bind_group(pass, 1, &draw.backend.field_shader_default);
                    state.set_bind_group(pass, 0, &draw.backend.field_bind_group);
                    state.set_vertex_buffer(pass, &draw.backend.field_buffer);
                    pass.draw(0..4, batch.range);
                }
                BatchKey::Glyph {
                    lcd,
                    color,
                    scissor,
                } => {
                    let atlas = if color {
                        &draw.backend.glyph_color_atlas
                    } else {
                        &draw.backend.glyph_mask_atlas
                    };
                    let Some(bind_group) = atlas.bind_group() else {
                        continue;
                    };
                    let pipeline = match (&draw.backend.lcd_pipeline, lcd) {
                        (Some(lcd_pipe), true) => lcd_pipe,
                        _ => draw.backend.glyph_pipeline(),
                    };
                    state.set_scissor(pass, scissor);
                    state.set_pipeline(pass, pipeline);
                    state.set_bind_group(pass, 0, bind_group);
                    state.set_vertex_buffer(pass, &draw.backend.glyph_buffer);
                    pass.draw(0..6, batch.range);
                }
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn rect(x: u32, y: u32, w: u32, h: u32) -> DamageRect {
        DamageRect {
            x,
            y,
            width: w,
            height: h,
        }
    }

    fn push_raw(drawer: &mut BatchDrawer, key: BatchKey, range: Range<u32>, r: DamageRect) {
        if !drawer.try_merge(key, &range, r) {
            drawer.pending.push(PendingBatch {
                key,
                range,
                union: r,
                rects: vec![r],
            });
        }
    }

    #[test]
    fn coalesces_interleaved_non_overlapping_quads_and_glyphs() {
        let mut drawer = BatchDrawer::default();
        let scissor = (0, 0, 400, 400);
        let quad = BatchKey::Field {
            variant: FieldVariant::Quad,
            scissor,
        };
        let glyph = BatchKey::Glyph {
            lcd: false,
            color: false,
            scissor,
        };
        push_raw(&mut drawer, quad, 0..1, rect(0, 0, 100, 40));
        push_raw(&mut drawer, glyph, 0..5, rect(10, 10, 80, 20));
        push_raw(&mut drawer, quad, 1..2, rect(0, 50, 100, 40));
        push_raw(&mut drawer, glyph, 5..12, rect(10, 60, 80, 20));
        assert_eq!(drawer.pending.len(), 2);
        assert_eq!(drawer.pending[0].range, 0..2);
        assert_eq!(drawer.pending[1].range, 0..12);
    }

    #[test]
    fn preserves_z_order_on_overlapping_overlay() {
        let mut drawer = BatchDrawer::default();
        let scissor = (0, 0, 400, 400);
        let quad = BatchKey::Field {
            variant: FieldVariant::Quad,
            scissor,
        };
        let glyph = BatchKey::Glyph {
            lcd: false,
            color: false,
            scissor,
        };
        push_raw(&mut drawer, quad, 0..1, rect(0, 0, 100, 40));
        push_raw(&mut drawer, glyph, 0..5, rect(10, 10, 80, 20));
        push_raw(&mut drawer, quad, 1..2, rect(20, 5, 100, 80));
        assert_eq!(drawer.pending.len(), 3);
        assert_eq!(drawer.pending[0].range, 0..1);
        assert_eq!(drawer.pending[1].range, 0..5);
        assert_eq!(drawer.pending[2].range, 1..2);
    }

    #[test]
    fn does_not_merge_non_contiguous_ranges() {
        let mut drawer = BatchDrawer::default();
        let scissor = (0, 0, 400, 400);
        let quad = BatchKey::Field {
            variant: FieldVariant::Quad,
            scissor,
        };
        push_raw(&mut drawer, quad, 0..1, rect(0, 0, 40, 40));
        push_raw(&mut drawer, quad, 2..3, rect(50, 0, 40, 40));
        assert_eq!(drawer.pending.len(), 2);
    }
}
