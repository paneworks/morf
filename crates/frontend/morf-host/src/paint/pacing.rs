use morf_app::Backend;
use morf_app::PRIMARY_LAYER;
use morf_lua::Runtime;
use std::time::{Duration, Instant};

use crate::host::windows::Kind;
use crate::host::{layers::*, surfaces::*};

use morf_app::WindowId;

/// How a surface decides which frame callbacks it can afford to paint on.
///
/// A worker paints when the compositor says it may, and on a machine that can
/// keep up that is exactly right. When it cannot — three fullscreen overlays on
/// one GPU, say — every worker still tries for every callback, they contend,
/// and the loser does not degrade to a slower steady rate: it misses deadlines
/// irregularly. A steady thirty reads as smooth; thirty that arrives in bursts
/// of sixty and gaps reads as stutter, which is worse than either.
///
/// So a surface that cannot paint inside one refresh deliberately paints on
/// every second callback, or every third, and keeps that cadence. It gives up
/// frames it was going to lose anyway, and gets an even rhythm in exchange.
#[derive(Debug)]
pub struct FramePacer {
    /// Typical cost of producing one frame: the median of `recent`.
    pub cost: Option<Duration>,
    /// The last few paints' costs, oldest first, with when each was made.
    recent: std::collections::VecDeque<(Instant, Duration)>,
    /// Callbacks seen since the last paint, or `None` when the surface is at
    /// rest and the next callback should paint whatever the cadence was.
    pub waited: Option<u32>,
}

/// How many recent paints the cost is the median of.
///
/// A median, not an average: one slow frame -- a layout of the whole tree, a
/// shader compiled on demand, a present that waited on a busy GPU -- moved an
/// average far enough to drop a desk of 60 Hz screens to fifteen frames a
/// second for the rest of the motion. Half of these must be slow before the
/// cadence changes, which a real change reaches within a few frames.
pub const COST_WINDOW: usize = 7;

/// How old a paint's cost may be and still say what painting costs now.
///
/// The first frames after a start build every shader and every glyph and cost
/// hundreds of milliseconds; a shell at rest paints a frame a second, so seven
/// paints back can reach all the way to them. Judged on those, the first
/// motion after a start -- a workspace switch, a minute in -- ran at every
/// fourth callback on a desk that draws it in ten milliseconds.
pub const COST_FRESHNESS: Duration = Duration::from_secs(2);

impl Default for FramePacer {
    fn default() -> Self {
        Self::new()
    }
}

impl FramePacer {
    pub fn new() -> Self {
        Self {
            cost: None,
            recent: std::collections::VecDeque::with_capacity(COST_WINDOW),
            waited: None,
        }
    }

    /// Records what the last paint cost.
    pub fn observed(&mut self, cost: Duration) {
        self.observed_at(cost, Instant::now());
    }

    /// Records what a paint made at `now` cost, forgetting the costs of paints
    /// older than [`COST_FRESHNESS`].
    pub fn observed_at(&mut self, cost: Duration, now: Instant) {
        while self
            .recent
            .front()
            .is_some_and(|(at, _)| now.saturating_duration_since(*at) > COST_FRESHNESS)
        {
            self.recent.pop_front();
        }
        if self.recent.len() == COST_WINDOW {
            self.recent.pop_front();
        }
        self.recent.push_back((now, cost));
        let mut sorted: Vec<Duration> = self.recent.iter().map(|(_, cost)| *cost).collect();
        sorted.sort_unstable();
        self.cost = Some(sorted[sorted.len() / 2]);
    }

    /// Callbacks this surface lets pass between paints.
    ///
    /// One while it fits inside a refresh, two when it needs up to two, and so
    /// on. Capped, because a surface that has become very slow should keep
    /// painting occasionally rather than stop.
    pub fn interval(&self, refresh: Duration) -> u32 {
        const SLOWEST: u32 = 4;
        let Some(cost) = self.cost else {
            return 1;
        };
        if refresh.is_zero() {
            return 1;
        }
        let needed = cost.as_secs_f64() / refresh.as_secs_f64();
        // A frame that only just fits is not worth halving the rate for.
        (needed * 0.9).ceil().clamp(1.0, f64::from(SLOWEST)) as u32
    }

    /// Whether this callback is one the surface paints on.
    pub fn due(&mut self, refresh: Duration) -> bool {
        // A surface with no cadence yet — new, or just woken — paints at once.
        // Making the first frame of motion wait is the one delay nobody can
        // afford, because it is the one the eye is waiting for.
        let Some(waited) = self.waited else {
            self.waited = Some(0);
            return true;
        };
        if waited + 1 >= self.interval(refresh) {
            self.waited = Some(0);
            return true;
        }
        self.waited = Some(waited + 1);
        false
    }

    /// Forgets where in the cadence the surface was, for when it stops moving.
    ///
    /// Returns whether a paint is still owed: the callback the motion ended on
    /// was one the cadence gave up, so the frame it landed on was advanced but
    /// never drawn. Without that paint the surface stops on the last frame it
    /// did draw — a tile left between its old colour and its new one, and
    /// nothing moving to ever correct it.
    pub fn rest(&mut self) -> bool {
        self.waited.take().is_some_and(|waited| waited > 0)
    }
}

