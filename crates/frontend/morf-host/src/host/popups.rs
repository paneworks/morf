use morf_app::Backend;
use morf_app::WindowKind;
use morf_app::{
    InputRect, PRIMARY_LAYER, PopupAnchor, PopupConfig, PopupConstraints, PopupGravity, WindowId,
};
use morf_lua::{PopupSurfaceConfig, WindowSurfaceConfig, WindowSurfaceKind};
use std::collections::{HashMap, HashSet};

use crate::host::windows::{Kind, Windows};
use crate::host::{layers::*, surfaces::*};

// Popups: how a configuration's description of one becomes a positioner, and
// what has to be rebuilt when that description changes.

pub fn popup_anchor(value: &str) -> Result<PopupAnchor, String> {
    Ok(match value {
        "none" => PopupAnchor::None,
        "top" => PopupAnchor::Top,
        "bottom" => PopupAnchor::Bottom,
        "left" => PopupAnchor::Left,
        "right" => PopupAnchor::Right,
        "top_left" => PopupAnchor::TopLeft,
        "top_right" => PopupAnchor::TopRight,
        "bottom_left" => PopupAnchor::BottomLeft,
        "bottom_right" => PopupAnchor::BottomRight,
        value => return Err(format!("invalid popup anchor `{value}`")),
    })
}

pub fn popup_gravity(value: &str) -> Result<PopupGravity, String> {
    Ok(match value {
        "none" => PopupGravity::None,
        "top" => PopupGravity::Top,
        "bottom" => PopupGravity::Bottom,
        "left" => PopupGravity::Left,
        "right" => PopupGravity::Right,
        "top_left" => PopupGravity::TopLeft,
        "top_right" => PopupGravity::TopRight,
        "bottom_left" => PopupGravity::BottomLeft,
        "bottom_right" => PopupGravity::BottomRight,
        value => return Err(format!("invalid popup gravity `{value}`")),
    })
}

pub fn window_surface_parent(surface: &WindowSurfaceConfig) -> Option<u64> {
    match &surface.kind {
        WindowSurfaceKind::Popup(config) => config.parent,
        WindowSurfaceKind::Toplevel(config) => config.parent,
        WindowSurfaceKind::Layer(_) => None,
    }
}

pub fn window_surface_effectively_visible(
    id: u64,
    surfaces: &HashMap<u64, &WindowSurfaceConfig>,
    visiting: &mut HashSet<u64>,
) -> bool {
    let Some(surface) = surfaces.get(&id) else {
        return false;
    };
    if !surface.visible || !visiting.insert(id) {
        return false;
    }
    let visible = window_surface_parent(surface)
        .is_none_or(|parent| window_surface_effectively_visible(parent, surfaces, visiting));
    visiting.remove(&id);
    visible
}

/// Builds the client-side geometry request for one configured popup.
///
/// Every field here is a positioner field, which is what lets the same builder
/// serve both creating a popup and moving one.
pub fn popup_client_config(config: &PopupSurfaceConfig) -> Result<PopupConfig, String> {
    Ok(PopupConfig {
        anchor: InputRect {
            x: config.anchor_x,
            y: config.anchor_y,
            width: config.anchor_width,
            height: config.anchor_height,
        },
        width: config.width,
        height: config.height,
        anchor_edge: popup_anchor(&config.anchor_edge)?,
        gravity: popup_gravity(&config.gravity)?,
        offset_x: config.offset_x,
        offset_y: config.offset_y,
        constraints: PopupConstraints {
            slide_x: config.constraints.slide_x,
            slide_y: config.constraints.slide_y,
            flip_x: config.constraints.flip_x,
            flip_y: config.constraints.flip_y,
            resize_x: config.constraints.resize_x,
            resize_y: config.constraints.resize_y,
        },
        grab_focus: config.grab_focus,
    })
}

/// Whether a popup's new configuration needs a brand-new `xdg_popup`.
///
/// Everything a positioner carries — anchor rectangle, anchor edge, gravity,
/// offset, constraint policy, size — is replaceable on a mapped popup, so a
/// change to any of them is *positional* and goes through `xdg_popup.reposition`.
/// Two fields are not: the parent is bound when the popup object is created, and
/// the grab is taken once against an input serial. Only those force a teardown.
pub fn popup_change_is_structural(current: &PopupSurfaceConfig, next: &PopupSurfaceConfig) -> bool {
    current.parent != next.parent || current.grab_focus != next.grab_focus
}

