//! The paint half of a turn: per-surface pacing, painting, containment, and a11y.

use morf_app::{Backend, PRIMARY_LAYER, WindowId};
use morf_lua::Runtime;
use std::time::Instant;

use crate::host::actions::apply_parent_transitions;
use crate::host::windows::Kind;
use crate::paint::painter::Painter;
use crate::{host::surfaces::*, input::pointer::answer_new_containment, paint::*};

use super::{Host, Turn, complain_layout, is_layout_error, slow};

impl Host {
    /// Paints dirty surfaces independently according to each surface's own frame wait.
    pub(super) fn frame(&mut self, runtime: &mut Runtime, repaint: bool) -> Result<Turn, String> {
        let now = Instant::now();
        let moving = runtime.has_motion() || self.state.animating();
        let primary_paint = self.plan_primary_paint(runtime, repaint, now);
        let any_window_dirty = repaint
            || moving
            || self.state.windows.values().any(|surface| {
                surface.needs_paint || surface.layout.is_none() || layout_moved(runtime, surface)
            });

        let mut did_paint = false;
        if primary_paint || any_window_dirty {
            self.sync_renderers(runtime);
        }
        if primary_paint {
            match self.paint_primary(runtime)? {
                Turn::Again => did_paint = true,
                other => return Ok(other),
            }
        }
        if any_window_dirty {
            did_paint |= self.paint_windows(runtime, repaint, now)?;
        }

        if self.state.has_primary
            && runtime.scene().layout_revision_of(self.state.primary_root)
                != self.state.layout.revision
        {
            self.containment_repaint = true;
            if self
                .backend
                .frame_wait(WindowId::Layer(PRIMARY_LAYER))
                .is_some()
            {
                self.state.primary_deferred = true;
            } else {
                self.follow_up = true;
            }
            return Ok(Turn::Again);
        }

        let layouts = LayerLayouts {
            layout: &self.state.layout,
            windows: &self.state.windows,
        };
        if answer_new_containment(runtime, &self.state.input, &layouts) {
            self.containment_repaint = true;
            self.follow_up = true;
        }
        for (root, focused) in self.state.keyboard_changes.drain(..) {
            self.a11y.window_focus(root, focused);
        }
        if self.a11y.turn(runtime, &self.state, &self.name, did_paint) {
            self.follow_up = true;
        }
        let quiet =
            !did_paint && !self.follow_up && !runtime.has_motion() && self.state.turning.is_none();
        if self
            .retired
            .as_ref()
            .is_some_and(|(_, since)| quiet || since.elapsed() > super::RETIRED_GRACE)
        {
            self.retired = None;
            give_back_freed_memory();
        }
        if !did_paint && !self.follow_up && !runtime.has_motion() && !self.state.animating() {
            self.warm_hidden_text(runtime);
        }
        Ok(Turn::Again)
    }

    fn plan_primary_paint(&mut self, runtime: &Runtime, mut repaint: bool, now: Instant) -> bool {
        if !self.state.has_primary {
            return false;
        }
        let frame_wait = self.backend.frame_wait(WindowId::Layer(PRIMARY_LAYER));
        if !repaint
            && frame_wait.is_none()
            && (runtime.has_motion()
                || self.state.turning.is_some()
                || runtime
                    .scene()
                    .input_stamp(self.state.primary_root)
                    .ok()
                    .is_some_and(|stamp| stamp != self.state.layout.input_paint))
        {
            repaint = true;
        }
        let owed = owed_paint_due(
            self.state.primary_deferred,
            frame_wait,
            self.state.refresh,
            self.state.forced_paint,
            now,
        );
        if owed {
            self.state.primary_deferred = false;
            self.state.forced_paint = Some(now);
            repaint = true;
        }
        if repaint && !owed && frame_wait.is_some() {
            self.state.primary_deferred = true;
            return false;
        }
        repaint
    }

    fn sync_renderers(&mut self, runtime: &mut Runtime) {
        let elapsed = self.started.elapsed().as_secs_f32();
        let removed = runtime.take_removed_nodes();
        if let Painter::Gpu(renderer) = &mut self.state.painter {
            renderer.backend_mut().set_elapsed(elapsed);
            if !removed.is_empty() {
                renderer.backend_mut().forget_nodes(&removed);
            }
        }
        for renderer in self
            .state
            .windows
            .values_mut()
            .filter_map(|surface| surface.renderer.as_mut())
        {
            renderer.backend_mut().set_elapsed(elapsed);
            if !removed.is_empty() {
                renderer.backend_mut().forget_nodes(&removed);
            }
        }
    }

    fn paint_primary(&mut self, runtime: &mut Runtime) -> Result<Turn, String> {
        let painted = Instant::now();
        let paint_stage = morf_lua::profile::stage(morf_lua::profile::Stage::Paint);
        let state = &mut self.state;
        let client = &*self.backend;
        apply_parent_transitions(runtime, &mut state.painter, client)?;
        let shown = crate::paint::cover::shown(state, runtime, client);
        let animating = state.animating();
        let painting = Instant::now();
        let painted_frame = paint(
            runtime,
            &mut state.painter,
            client,
            state.primary_root,
            Some(&mut state.layout),
            shown.as_ref(),
            animating,
        );
        slow(self.report_slow, &self.name, "a frame", painting);
        let skipped = match &mut state.painter {
            Painter::Gpu(renderer) => renderer.backend_mut().take_skipped(),
            Painter::GpuNoPrimary(_) | Painter::Layout(_) => false,
        };
        state.primary_skipped = skipped;
        if skipped {
            state.primary_deferred = true;
            if client.frame_wait(WindowId::Layer(PRIMARY_LAYER)).is_none() {
                client.request_frame(WindowId::Layer(PRIMARY_LAYER));
            }
            client.commit(WindowId::Layer(PRIMARY_LAYER));
        }
        match painted_frame {
            Ok(layout) => state.layout = layout,
            Err(error) if is_layout_error(&error) => {
                complain_layout(&self.name, &error, &mut self.layout_complaint);
                return Ok(Turn::Again);
            }
            Err(error) => return Err(error),
        }
        state.pacer.observed(painted.elapsed());
        drop(paint_stage);
        if !skipped {
            let shown = runtime.scene().paint_revision();
            self.frame_accounting
                .painted(state.refresh, shown, state.animating());
        }
        Ok(Turn::Again)
    }