/// One frame callback for the shell's own surface.
pub fn primary_frame(
    runtime: &mut Runtime,
    client: &mut dyn Backend,
    state: &mut SurfaceEventState,
    time_ms: u32,
) -> Result<bool, String> {
    tick_surface_frame(
        runtime,
        client,
        state,
        WindowId::Layer(PRIMARY_LAYER),
        time_ms,
    )
}

/// Unified frame callback handler for primary layer, extra layers, popups, and toplevels.
pub fn tick_surface_frame(
    runtime: &mut Runtime,
    client: &mut dyn Backend,
    state: &mut SurfaceEventState,
    window: WindowId,
    time_ms: u32,
) -> Result<bool, String> {
    let is_gpu = state.painter.is_gpu();
    let prev_surface_frame = match window {
        WindowId::Layer(PRIMARY_LAYER) => state.primary_last_frame,
        _ => state.windows.by_window(window).and_then(|s| s.last_frame),
    };
    let surface_delta = animation_delta(prev_surface_frame, time_ms);
    if is_gpu {
        if surface_delta >= Duration::from_millis(2)
            && surface_delta < Duration::from_millis(MAX_FRAME_DELTA_MS.into())
        {
            state.refresh = surface_delta;
        }
    } else if !surface_delta.is_zero() {
        state.refresh = surface_delta;
    }

    let delta = animation_delta(state.last_frame, time_ms);
    state.fallback_tick = None;
    let frame = if is_gpu {
        runtime.tick_frame_animations(delta)
    } else {
        runtime.tick_animations(delta)
    }
    .map_err(|error| error.to_string())?;

    state.last_frame = if frame.active || !is_gpu {
        Some(match state.last_frame {
            Some(prev) if (time_ms.wrapping_sub(prev) as i32) <= 0 => prev,
            _ => time_ms,
        })
    } else {
        None
    };
    let next_surface_frame = (frame.active || !is_gpu).then_some(time_ms);
    let advanced = frame.active || frame.changed > 0 || state.animating();
    let mut repaint = false;

    match window {
        WindowId::Layer(PRIMARY_LAYER) => {
            state.primary_last_frame = next_surface_frame;
            if advanced {
                if !is_gpu || state.pacer.due(state.refresh) {
                    repaint = true;
                } else {
                    client.request_frame(window);
                    client.commit(window);
                }
            } else if state.pacer.rest() {
                repaint = true;
            }
            if advanced && crate::paint::frame_split_wanted() {
                eprintln!(
                    "{} {}: callback after {:.1} ms: {} (cost {:.1} ms, every {})",
                    morf_lua::profile::stamp(),
                    std::thread::current().name().unwrap_or("?"),
                    delta.as_secs_f64() * 1000.0,
                    if repaint { "paint" } else { "skip" },
                    state
                        .pacer
                        .cost
                        .map_or(0.0, |cost| cost.as_secs_f64() * 1000.0),
                    state.pacer.interval(state.refresh),
                );
            }
            repaint |= std::mem::take(&mut state.primary_deferred);
        }
        _ => {
            let target = match window {
                WindowId::Toplevel(id) => state.windows.get_mut(Kind::Toplevel, id),
                WindowId::Popup(id) => state.windows.get_mut(Kind::Popup, id),
                WindowId::Layer(layer) => {
                    window_surface_id(layer).and_then(|id| state.windows.get_mut(Kind::Layer, id))
                }
                WindowId::Lock(_) => None,
            };
            if let Some(surface) = target {
                surface.last_frame = next_surface_frame;
                if advanced {
                    if !is_gpu || surface.pacer.due(state.refresh) {
                        if surface.updates_enabled {
                            surface.needs_paint = true;
                            repaint = true;
                        }
                    } else {
                        client.request_frame(window);
                        client.commit(window);
                    }
                } else if surface.pacer.rest() && surface.updates_enabled {
                    surface.needs_paint = true;
                    repaint = true;
                }
                if surface.needs_paint && (surface.updates_enabled || surface.layout.is_none()) {
                    repaint = true;
                }
            }
        }
    }

    if advanced {
        let scene = runtime.scene();
        if state.has_primary && window != WindowId::Layer(PRIMARY_LAYER) {
            let changed = state.animating()
                || state.layout.painted.is_none()
                || scene.paint_stamp(state.primary_root).ok() != state.layout.painted;
            if changed {
                repaint = true;
            }
        }
        for (win_id, surface) in state.windows.iter_mut() {
            if win_id == window || !surface.updates_enabled {
                continue;
            }
            let changed = state.animating_shaders
                || surface
                    .layout
                    .as_ref()
                    .and_then(|c| c.painted)
                    .is_none_or(|stamp| scene.paint_stamp(surface.root).ok() != Some(stamp));
            if changed {
                surface.needs_paint = true;
                repaint = true;
            }
        }
    }

    Ok(repaint)
}