/// Resolves the surface a popup anchors to, defaulting to the shell's own layer.
pub fn popup_parent_role(
    config: &PopupSurfaceConfig,
    surfaces_by_id: &HashMap<u64, &WindowSurfaceConfig>,
) -> Result<WindowId, String> {
    let Some(parent) = config.parent else {
        return Ok(WindowId::Layer(PRIMARY_LAYER));
    };
    let parent = surfaces_by_id
        .get(&parent)
        .ok_or_else(|| "popup parent is stale".to_owned())?;
    Ok(match parent.kind {
        WindowSurfaceKind::Popup(_) => WindowId::Popup(parent.id),
        WindowSurfaceKind::Toplevel(_) => WindowId::Toplevel(parent.id),
        WindowSurfaceKind::Layer(_) => WindowId::Layer(window_layer_id(parent.id)),
    })
}

/// Resolves a popup's parent, falling back to the first live toplevel when no primary layer exists.
pub fn resolve_popup_parent(
    config: &PopupSurfaceConfig,
    surfaces_by_id: &HashMap<u64, &WindowSurfaceConfig>,
    client: &dyn Backend,
    windows: &Windows,
) -> Result<WindowId, String> {
    let parent = popup_parent_role(config, surfaces_by_id)?;
    if parent == WindowId::Layer(PRIMARY_LAYER)
        && !client.has_window(WindowId::Layer(PRIMARY_LAYER))
    {
        return windows
            .ids(Kind::Toplevel)
            .into_iter()
            .min()
            .map(WindowId::Toplevel)
            .ok_or_else(|| "popup has no open parent surface".to_owned());
    }
    Ok(parent)
}

/// Resolves the effective blend space for a popup, inheriting its parent's space when default.
pub fn inherited_popup_blend(
    config: &PopupSurfaceConfig,
    parent: WindowId,
    runtime: &morf_lua::Runtime,
    windows: &Windows,
) -> String {
    if !config.blend.is_empty() && config.blend != "linear" {
        return config.blend.clone();
    }
    let parent_blend = match parent {
        WindowId::Layer(PRIMARY_LAYER) => Some(runtime.layer_surface_config().blend),
        WindowId::Toplevel(id) => windows
            .get(Kind::Toplevel, id)
            .and_then(|win| win.floating_config.as_ref())
            .map(|cfg| cfg.blend.clone()),
        WindowId::Layer(layer) => window_surface_id(layer)
            .and_then(|id| windows.get(Kind::Layer, id))
            .and_then(|win| win.layer_config.as_ref())
            .map(|cfg| cfg.blend.clone())
            .or_else(|| Some(runtime.layer_surface_config().blend)),
        WindowId::Popup(id) => windows.get(Kind::Popup, id).and_then(|win| {
            win.inherited_blend
                .clone()
                .or_else(|| win.popup_config.as_ref().map(|cfg| cfg.blend.clone()))
        }),
        WindowId::Lock(_) => None,
    };
    match parent_blend {
        Some(blend) if !blend.is_empty() => blend,
        _ => config.blend.clone(),
    }
}

/// Follows each open popup's blend to its parent's current space, parents
/// before the popups anchored to them; a popup whose space moved is painted
/// again.
pub fn refresh_popup_blends(runtime: &morf_lua::Runtime, windows: &mut Windows) {
    let mut ids = windows.ids(Kind::Popup);
    ids.sort_unstable();
    for id in ids {
        let Some((config, parent)) = windows
            .get(Kind::Popup, id)
            .and_then(|popup| Some((popup.popup_config.clone()?, popup.popup_parent?)))
        else {
            continue;
        };
        let blend = inherited_popup_blend(&config, parent, runtime, windows);
        if let Some(popup) = windows.get_mut(Kind::Popup, id)
            && popup.inherited_blend.as_deref() != Some(blend.as_str())
        {
            popup.inherited_blend = Some(blend);
            popup.needs_paint = true;
        }
    }
}

