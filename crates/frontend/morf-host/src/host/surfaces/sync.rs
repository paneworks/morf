//! Keeping the compositor's windows in step with the configuration: opening,
//! moving and closing its popup, floating and layer windows.

use morf_app::Backend;
use morf_app::{ToplevelConfig, WindowId};
use morf_lua::{Runtime, ToplevelSurfaceConfig, WindowSurfaceKind};
use std::collections::{HashMap, HashSet};

use crate::host::windows::{Kind, Windows};
use crate::host::{layers::*, popups::*};
use morf_app::WindowKind;

use super::Window;

/// Opens, moves and closes the popup, floating and layer windows the
/// configuration asks for. A popup or floating window taken off screen here
/// has its `on_closed` run once the sync is done.
pub fn sync_window_surfaces(
    runtime: &mut Runtime,
    client: &mut dyn Backend,
    windows: &mut Windows,
    output: &str,
) -> Result<bool, String> {
    let mut resumed = false;
    let surfaces = runtime.window_surface_configs();
    let surfaces_by_id = surfaces
        .iter()
        .map(|surface| (surface.id, surface))
        .collect::<HashMap<_, _>>();
    // A surface is wanted only when it and every ancestor it hangs off are
    // visible, and the three kinds are then handled in identifier order so a
    // parent is always opened before the child anchored to it.
    let desired = |wanted: fn(&WindowSurfaceKind) -> bool| {
        let mut surfaces = surfaces
            .iter()
            .filter(|surface| {
                wanted(&surface.kind)
                    && window_surface_effectively_visible(
                        surface.id,
                        &surfaces_by_id,
                        &mut HashSet::new(),
                    )
            })
            .collect::<Vec<_>>();
        surfaces.sort_by_key(|surface| surface.id);
        surfaces
    };
    let desired_popups = desired(|kind| matches!(kind, WindowSurfaceKind::Popup(_)));
    let desired_floatings = desired(|kind| matches!(kind, WindowSurfaceKind::Toplevel(_)));
    let desired_layers = desired(|kind| matches!(kind, WindowSurfaceKind::Layer(_)));
    let desired_popup_ids = desired_popups
        .iter()
        .map(|surface| surface.id)
        .collect::<HashSet<_>>();
    let desired_floating_ids = desired_floatings
        .iter()
        .map(|surface| surface.id)
        .collect::<HashSet<_>>();

    let mut stale_popups = windows
        .ids(Kind::Popup)
        .into_iter()
        .filter(|id| !desired_popup_ids.contains(id))
        .collect::<Vec<_>>();
    stale_popups.sort_unstable_by(|a, b| b.cmp(a));
    let mut closed = Vec::new();
    for id in stale_popups {
        client.close(WindowId::Popup(id));
        windows.remove(Kind::Popup, id);
        closed.push(id);
    }
    let mut stale_floatings = windows
        .ids(Kind::Toplevel)
        .into_iter()
        .filter(|id| !desired_floating_ids.contains(id))
        .collect::<Vec<_>>();
    stale_floatings.sort_unstable_by(|a, b| b.cmp(a));
    for id in stale_floatings {
        client.close(WindowId::Toplevel(id));
        windows.remove(Kind::Toplevel, id);
        closed.push(id);
    }
    resumed |= sync_layer_surfaces(client, output, &desired_layers, windows)?;
    let mut reopened = HashSet::new();
    for surface in desired_floatings {
        let id = surface.id;
        let WindowSurfaceKind::Toplevel(config) = &surface.kind else {
            unreachable!();
        };
        let tracked = windows
            .get(Kind::Toplevel, id)
            .and_then(|current| current.floating_config.as_ref())
            .filter(|_| client.has_window(WindowId::Toplevel(id)));
        let mut structural = tracked
            .is_none_or(|tracked| toplevel_change_is_structural(tracked, config))
            || config
                .parent
                .is_some_and(|parent| reopened.contains(&parent));
        let client_config = toplevel_client_config(config);
        let mut live_updated = false;
        if !structural && tracked != Some(config) {
            if client
                .update_toplevel(id, &client_config)
                .map_err(|error| error.to_string())?
            {
                live_updated = true;
            } else {
                structural = true;
            }
        }
        if structural {
            client.close(WindowId::Toplevel(id));
            client
                .open(
                    WindowId::Toplevel(id),
                    WindowKind::Toplevel {
                        parent: config.parent,
                        config: client_config,
                    },
                )
                .map_err(|error| error.to_string())?;
            reopened.insert(id);
            windows.insert(
                Kind::Toplevel,
                id,
                Window {
                    id: surface.id,
                    root: surface.root,
                    updates_enabled: surface.updates_enabled,
                    width: config.width,
                    height: config.height,
                    renderer: None,
                    layout: None,
                    popup_config: None,
                    popup_parent: None,
                    inherited_blend: None,
                    floating_config: Some(config.clone()),
                    layer_config: None,
                    configured: false,
                    needs_paint: true,
                    last_frame: None,
                    pacer: crate::paint::pacing::FramePacer::new(),
                    forced_paint: None,
                    skipped: false,
                    owns_root: false,
                    built_for: None,
                },
            );
        } else if let Some(current) = windows.get_mut(Kind::Toplevel, id) {
            if live_updated {
                let blend_changed = current
                    .floating_config
                    .as_ref()
                    .is_some_and(|prev| prev.blend != config.blend);
                current.floating_config = Some(config.clone());
                if blend_changed {
                    current.needs_paint = true;
                    resumed = true;
                }
            }
            resumed |= !current.updates_enabled && surface.updates_enabled;
            let moved = current.root != surface.root;
            current.root = surface.root;
            current.updates_enabled = surface.updates_enabled;
            if moved {
                current.layout = None;
            }
        }
    }
    for surface in desired_popups {
        let id = surface.id;
        let WindowSurfaceKind::Popup(config) = &surface.kind else {
            unreachable!();
        };
        // A popup the compositor has dismissed is gone from the client while the
        // host still tracks it, and has nothing left to reposition.
        let tracked = windows
            .get(Kind::Popup, id)
            .and_then(|current| current.popup_config.as_ref())
            .filter(|_| client.has_window(WindowId::Popup(id)));
        // A popup whose parent was just re-created is anchored to a surface that
        // no longer exists, so it follows its parent down whatever its geometry.
        let mut structural = tracked
            .is_none_or(|tracked| popup_change_is_structural(tracked, config))
            || config
                .parent
                .is_some_and(|parent| reopened.contains(&parent));
        if !structural && tracked != Some(config) {
            // Only the positioner moved, so the popup moves with its wl_surface,
            // its GPU surface and its swapchain all intact. A compositor whose
            // `xdg_popup` predates version 3 has no `reposition` request and says
            // so by changing nothing; then the popup has to be rebuilt after all.
            structural = !client
                .reposition_popup(id, popup_client_config(config)?)
                .map_err(|error| error.to_string())?;
        }
        if structural {
            let parent = resolve_popup_parent(config, &surfaces_by_id, client, windows)?;
            let blend = inherited_popup_blend(config, parent, runtime, windows);
            open_popup_surface(client, surface, config, parent, blend, windows)?;
            reopened.insert(id);
        } else {
            let parent = windows
                .get(Kind::Popup, id)
                .and_then(|current| current.popup_parent);
            let blend = parent.map(|p| inherited_popup_blend(config, p, runtime, windows));
            if let Some(current) = windows.get_mut(Kind::Popup, id) {
                // The stored size is deliberately left alone. A repositioned popup
                // keeps its current dimensions until the compositor answers with the
                // configure carrying the geometry it settled on, and that configure
                // is also what resizes the swapchain — writing the requested size
                // here would let the two disagree for a frame.
                resumed |= !current.updates_enabled && surface.updates_enabled;
                let moved = current.root != surface.root;
                current.root = surface.root;
                current.updates_enabled = surface.updates_enabled;
                current.popup_config = Some(config.clone());
                if let Some(blend) = blend {
                    current.inherited_blend = Some(blend);
                }
                if moved {
                    current.layout = None;
                }
            }
        }
    }
    // Last, with every surface settled: a callback that opens another window
    // is heard by the next sync rather than this one.
    for id in closed {
        resumed |= runtime.dispatch_window_closed(id);
    }
    Ok(resumed)
}

fn toplevel_change_is_structural(
    current: &ToplevelSurfaceConfig,
    next: &ToplevelSurfaceConfig,
) -> bool {
    current.parent != next.parent || current.width != next.width || current.height != next.height
}

fn toplevel_client_config(config: &ToplevelSurfaceConfig) -> ToplevelConfig {
    ToplevelConfig {
        width: config.width,
        height: config.height,
        minimum_width: config.minimum_width,
        minimum_height: config.minimum_height,
        maximum_width: config.maximum_width,
        maximum_height: config.maximum_height,
        title: config.title.clone(),
        app_id: config.app_id.clone(),
        minimized: config.minimized,
        maximized: config.maximized,
        fullscreen: config.fullscreen,
    }
}
