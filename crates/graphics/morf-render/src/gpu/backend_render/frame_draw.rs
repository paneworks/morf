//! Drawing one command or one layer into a pass, as every pass of a frame does,
//! and where each command can put pixels.

use crate::{DamageRect, DrawList, SdfFieldInstance, ShaderBinding};
use morf_paint::effects::physical_damage;

use super::super::{
    backdrops::BackdropDraw,
    backend_types::*,
    batches::FieldBatch,
    field_pass::FieldVariant,
    glyphs::{GlyphBatch, GlyphInstance},
    targets::*,
    textures::*,
};
use super::batch_draw::{BatchDrawer, BatchKey};

/// What a frame draws from: the backend, the list, and the batches built for
/// it. Every pass draws its commands and layers through this.
pub(super) struct FrameDraw<'a> {
    pub(super) backend: &'a WgpuBackend,
    pub(super) list: &'a DrawList,
    pub(super) scale_120: u32,
    pub(super) reach: &'a [Option<DamageRect>],
    pub(super) clip_elided: &'a [bool],
    pub(super) field_indices: &'a [Option<std::ops::Range<u32>>],
    pub(super) field_shaders: &'a [Option<ShaderBinding>],
    pub(super) texture_batch: &'a TextureBatch,
    pub(super) backdrop_draws: &'a [Option<BackdropDraw>],
    pub(super) glyph_batch: Option<&'a GlyphBatch>,
    pub(super) layer_targets: &'a [Option<LayerTarget>],
}

/// Tracks active render-pass bindings to skip redundant state changes.
#[derive(Default)]
pub(super) struct PassState {
    scissor: Option<(u32, u32, u32, u32)>,
    pipeline: Option<usize>,
    bind_groups: [Option<usize>; 4],
    vertex_buffer: Option<usize>,
}

impl PassState {
    pub(super) fn set_scissor(
        &mut self,
        pass: &mut wgpu::RenderPass<'_>,
        rect: (u32, u32, u32, u32),
    ) {
        if self.scissor != Some(rect) {
            pass.set_scissor_rect(rect.0, rect.1, rect.2, rect.3);
            self.scissor = Some(rect);
        }
    }

    pub(super) fn set_pipeline(
        &mut self,
        pass: &mut wgpu::RenderPass<'_>,
        pipeline: &wgpu::RenderPipeline,
    ) {
        let id = std::ptr::from_ref(pipeline) as usize;
        if self.pipeline != Some(id) {
            pass.set_pipeline(pipeline);
            self.pipeline = Some(id);
            self.bind_groups = [None; 4];
        }
    }

    pub(super) fn set_bind_group(
        &mut self,
        pass: &mut wgpu::RenderPass<'_>,
        index: u32,
        group: &wgpu::BindGroup,
    ) {
        let slot = index as usize;
        let id = std::ptr::from_ref(group) as usize;
        if self.bind_groups[slot] != Some(id) {
            pass.set_bind_group(index, group, &[]);
            self.bind_groups[slot] = Some(id);
        }
    }

    pub(super) fn set_vertex_buffer(
        &mut self,
        pass: &mut wgpu::RenderPass<'_>,
        buffer: &wgpu::Buffer,
    ) {
        let id = std::ptr::from_ref(buffer) as usize;
        if self.vertex_buffer != Some(id) {
            pass.set_vertex_buffer(0, buffer.slice(..));
            self.vertex_buffer = Some(id);
        }
    }
}