    fn paint_windows(
        &mut self,
        runtime: &mut Runtime,
        repaint: bool,
        now: Instant,
    ) -> Result<bool, String> {
        let state = &mut self.state;
        let client = &*self.backend;
        let animating = state.animating_shaders;
        let refresh = state.refresh;
        let mut presented_any = false;
        crate::host::popups::refresh_popup_blends(runtime, &mut state.windows);

        let is_gpu = state.painter.is_gpu();

        for kind in [Kind::Popup, Kind::Toplevel, Kind::Layer] {
            for (id, surface) in state.windows.of_kind_mut(kind) {
                let unmapped = surface.layout.is_none();
                if !surface.updates_enabled && !unmapped {
                    continue;
                }
                if !repaint
                    && !surface.needs_paint
                    && !unmapped
                    && !animating
                    && !runtime.has_motion()
                    && !layout_moved(runtime, surface)
                {
                    continue;
                }
                let window_id = kind.window(id);
                if is_gpu && !unmapped && !surface.needs_paint && !animating {
                    let is_clean = surface.renderer.is_some()
                        && surface.layout.as_ref().is_some_and(|cached| {
                            let scene = runtime.scene();
                            let rev = scene.layout_revision_of(surface.root);
                            let stamp = scene.paint_stamp(surface.root).ok();
                            let size = match kind {
                                Kind::Layer => client
                                    .layer_logical_size(crate::host::layers::window_layer_id(id))
                                    .unwrap_or((surface.width, surface.height)),
                                _ => (surface.width, surface.height),
                            };
                            let scale = client.surface_scale_120(window_id);
                            let focus_ok = match &surface.layer_config {
                                Some(cfg) => cached.keyboard_focus == cfg.keyboard_focus,
                                None => true,
                            };
                            cached.painted.is_some()
                                && cached.painted == stamp
                                && cached.still_valid(rev, size, scale)
                                && focus_ok
                        });
                    if is_clean {
                        if runtime.has_motion() && client.frame_wait(window_id).is_none() {
                            client.request_frame(window_id);
                            client.commit(window_id);
                        }
                        continue;
                    }
                }
                let wait = client.frame_wait(window_id);
                let owed = owed_paint_due(true, wait, refresh, surface.forced_paint, now);
                if !unmapped && wait.is_some() && !owed {
                    surface.needs_paint = true;
                    continue;
                }
                if owed {
                    surface.forced_paint = Some(now);
                }
                let started = Instant::now();
                let presented = match kind {
                    Kind::Popup => paint_popup_surface(
                        runtime,
                        client,
                        surface,
                        state.painter.layout_only(),
                        animating,
                    )?,
                    Kind::Toplevel => paint_floating_surface(
                        runtime,
                        client,
                        surface,
                        state.painter.layout_only(),
                        animating,
                    )?,
                    Kind::Layer => paint_layer_surface(
                        runtime,
                        client,
                        surface,
                        state.painter.layout_only(),
                        animating,
                    )?,
                    Kind::Lock => false,
                };
                if presented {
                    surface.pacer.observed(started.elapsed());
                    presented_any = true;
                }
            }
        }
        if presented_any && !state.has_primary {
            let shown = runtime.scene().paint_revision();
            self.frame_accounting
                .painted(state.refresh, shown, state.animating());
        }
        Ok(presented_any)
    }

    fn warm_hidden_text(&mut self, runtime: &Runtime) {
        if self.state.has_primary
            && let Some(renderer) = self.state.painter.gpu()
        {
            let backend = renderer.backend_mut();
            backend.warm_hidden_text(
                &runtime.scene(),
                &self.state.layout.layout,
                self.state.primary_root,
                self.state.layout.scale_120,
            );
            if backend.text_warmup_pending() {
                self.follow_up = true;
                return;
            }
        }
        for (_, surface) in self.state.windows.of_kind_mut(Kind::Toplevel) {
            let (Some(renderer), Some(cached)) = (&mut surface.renderer, &surface.layout) else {
                continue;
            };
            let backend = renderer.backend_mut();
            backend.warm_hidden_text(
                &runtime.scene(),
                &cached.layout,
                surface.root,
                cached.scale_120,
            );
            if backend.text_warmup_pending() {
                self.follow_up = true;
                return;
            }
        }
    }
}

/// Whether a window's tree has changed what layout reads since its layout.
fn layout_moved(runtime: &Runtime, surface: &Window) -> bool {
    surface.updates_enabled
        && surface.layout.as_ref().is_some_and(|cached| {
            cached.revision != runtime.scene().layout_revision_of(surface.root)
        })
}

/// Hands the free pages a dropped runtime leaves in the allocator's arenas
/// back to the system.
fn give_back_freed_memory() {
    #[cfg(all(target_os = "linux", target_env = "gnu"))]
    // SAFETY: malloc_trim only walks and releases the allocator's free lists.
    unsafe {
        libc::malloc_trim(0);
    }
}
