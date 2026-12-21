//! Painting the auxiliary surfaces: popups and floating windows.

use morf_app::{Backend, WindowId, physical_size};
use morf_lua::Runtime;
use morf_paint::{BlendSpace, RenderEngine};
use morf_text::TextSystem;

use crate::host::surfaces::Window;
use crate::paint::render_target::surface_backend;

use super::cache::{CachedLayout, layout_for};
use super::layout_only::lay_out_auxiliary;
use super::renderer_settings::{apply_blend, apply_subpixel};

/// Which kind of auxiliary surface a paint is for.
///
/// The popup and the floating window are painted by identical code — they were
/// two copies of the same fifty lines, differing in four identifiers, which is
/// two places for every future fix to have to be applied. The only thing that
/// actually differs is which of the client's four accessors to reach for.
#[derive(Clone, Copy)]
pub enum AuxiliaryKind {
    Popup,
    Floating,
}

impl AuxiliaryKind {
    /// How this surface is addressed, which is what its own scale is keyed on.
    pub fn role(self, id: u64) -> WindowId {
        match self {
            Self::Popup => WindowId::Popup(id),
            Self::Floating => WindowId::Toplevel(id),
        }
    }

    pub fn name(self) -> &'static str {
        match self {
            Self::Popup => "popup",
            Self::Floating => "toplevel",
        }
    }

    pub fn request_frame(self, client: &dyn Backend, id: u64) {
        match self {
            Self::Popup => client.request_frame(WindowId::Popup(id)),
            Self::Floating => client.request_frame(WindowId::Toplevel(id)),
        }
    }

    /// Declares the whole surface damaged, ahead of the render that fills it.
    pub fn damage(
        self,
        client: &dyn Backend,
        id: u64,
        width: u32,
        height: u32,
    ) -> Result<(), String> {
        let window = self.window(id);
        if !client.has_window(window) {
            return Err(format!(
                "{} surface disappeared while painting",
                self.name()
            ));
        }
        client.damage(window, 0, 0, width as i32, height as i32);
        Ok(())
    }

    pub fn commit(self, client: &dyn Backend, id: u64) {
        client.commit(self.window(id));
    }

    fn window(self, id: u64) -> WindowId {
        match self {
            Self::Popup => WindowId::Popup(id),
            Self::Floating => WindowId::Toplevel(id),
        }
    }
}

pub fn paint_popup_surface(
    runtime: &mut Runtime,
    client: &dyn Backend,
    surface: &mut Window,
    text: Option<&mut TextSystem>,
    animating: bool,
) -> Result<bool, String> {
    let _stage = morf_lua::profile::stage(morf_lua::profile::Stage::Paint);
    match text {
        Some(text) => {
            lay_out_auxiliary(AuxiliaryKind::Popup, runtime, text, client, surface)?;
            Ok(true)
        }
        None => paint_auxiliary_surface(AuxiliaryKind::Popup, runtime, client, surface, animating),
    }
}

pub fn paint_floating_surface(
    runtime: &mut Runtime,
    client: &dyn Backend,
    surface: &mut Window,
    text: Option<&mut TextSystem>,
    animating: bool,
) -> Result<bool, String> {
    let _stage = morf_lua::profile::stage(morf_lua::profile::Stage::Paint);
    match text {
        Some(text) => {
            lay_out_auxiliary(AuxiliaryKind::Floating, runtime, text, client, surface)?;
            Ok(true)
        }
        None => {
            paint_auxiliary_surface(AuxiliaryKind::Floating, runtime, client, surface, animating)
        }
    }
}