/// Creates a popup's Wayland surface and records the host state that tracks it.
///
/// The renderer starts empty and is rebuilt from the first configure. It cannot
/// be carried over: a new `xdg_popup` carries a new `wl_surface`, and a wgpu
/// swapchain cannot outlive the surface it was created from. That cost is why
/// this path is taken only when the popup truly cannot be moved in place.
pub fn open_popup_surface(
    client: &mut dyn Backend,
    surface: &WindowSurfaceConfig,
    config: &PopupSurfaceConfig,
    parent: WindowId,
    inherited_blend: String,
    windows: &mut Windows,
) -> Result<(), String> {
    client
        .open(
            WindowId::Popup(surface.id),
            WindowKind::Popup {
                parent,
                config: popup_client_config(config)?,
            },
        )
        .map_err(|error| error.to_string())?;
    windows.insert(
        Kind::Popup,
        surface.id,
        Window {
            id: surface.id,
            root: surface.root,
            updates_enabled: surface.updates_enabled,
            width: config.width,
            height: config.height,
            renderer: None,
            layout: None,
            popup_config: Some(config.clone()),
            popup_parent: Some(parent),
            inherited_blend: Some(inherited_blend),
            floating_config: None,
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
    Ok(())
}

#[cfg(test)]
mod blend_tests {
    use super::*;
    use morf_lua::{Limits, PopupConstraintConfig, Runtime, ToplevelSurfaceConfig};

    fn popup_cfg(blend: &str) -> PopupSurfaceConfig {
        PopupSurfaceConfig {
            parent: Some(1),
            anchor_x: 0,
            anchor_y: 0,
            anchor_width: 10,
            anchor_height: 10,
            width: 100,
            height: 100,
            anchor_edge: "bottom_left".to_owned(),
            gravity: "bottom_right".to_owned(),
            offset_x: 0,
            offset_y: 0,
            constraints: PopupConstraintConfig::default(),
            grab_focus: false,
            blend: blend.to_owned(),
        }
    }

    fn window(floating: Option<ToplevelSurfaceConfig>) -> Window {
        Window {
            id: 1,
            root: morf_scene::NodeHandle::from_bits(1),
            updates_enabled: true,
            width: 400,
            height: 300,
            renderer: None,
            layout: None,
            popup_config: None,
            popup_parent: None,
            inherited_blend: None,
            floating_config: floating,
            layer_config: None,
            configured: false,
            needs_paint: false,
            last_frame: None,
            pacer: crate::paint::pacing::FramePacer::new(),
            forced_paint: None,
            skipped: false,
            owns_root: false,
            built_for: None,
        }
    }

    fn toplevel(blend: &str) -> Window {
        window(Some(ToplevelSurfaceConfig {
            parent: None,
            width: 400,
            height: 300,
            minimum_width: 1,
            minimum_height: 1,
            maximum_width: None,
            maximum_height: None,
            title: "app".to_owned(),
            app_id: "app".to_owned(),
            minimized: false,
            maximized: false,
            fullscreen: false,
            blend: blend.to_owned(),
            frame: Default::default(),
        }))
    }

    #[test]
    fn popup_inherits_parent_blend_when_default_and_keeps_explicit() {
        let runtime = Runtime::new(Limits::default());
        let mut windows = Windows::default();
        windows.insert(Kind::Toplevel, 1, toplevel("srgb"));
        assert_eq!(
            inherited_popup_blend(
                &popup_cfg("linear"),
                WindowId::Toplevel(1),
                &runtime,
                &windows
            ),
            "srgb"
        );
        assert_eq!(
            inherited_popup_blend(
                &popup_cfg("srgb"),
                WindowId::Toplevel(1),
                &runtime,
                &windows
            ),
            "srgb"
        );
    }

    #[test]
    fn an_open_popup_follows_its_parent_to_a_new_blend_space() {
        let runtime = Runtime::new(Limits::default());
        let mut windows = Windows::default();
        windows.insert(Kind::Toplevel, 1, toplevel("srgb"));
        let mut popup = window(None);
        popup.id = 2;
        popup.popup_config = Some(popup_cfg("linear"));
        popup.popup_parent = Some(WindowId::Toplevel(1));
        popup.inherited_blend = Some("srgb".to_owned());
        windows.insert(Kind::Popup, 2, popup);
        refresh_popup_blends(&runtime, &mut windows);
        assert!(!windows.get(Kind::Popup, 2).unwrap().needs_paint);
        windows.insert(Kind::Toplevel, 1, toplevel("linear"));
        refresh_popup_blends(&runtime, &mut windows);
        let popup = windows.get(Kind::Popup, 2).unwrap();
        assert_eq!(popup.inherited_blend.as_deref(), Some("linear"));
        assert!(popup.needs_paint);
    }
}