impl FrameDraw<'_> {
    /// Computes the clipped command footprint and effective scissor rect, eliding redundant clips.
    fn command_scissor(
        &self,
        command_index: usize,
        base_damage: DamageRect,
        frame: (DamageRect, (u32, u32)),
    ) -> Option<(DamageRect, (u32, u32, u32, u32))> {
        let command_damage = if let Some(clip) = self.list.commands[command_index].clip() {
            physical_damage(clip, self.scale_120)
                .and_then(|clip| intersect_damage(base_damage, clip))
        } else {
            Some(base_damage)
        }?;
        let footprint =
            self.reach[command_index].and_then(|reach| intersect_damage(command_damage, reach))?;
        let scissor_damage = if self.clip_elided[command_index] {
            base_damage
        } else {
            command_damage
        };
        let scissor = placed_scissor(scissor_damage, frame)?;
        Some((footprint, scissor))
    }

    /// Draws command `command_index` through `batcher` when batchable, flushing on barriers.
    #[allow(clippy::too_many_arguments)]
    pub(super) fn command_batched(
        &self,
        pass: &mut wgpu::RenderPass<'_>,
        state: &mut PassState,
        batcher: &mut BatchDrawer,
        command_index: usize,
        base_damage: DamageRect,
        frame: (DamageRect, (u32, u32)),
        lcd: bool,
    ) {
        let Some((footprint, scissor)) = self.command_scissor(command_index, base_damage, frame)
        else {
            return;
        };
        if self.backend.profile.is_some() {
            batcher.flush(self, pass, state);
            self.command(pass, state, command_index, base_damage, frame, lcd);
            return;
        }
        let has_texture = self.texture_batch.command_instances[command_index].is_some();
        let has_backdrop = self.backdrop_draws[command_index].is_some();
        let has_glyph = self
            .glyph_batch
            .is_some_and(|batch| !batch.command_spans[command_index].is_empty());
        if let Some(instances) = self.field_indices[command_index].clone() {
            let shaded = self
                .backend
                .shader_instance(
                    self.list.commands[command_index].node(),
                    self.field_shaders[instances.start as usize].as_ref(),
                    false,
                )
                .is_some();
            if !shaded && !has_texture && !has_backdrop && !has_glyph {
                let variant = FieldVariant::for_command(&self.list.commands[command_index]);
                batcher.push(
                    self,
                    pass,
                    state,
                    BatchKey::Field { variant, scissor },
                    instances,
                    footprint,
                );
                return;
            }
        } else if has_glyph && !has_texture && !has_backdrop {
            if let Some(batch) = self.glyph_batch {
                for span in &batch.command_spans[command_index] {
                    let use_lcd = self.backend.lcd_pipeline.is_some() && span.lcd && lcd;
                    batcher.push(
                        self,
                        pass,
                        state,
                        BatchKey::Glyph {
                            lcd: use_lcd,
                            color: span.color,
                            scissor,
                        },
                        span.range.clone(),
                        footprint,
                    );
                }
            }
            return;
        }
        batcher.flush(self, pass, state);
        self.command(pass, state, command_index, base_damage, frame, lcd);
    }

    /// Draws command `command_index` where `base_damage` reaches it, into a
    /// target holding `frame`; `lcd` lets its glyphs be drawn in subpixels.
    pub(super) fn command(
        &self,
        pass: &mut wgpu::RenderPass<'_>,
        state: &mut PassState,
        command_index: usize,
        base_damage: DamageRect,
        frame: (DamageRect, (u32, u32)),
        lcd: bool,
    ) {
        if let Some((_, scissor)) = self.command_scissor(command_index, base_damage, frame) {
            state.set_scissor(pass, scissor);
            let measured = self
                .backend
                .profile
                .as_ref()
                .and_then(|profile| profile.begin_draw(pass, command_index));
            if let Some(instances) = self.field_indices[command_index].clone()
                && !instances.is_empty()
            {
                let program = self.backend.shader_instance(
                    self.list.commands[command_index].node(),
                    self.field_shaders[instances.start as usize].as_ref(),
                    false,
                );
                match program {
                    Some((program, instance)) => {
                        state.set_pipeline(pass, &program.pipeline);
                        state.set_bind_group(pass, 1, &instance.bind_group);
                        if let Some(textures) = &program.textures {
                            state.set_bind_group(pass, 2, textures);
                        }
                        if let Some((_, data)) = &instance.data {
                            state.set_bind_group(pass, 3, data);
                        }
                    }
                    None => {
                        use super::super::field_pass::FieldVariant;
                        let pipeline = self.backend.field_variant(FieldVariant::for_command(
                            &self.list.commands[command_index],
                        ));
                        state.set_pipeline(pass, pipeline);
                        state.set_bind_group(pass, 1, &self.backend.field_shader_default);
                    }
                }
                state.set_bind_group(pass, 0, &self.backend.field_bind_group);
                state.set_vertex_buffer(pass, &self.backend.field_buffer);
                pass.draw(0..4, instances);
            }
            if let Some(instance) = self.texture_batch.command_instances[command_index] {
                let image = &self.texture_batch.images[instance as usize];
                state.set_pipeline(pass, self.backend.glyph_pipeline());
                state.set_bind_group(pass, 0, &image.bind_group);
                state.set_vertex_buffer(pass, &self.backend.texture_buffer);
                pass.draw(0..6, instance..instance + 1);
            }
            if let Some(draw) = &self.backdrop_draws[command_index]
                && let Some(entry) = self.backend.backdrops.entries.get(&draw.node)
            {
                state.set_pipeline(pass, self.backend.glyph_pipeline());
                state.set_bind_group(pass, 0, &entry.bind_group);
                state.set_vertex_buffer(pass, &self.backend.texture_buffer);
                pass.draw(0..6, draw.instance..draw.instance + 1);
            }
            if let Some(batch) = self.glyph_batch {
                for span in &batch.command_spans[command_index] {
                    let pipeline = match (&self.backend.lcd_pipeline, span.lcd && lcd) {
                        (Some(lcd), true) => lcd,
                        _ => self.backend.glyph_pipeline(),
                    };
                    let atlas = if span.color {
                        &self.backend.glyph_color_atlas
                    } else {
                        &self.backend.glyph_mask_atlas
                    };
                    let Some(bind_group) = atlas.bind_group() else {
                        continue;
                    };
                    state.set_pipeline(pass, pipeline);
                    state.set_bind_group(pass, 0, bind_group);
                    state.set_vertex_buffer(pass, &self.backend.glyph_buffer);
                    pass.draw(0..6, span.range.clone());
                }
            }
            if let Some(end) = measured {
                self.backend.profile.as_ref().unwrap().end_draw(pass, end);
            }
        }
    }

    /// Composites layer `layer_index` where `base_damage` reaches it, into a
    /// target holding `frame`.
    pub(super) fn layer(
        &self,
        pass: &mut wgpu::RenderPass<'_>,
        state: &mut PassState,
        layer_index: usize,
        base_damage: DamageRect,
        frame: (DamageRect, (u32, u32)),
    ) {
        if self.list.layers[layer_index].mask_for.is_none()
            && let Some(target) = &self.layer_targets[layer_index]
            && let Some(layer_damage) =
                physical_damage(self.list.layers[layer_index].bounds, self.scale_120)
                    .and_then(|bounds| intersect_damage(base_damage, bounds))
            && let Some(scissor) = placed_scissor(layer_damage, frame)
        {
            state.set_scissor(pass, scissor);
            let effect = self.backend.shader_instance(
                self.list.layers[layer_index].node,
                self.list.layers[layer_index].shader.as_ref(),
                true,
            );
            match effect {
                Some((program, instance)) => {
                    state.set_pipeline(pass, &program.pipeline);
                    state.set_bind_group(pass, 1, &instance.bind_group);
                    if let Some(textures) = &program.textures {
                        state.set_bind_group(pass, 2, textures);
                    }
                    if let Some((_, data)) = &instance.data {
                        state.set_bind_group(pass, 3, data);
                    }
                }
                None => state.set_pipeline(pass, self.backend.glyph_pipeline()),
            }
            if let (Some(bind_group), Some(instance)) =
                (&target.shadow_bind_group, target.shadow_instance)
            {
                state.set_bind_group(pass, 0, bind_group);
                state.set_vertex_buffer(pass, &self.backend.texture_buffer);
                pass.draw(0..6, instance..instance + 1);
            }
            let masked = match (&target.alpha_mask, &self.backend.mask_pipeline) {
                (Some(mask), Some(pipeline)) => {
                    state.set_pipeline(pass, pipeline);
                    state.set_bind_group(pass, 1, mask);
                    true
                }
                _ => false,
            };
            let hidden = !masked
                && self.list.layers[layer_index]
                    .alpha_mask
                    .is_some_and(|mask| !mask.invert);
            if !hidden {
                state.set_bind_group(pass, 0, &target.bind_group);
                state.set_vertex_buffer(pass, &self.backend.texture_buffer);
                pass.draw(0..6, target.instance..target.instance + 1);
            }
        }
    }
}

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