/// Paints one popup or floating surface, returning whether a frame was presented.
pub fn paint_auxiliary_surface(
    kind: AuxiliaryKind,
    runtime: &mut Runtime,
    client: &dyn Backend,
    surface: &mut Window,
    animating: bool,
) -> Result<bool, String> {
    let window_id = kind.role(surface.id);
    if surface.renderer.is_none() {
        if !surface.configured {
            return Ok(false);
        }
        let target = client
            .render_target(window_id)
            .ok_or_else(|| format!("configured {} surface disappeared", kind.name()))?;
        let (physical_width, physical_height) =
            client.buffer_size(window_id).unwrap_or_else(|| {
                physical_size(
                    (surface.width, surface.height),
                    client.surface_scale_120(window_id),
                )
            });
        let mut backend = surface_backend(target, physical_width, physical_height)
            .map_err(|error| error.to_string())?;
        let initial_blend = match kind {
            AuxiliaryKind::Popup => surface.inherited_blend.as_deref().or_else(|| {
                surface
                    .popup_config
                    .as_ref()
                    .map(|config| config.blend.as_str())
            }),
            AuxiliaryKind::Floating => surface
                .floating_config
                .as_ref()
                .map(|config| config.blend.as_str()),
        };
        if let Some(blend) = initial_blend.and_then(BlendSpace::parse) {
            backend.set_blend(blend);
        }
        let mut renderer = RenderEngine::new(backend);
        crate::host::run::register_shaders(runtime, &mut renderer)?;
        surface.renderer = Some(renderer);
    }
    let Some(renderer) = &mut surface.renderer else {
        return Ok(false);
    };
    let size = (surface.width, surface.height);
    let scale_120 = client.surface_scale_120(window_id);
    let (revision, paint_stamp) = {
        let scene = runtime.scene();
        (
            scene.layout_revision_of(surface.root),
            scene
                .paint_stamp(surface.root)
                .map_err(|error| error.to_string())?,
        )
    };
    let was_mapped = surface.layout.is_some();
    if !surface.needs_paint
        && !animating
        && let Some(cached) = &surface.layout
        && cached.painted == Some(paint_stamp)
        && cached.still_valid(revision, size, scale_120)
    {
        if runtime.has_motion() && client.frame_wait(window_id).is_none() {
            kind.request_frame(client, surface.id);
            kind.commit(client, surface.id);
        }
        return Ok(false);
    }
    surface.needs_paint = false;
    let what = format!("{} {}", kind.name(), surface.id);
    crate::paint::recover::recover_lost_device(runtime, renderer, &what)?;
    let blend = match kind {
        AuxiliaryKind::Popup => surface.inherited_blend.as_deref().or_else(|| {
            surface
                .popup_config
                .as_ref()
                .map(|config| config.blend.as_str())
        }),
        AuxiliaryKind::Floating => surface
            .floating_config
            .as_ref()
            .map(|config| config.blend.as_str()),
    };
    if let Some(blend) = blend
        && apply_blend(renderer, blend)
    {
        crate::host::run::register_shaders(runtime, renderer)?;
    }
    apply_subpixel(
        renderer,
        &runtime.layer_surface_config().subpixel_text,
        client,
        window_id,
        false,
    );
    let (layout, fresh) = layout_for(
        runtime,
        surface.layout.as_mut(),
        surface.root,
        (revision, size, scale_120),
        renderer.backend_mut(),
    )?;
    runtime.sync_text_inputs(&layout, renderer.backend_mut().text_system());
    super::fit_hit_twins(
        &runtime.scene(),
        &layout,
        renderer.backend_mut().text_system(),
    )?;
    runtime.observe_stretch(&layout);
    let scene = runtime.scene();
    if !client.has_window(window_id) {
        return Err(format!(
            "{} surface disappeared while painting",
            kind.name()
        ));
    }
    let render = |renderer: &mut morf_paint::RenderEngine<morf_render::WgpuBackend>| {
        let declare = !renderer.backend_mut().declares_damage();
        renderer.render(&scene, &layout, scale_120, |damage| {
            if damage.is_empty() {
                return;
            }
            kind.request_frame(client, surface.id);
            if declare {
                for rect in damage {
                    client.damage(
                        window_id,
                        rect.x as i32,
                        rect.y as i32,
                        rect.width as i32,
                        rect.height as i32,
                    );
                }
            }
        })
    };
    let damage = match render(renderer) {
        Err(_) if crate::paint::recover::recover_lost_device(runtime, renderer, &what)? => {
            render(renderer)
        }
        rendered => rendered,
    }
    .map_err(|error| error.to_string())?;
    let skipped = renderer.backend_mut().take_skipped();
    surface.skipped = skipped;
    if skipped {
        surface.needs_paint = true;
        if client.frame_wait(window_id).is_none() {
            kind.request_frame(client, surface.id);
        }
        kind.commit(client, surface.id);
    }
    drop(scene);
    runtime.sync_images(&layout, renderer.backend_mut().image_cache());
    runtime.observe_layout_with(&layout, fresh);
    let layout_moved = runtime.scene().layout_revision_of(surface.root) != revision;
    if layout_moved {
        surface.needs_paint = true;
    }
    if damage.is_empty()
        && !skipped
        && was_mapped
        && client.frame_wait(window_id).is_none()
        && (layout_moved || runtime.has_motion() || animating)
    {
        kind.request_frame(client, surface.id);
        kind.commit(client, surface.id);
    }
    surface.layout = Some(CachedLayout {
        painted: (!skipped).then_some(paint_stamp),
        layout,
        revision,
        size,
        scale_120,
        input: Vec::new(),
        input_paint: u64::MAX,
        backdrop: Vec::new(),
        keyboard_focus: String::new(),
        band: None,
    });
    Ok(!skipped && !damage.is_empty())
}
