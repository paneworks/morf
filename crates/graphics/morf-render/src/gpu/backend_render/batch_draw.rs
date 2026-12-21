//! Z-preserving instanced draw batching with AABB overlap barriers.
//!
//! A field joins an earlier batch of its pipeline whenever nothing drawn
//! between the two overlaps it, neighbour in the list or not: the batch's
//! instances are gathered end to end at flush, and drawn in one call.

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
    ranges: Vec<Range<u32>>,
    union: DamageRect,
    rects: Vec<DamageRect>,
}

impl BatchKey {
    /// Whether ranges that are not contiguous may share a batch: a field's
    /// instances can be gathered, a glyph's are drawn where they lie.
    fn gathers(self) -> bool {
        matches!(self, Self::Field { .. })
    }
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
            ranges: vec![range],
            union: rect,
            rects: vec![rect],
        });
    }

    fn try_merge(&mut self, key: BatchKey, range: &Range<u32>, rect: DamageRect) -> bool {
        for index in (0..self.pending.len()).rev() {
            let group = &mut self.pending[index];
            let follows = group
                .ranges
                .last()
                .is_some_and(|last| last.end == range.start);
            if group.key == key && (follows || key.gathers()) {
                match group.ranges.last_mut() {
                    Some(last) if follows => last.end = range.end,
                    _ => group.ranges.push(range.clone()),
                }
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
                    let gathered = match batch.ranges.as_slice() {
                        [_] => None,
                        ranges => draw.gather(ranges),
                    };
                    if let Some(range) = gathered {
                        state.set_vertex_buffer(pass, &draw.backend.field_gather_buffer);
                        state.draw(pass, 0..4, range);
                    } else {
                        state.set_vertex_buffer(pass, &draw.backend.field_buffer);
                        for range in batch.ranges {
                            state.draw(pass, 0..4, range);
                        }
                    }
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
                    for range in batch.ranges {
                        state.draw(pass, 0..6, range);
                    }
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
                ranges: vec![range],
                union: r,
                rects: vec![r],
            });
        }
    }

    /// Each pending batch's instance ranges, as start and end.
    fn spans(drawer: &BatchDrawer) -> Vec<Vec<(u32, u32)>> {
        drawer
            .pending
            .iter()
            .map(|group| group.ranges.iter().map(|r| (r.start, r.end)).collect())
            .collect()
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
        assert_eq!(spans(&drawer), [vec![(0, 2)], vec![(0, 12)]]);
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
        assert_eq!(spans(&drawer), [vec![(0, 1)], vec![(0, 5)], vec![(1, 2)]]);
    }

    #[test]
    fn gathers_fields_of_one_pipeline_past_another_that_does_not_overlap() {
        let mut drawer = BatchDrawer::default();
        let scissor = (0, 0, 400, 400);
        let plate = BatchKey::Field {
            variant: FieldVariant::AnalyticOpaque,
            scissor,
        };
        let avatar = BatchKey::Field {
            variant: FieldVariant::OneBox,
            scissor,
        };
        push_raw(&mut drawer, plate, 0..1, rect(0, 0, 100, 40));
        push_raw(&mut drawer, avatar, 1..2, rect(4, 4, 30, 30));
        push_raw(&mut drawer, plate, 2..3, rect(0, 50, 100, 40));
        push_raw(&mut drawer, avatar, 3..4, rect(4, 54, 30, 30));
        assert_eq!(spans(&drawer), [vec![(0, 1), (2, 3)], vec![(1, 2), (3, 4)]]);
    }

    #[test]
    fn a_field_under_what_came_between_starts_a_batch() {
        let mut drawer = BatchDrawer::default();
        let scissor = (0, 0, 400, 400);
        let plate = BatchKey::Field {
            variant: FieldVariant::AnalyticOpaque,
            scissor,
        };
        let avatar = BatchKey::Field {
            variant: FieldVariant::OneBox,
            scissor,
        };
        push_raw(&mut drawer, plate, 0..1, rect(0, 0, 100, 40));
        push_raw(&mut drawer, avatar, 1..2, rect(4, 4, 30, 30));
        push_raw(&mut drawer, plate, 2..3, rect(20, 20, 100, 40));
        assert_eq!(drawer.pending.len(), 3);
    }

    #[test]
    fn glyph_ranges_join_only_when_contiguous() {
        let mut drawer = BatchDrawer::default();
        let glyph = BatchKey::Glyph {
            lcd: false,
            color: false,
            scissor: (0, 0, 400, 400),
        };
        push_raw(&mut drawer, glyph, 0..1, rect(0, 0, 40, 40));
        push_raw(&mut drawer, glyph, 2..3, rect(50, 0, 40, 40));
        assert_eq!(drawer.pending.len(), 2);
    }
}
