//! Drawing one command or one layer into a pass, as every pass of a frame does.

use crate::{DamageRect, DrawList, SdfFieldInstance, ShaderBinding};
use morf_paint::effects::physical_damage;

use super::super::{
    backdrops::BackdropDraw, backend_types::*, field_pass::FieldVariant, glyphs::GlyphBatch,
    targets::*, textures::*,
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
    pub(super) stats: std::cell::Cell<DrawStats>,
    /// The frame's field instances, and those its batches copied end to end.
    pub(super) field_instances: &'a [SdfFieldInstance],
    pub(super) gathered: std::cell::RefCell<Vec<SdfFieldInstance>>,
}

/// Tracks active render-pass bindings to skip redundant state changes, and
/// counts the draws and pipeline changes the pass issues.
#[derive(Default)]
pub(super) struct PassState {
    scissor: Option<(u32, u32, u32, u32)>,
    pipeline: Option<usize>,
    bind_groups: [Option<usize>; 4],
    vertex_buffer: Option<usize>,
    draws: u32,
    pipelines: u32,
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
            self.pipelines += 1;
        }
    }

    pub(super) fn draw(
        &mut self,
        pass: &mut wgpu::RenderPass<'_>,
        vertices: std::ops::Range<u32>,
        instances: std::ops::Range<u32>,
    ) {
        pass.draw(vertices, instances);
        self.draws += 1;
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
    /// Adds what one pass issued to the frame's count.
    pub(super) fn tally(&self, state: &PassState) {
        self.tally_raw(state.draws, state.pipelines);
    }

    /// Copies the instances of `ranges` end to end after those already
    /// gathered, for one draw from the gather buffer; `None` when they do not
    /// fit in it this frame.
    pub(super) fn gather(&self, ranges: &[std::ops::Range<u32>]) -> Option<std::ops::Range<u32>> {
        let mut gathered = self.gathered.borrow_mut();
        let start = gathered.len();
        for range in ranges {
            gathered
                .extend_from_slice(&self.field_instances[range.start as usize..range.end as usize]);
        }
        let end = gathered.len();
        (end <= self.backend.field_gather_capacity).then_some(start as u32..end as u32)
    }

    /// Adds draws and pipeline changes made outside a `PassState`.
    pub(super) fn tally_raw(&self, draws: u32, pipelines: u32) {
        let mut stats = self.stats.get();
        stats.add(draws, pipelines);
        self.stats.set(stats);
    }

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
                state.draw(pass, 0..4, instances);
            }
            if let Some(instance) = self.texture_batch.command_instances[command_index] {
                let image = &self.texture_batch.images[instance as usize];
                state.set_pipeline(pass, self.backend.glyph_pipeline());
                state.set_bind_group(pass, 0, &image.bind_group);
                state.set_vertex_buffer(pass, &self.backend.texture_buffer);
                state.draw(pass, 0..6, instance..instance + 1);
            }
            if let Some(draw) = &self.backdrop_draws[command_index]
                && let Some(entry) = self.backend.backdrops.entries.get(&draw.node)
            {
                state.set_pipeline(pass, self.backend.glyph_pipeline());
                state.set_bind_group(pass, 0, &entry.bind_group);
                state.set_vertex_buffer(pass, &self.backend.texture_buffer);
                state.draw(pass, 0..6, draw.instance..draw.instance + 1);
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
                    state.draw(pass, 0..6, span.range.clone());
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
                state.draw(pass, 0..6, instance..instance + 1);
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
                state.draw(pass, 0..6, target.instance..target.instance + 1);
            }
        }
    }
}
