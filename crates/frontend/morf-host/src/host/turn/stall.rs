//! Wall-clock fallback motion when all active surfaces stall on compositor callbacks.

use morf_app::{Backend, PRIMARY_LAYER, WindowId};
use morf_lua::Runtime;
use std::time::{Duration, Instant};

use crate::host::surfaces::*;

/// Collects `(waiting_duration, owed, forced_paint)` across all active surfaces.
fn surface_waits<'a>(
    client: &'a dyn Backend,
    state: &'a SurfaceEventState,
) -> impl Iterator<Item = (Duration, bool, Option<Instant>)> + 'a {
    let primary = state.has_primary.then(|| {
        client
            .frame_wait(WindowId::Layer(PRIMARY_LAYER))
            .map(|wait| (wait, state.primary_deferred, state.forced_paint))
    });
    let windows = state.windows.iter().filter_map(|(id, surface)| {
        if matches!(id, WindowId::Lock(_)) {
            return None;
        }
        client
            .frame_wait(id)
            .map(|wait| (wait, surface.needs_paint, surface.forced_paint))
    });
    primary.into_iter().flatten().chain(windows)
}

/// Advances motion from the wall clock when no active surface has a healthy callback.
pub(crate) fn advance_without_callbacks(
    runtime: &mut Runtime,
    client: &dyn Backend,
    state: &mut SurfaceEventState,
) -> Result<(), String> {
    let stall = frame_stall(state.refresh);
    let mut any_healthy = false;
    let mut any_stalled = false;
    for (wait, _, _) in surface_waits(client, state) {
        if wait <= stall {
            any_healthy = true;
            break;
        }
        any_stalled = true;
    }
    if any_healthy || !any_stalled || !(state.animating() || runtime.has_motion()) {
        state.fallback_tick = None;
        return Ok(());
    }
    let now = Instant::now();
    let delta = match state.fallback_tick {
        Some(last) if now - last < state.refresh => return Ok(()),
        Some(last) => (now - last).min(Duration::from_millis(MAX_FRAME_DELTA_MS.into())),
        None => Duration::ZERO,
    };
    state.fallback_tick = Some(now);
    state.last_frame = None;
    let frame = runtime
        .tick_frame_animations(delta)
        .map_err(|error| error.to_string())?;
    if frame.active || frame.changed > 0 || state.animating() {
        if state.has_primary {
            state.primary_deferred = true;
        }
        let scene = runtime.scene();
        for (id, surface) in state.windows.iter_mut() {
            if matches!(id, WindowId::Lock(_)) || !surface.updates_enabled {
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
            }
        }
    }
    Ok(())
}

/// Computes the next wall-clock fallback deadline across all waiting surfaces.
pub(crate) fn motion_deadline(
    runtime: &Runtime,
    client: &dyn Backend,
    state: &SurfaceEventState,
) -> Option<Instant> {
    let stall = frame_stall(state.refresh);
    let now = Instant::now();
    let moving = state.animating() || runtime.has_motion();
    if !moving {
        return surface_waits(client, state)
            .filter(|(_, owed, _)| *owed)
            .map(|(waiting, _, forced)| {
                let after_wait = now + stall.saturating_sub(waiting);
                let after_forced = forced.map_or(now, |at| at + stall);
                after_wait.max(after_forced) + Duration::from_millis(1)
            })
            .min();
    }
    let mut min_wait: Option<Duration> = None;
    for (wait, _, _) in surface_waits(client, state) {
        min_wait = Some(min_wait.map_or(wait, |prev| prev.min(wait)));
    }
    let freshest = min_wait?;
    if freshest > stall
        && let Some(last) = state.fallback_tick
    {
        return Some(last + state.refresh);
    }
    Some(now + stall.saturating_sub(freshest) + Duration::from_millis(1))
}
