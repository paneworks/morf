//! Painting a layer: the shell's own surface, or one configured layer surface
//! in its own renderer.

use morf_app::Backend;
use morf_app::{InputRect, WindowId};
use morf_lua::{LayerSurfaceConfig, Runtime};
use morf_paint::{Overlay, RenderEngine};
use morf_render::WgpuBackend;
use morf_scene::NodeHandle;
use morf_value::region::{Rect as RegionRect, Region};

use crate::host::reload_band::{band_for, band_input, band_overlay, band_region};
use crate::host::{layers::*, surfaces::*};

use super::cache::{CachedLayout, layout_for};
use super::frame_log::{FrameSplit, frame_log_wanted};
use super::renderer_settings::{apply_blend, apply_subpixel};

/// Lays out, masks, and renders the scene subtree of one layer surface.
///
/// Every layer surface derives its input region the same way: an explicit mask
/// when the configuration supplies one, and otherwise the live geometry of the
/// interactive items, recomputed here so it tracks the surface as it changes.
#[allow(clippy::too_many_arguments)]
pub fn paint_layer(
    runtime: &mut Runtime,
    renderer: &mut RenderEngine<WgpuBackend>,
    client: &dyn Backend,
    layer: u64,
    root: NodeHandle,
    config: &LayerSurfaceConfig,
    mut cache: Option<&mut CachedLayout>,
    cover: Option<&crate::paint::cover::Shown>,
    animating: bool,
) -> Result<CachedLayout, String> {
    let (width, height) = client
        .layer_logical_size(layer)
        .ok_or_else(|| "layer surface disappeared while painting".to_owned())?;
    let window_id = WindowId::Layer(layer);
    let was_mapped = cache.is_some();
    let what = format!("layer {layer}");
    crate::paint::recover::recover_lost_device(runtime, renderer, &what)?;
    if apply_blend(renderer, &config.blend) {
        crate::host::run::register_shaders(runtime, renderer)?;
    }
    let scale_120 = client.layer_scale_120(layer).unwrap_or(120);
    apply_subpixel(
        renderer,
        &config.subpixel_text,
        client,
        window_id,
        config.opaque,
    );
    let mut pending_state = false;
    if cache
        .as_deref()
        .is_none_or(|cached| cached.keyboard_focus != config.keyboard_focus)
        && let Some(focus) = keyboard_focus_of(&config.keyboard_focus)
    {
        client.set_layer_keyboard_focus(layer, focus);
        pending_state = true;
    }
    let mut split = FrameSplit::start();
    // This surface's tree's revision, not the scene's: a clock ticking on
    // another surface leaves this layout as it was.
    let revision = runtime.scene().layout_revision_of(root);
    let (layout, fresh) = layout_for(
        runtime,
        cache.as_deref_mut(),
        root,
        (revision, (width, height), scale_120),
        renderer.backend_mut(),
    )?;
    split.mark("layout");
    if fresh {
        // Only on a fresh layout: it is the one moment the answer can have
        // changed, and the cached one has already been looked at.
        runtime.lint_layout(&layout, root);
        split.mark("lint");
    }
    // Every frame, not only a fresh layout's: a caret that moved without the
    // text changing still has to be scrolled into view.
    runtime.sync_text_inputs(&layout, renderer.backend_mut().text_system());
    split.mark("text inputs");
    runtime.observe_stretch(&layout);
    split.mark("stretch");
    let band = (layer == morf_app::PRIMARY_LAYER)
        .then(|| {
            let previous = cache.as_deref().and_then(|cached| cached.band.as_ref());
            band_for(runtime, previous, (width, height), renderer.backend_mut())
        })
        .flatten();
    let cover = cover.and_then(|shown| {
        let source = crate::paint::cover::COVER_SOURCE;
        let size = (width, height);
        let laid = runtime.pose_cover(source, shown.pose, size, renderer.backend_mut())?;
        Some((laid, shown.conceals))
    });
    let scene = runtime.scene();
    let painted = scene.paint_stamp(root).map_err(|error| error.to_string())?;
    let stamp = scene.input_stamp(root).ok();
    let (input, input_paint, input_changed) = send_input_region_tracked(
        &scene,
        &layout,
        client,
        layer,
        config,
        cache.as_deref(),
        (stamp, band_input(band.as_ref()), !fresh),
    )?;
    pending_state |= input_changed;
    split.mark("input region");
    let mut backdrop = Vec::new();
    // Where the compositor should blur what is behind this surface. Nothing is
    // read back: the blur happens on the far side of this call, underneath a
    // surface that is about to be composited over it, and the only thing that
    // makes it visible is the alpha this configuration painted with.
    if client.supports_backdrop_blur() {
        let shapes: Vec<Region> = layout
            .backdrop_geometry(&scene)
            .map_err(|error| error.to_string())?
            .into_iter()
            .map(|(geometry, radii)| Region {
                // Whole pixels, not grid cells. Quantising the *position*
                // here was worth nothing — a moving shape never compares equal
                // to its cached self whatever the grid, and a still one
                // compares equal without any — and it cost up to half a cell of
                // registration against the shape drawn over it, in a direction
                // that changed every frame.
                rect: RegionRect {
                    x: geometry.x.floor() as i32,
                    y: geometry.y.floor() as i32,
                    width: (geometry.width.ceil() as i32).max(0),
                    height: (geometry.height.ceil() as i32).max(0),
                },
                shape: morf_value::region::Shape::Box,
                params: morf_value::region::ShapeParams {
                    radii,
                    ..morf_value::region::ShapeParams::default()
                },
                ..Region::default()
            })
            .collect();
        // What is *sent* is the previous frame's shapes, not this frame's.
        //
        // We do not own the commit. Mesa's Vulkan display queue attaches and
        // commits the buffer on its own thread, at its own pace, and repeats a
        // buffer when it has nothing newer — so a region set here lands on
        // whichever commit happens next, which may carry a buffer older than
        // the geometry it was derived from. There is no pairing to rely on.
        //
        // Which direction that error falls in is not symmetric. A blur that
        // trails the shape by a frame is what a blur does; a blur that arrives
        // before the thing casting it is wrong in a way that reads instantly as
        // the effect predicting the motion. So the region is deliberately one
        // frame behind: it can only ever lag, and lag is the physical answer.
        let previous = cache
            .map(|cached| std::mem::take(&mut cached.backdrop))
            .unwrap_or_default();
        if previous != shapes && !previous.is_empty() {
            let rectangles = morf_value::region::build_scaled(
                width,
                height,
                &previous,
                morf_value::region::COVERED_EDGE_GRID,
            )
            .map_err(|error| error.to_string())?;
            client
                .set_layer_backdrop_region(layer, Some(&rectangles))
                .map_err(|error| error.to_string())?;
            pending_state = true;
        }
        backdrop = shapes;
    }

    split.mark("backdrop region");
    if !client.has_window(window_id) {
        return Err("layer surface disappeared while painting".to_owned());
    }
    let render = |renderer: &mut RenderEngine<WgpuBackend>| {
        let declare = !renderer.backend_mut().declares_damage();
        let overlays: Vec<_> = cover
            .iter()
            .map(|(laid, conceals)| Overlay {
                root: laid.root,
                layout: &laid.layout,
                conceals: *conceals,
            })
            .chain(band_overlay(band.as_ref()))
            .collect();
        renderer.render_over(&scene, &layout, &overlays, scale_120, |damage| {
            if damage.is_empty() {
                return;
            }
            client.request_frame(window_id);
            if !declare {
                return;
            }
            for rect in damage {
                client.damage(
                    window_id,
                    rect.x as i32,
                    rect.y as i32,
                    rect.width as i32,
                    rect.height as i32,
                );
            }
        })
    };
    // A device lost during this frame is replaced and the frame drawn again
    // on the new one, in full.
    let damage = match render(renderer) {
        Err(_) if crate::paint::recover::recover_lost_device(runtime, renderer, &what)? => {
            render(renderer)
        }
        rendered => rendered,
    }
    .map_err(|error| error.to_string())?;
    split.mark("render");
    // What the frame repainted, beside how long it took: the one number that
    // says whether a change cost its own area or the whole surface.
    if frame_log_wanted() && !damage.is_empty() {
        let area: u64 = damage
            .iter()
            .map(|rect| u64::from(rect.width) * u64::from(rect.height))
            .sum();
        // With `MORF_PROFILE=frame_split`, where: the node that keeps a shell drawing
        // is found from the rectangle it repaints.
        let rects = if split.on {
            let listed = damage
                .iter()
                .take(4)
                .map(|rect| format!("{}x{}+{}+{}", rect.width, rect.height, rect.x, rect.y))
                .collect::<Vec<_>>()
                .join(" ");
            format!(": {listed}")
        } else {
            String::new()
        };
        eprintln!(
            "{} layer {layer} damaged {area} px in {} rect(s){rects}",
            crate::paint::wake_plan::stamp(),
            damage.len()
        );
    }
    if layer != morf_app::PRIMARY_LAYER && fresh && !runtime.has_motion() {
        renderer
            .backend_mut()
            .warm_hidden_text(&scene, &layout, root, scale_120);
        split.mark("warm hidden text");
    }
    drop(scene);
    runtime.sync_images(&layout, renderer.backend_mut().image_cache());
    runtime.observe_layout_with(&layout, fresh);
    split.mark("observe layout");
    if damage.is_empty() {
        let layout_moved = runtime.scene().layout_revision_of(root) != revision;
        let needs_tick = was_mapped
            && client.frame_wait(window_id).is_none()
            && (layout_moved || runtime.has_motion() || animating);
        if needs_tick {
            client.request_frame(window_id);
            client.commit(window_id);
        } else if pending_state {
            client.commit(window_id);
        }
    }
    split.finish();
    Ok(CachedLayout {
        painted: (!renderer.backend_mut().last_frame_skipped()).then_some(painted),
        layout,
        revision,
        size: (width, height),
        scale_120,
        input,
        input_paint,
        backdrop,
        keyboard_focus: config.keyboard_focus.clone(),
        band,
    })
}

/// Paints one configured layer surface into its own renderer.
pub fn paint_layer_surface(
    runtime: &mut Runtime,
    client: &dyn Backend,
    surface: &mut Window,
    text: Option<&mut morf_text::TextSystem>,
    animating: bool,
) -> Result<bool, String> {
    let _stage = morf_lua::profile::stage(morf_lua::profile::Stage::Paint);
    if let Some(text) = text {
        super::lay_out_layer_surface(runtime, text, client, surface)?;
        return Ok(true);
    }
    let Some(renderer) = &mut surface.renderer else {
        return Ok(false);
    };
    let layer = window_layer_id(surface.id);
    let window_id = WindowId::Layer(layer);
    let config = surface
        .layer_config
        .clone()
        .ok_or_else(|| "layer surface lost its configuration".to_owned())?;
    let size = client
        .layer_logical_size(layer)
        .unwrap_or((surface.width, surface.height));
    let scale_120 = client.layer_scale_120(layer).unwrap_or(120);
    let (revision, paint_stamp) = {
        let scene = runtime.scene();
        (
            scene.layout_revision_of(surface.root),
            scene
                .paint_stamp(surface.root)
                .map_err(|error| error.to_string())?,
        )
    };
    if !surface.needs_paint
        && !animating
        && let Some(cached) = &surface.layout
        && cached.painted == Some(paint_stamp)
        && cached.still_valid(revision, size, scale_120)
        && cached.keyboard_focus == config.keyboard_focus
    {
        if runtime.has_motion() && client.frame_wait(window_id).is_none() {
            client.request_frame(window_id);
            client.commit(window_id);
        }
        return Ok(false);
    }
    surface.needs_paint = false;
    let painted = paint_layer(
        runtime,
        renderer,
        client,
        layer,
        surface.root,
        &config,
        surface.layout.as_mut(),
        None,
        animating,
    )?;
    let skipped = renderer.backend_mut().take_skipped();
    surface.skipped = skipped;
    if skipped {
        surface.needs_paint = true;
        if client.frame_wait(window_id).is_none() {
            client.request_frame(window_id);
        }
        client.commit(window_id);
    }
    surface.needs_paint |= runtime.scene().layout_revision_of(surface.root) != painted.revision;
    surface.layout = Some(painted);
    Ok(!skipped)
}

/// Stands in the input cache for "the configured mask, already sent".
///
/// A configured mask is not built from layout, so there is no rectangle list to
/// compare; what the cache needs is only something that is equal to itself and
/// unequal to any real region. The negative extent cannot arise from geometry,
/// which is floored and ceiled from a non-negative rectangle.
pub const MASK_SENTINEL: InputRect = InputRect {
    x: i32::MIN,
    y: i32::MIN,
    width: -1,
    height: -1,
};

/// Hands the compositor where the layer takes the pointer: the configured
/// mask, or the live geometry of its interactive items, and the engine's
/// reload-error band (`band`) over either. Sent only when it differs from
/// what `cache` says was sent last.
pub fn send_input_region(
    scene: &morf_scene::Scene,
    layout: &morf_layout::Layout,
    client: &dyn Backend,
    layer: u64,
    config: &LayerSurfaceConfig,
    cache: Option<&CachedLayout>,
    (stamp, band): (Option<u64>, Option<InputRect>),
) -> Result<(Vec<InputRect>, u64), String> {
    let (input, derived_at, _) = send_input_region_tracked(
        scene,
        layout,
        client,
        layer,
        config,
        cache,
        (stamp, band, stamp.is_some()),
    )?;
    Ok((input, derived_at))
}

pub(crate) fn send_input_region_tracked(
    scene: &morf_scene::Scene,
    layout: &morf_layout::Layout,
    client: &dyn Backend,
    layer: u64,
    config: &LayerSurfaceConfig,
    cache: Option<&CachedLayout>,
    (stamp, band, reuse_layout): (Option<u64>, Option<InputRect>, bool),
) -> Result<(Vec<InputRect>, u64, bool), String> {
    if reuse_layout
        && let (Some(stamp), Some(cached)) = (stamp, cache)
        && config.input_regions.is_none()
        && cached.input_paint == stamp
        && band_input(cached.band.as_ref()) == band
    {
        return Ok((cached.input.clone(), stamp, false));
    }
    let derived_at = stamp.unwrap_or(u64::MAX);
    let mut changed = false;
    let input = if let Some(regions) = &config.input_regions {
        let input = std::iter::once(MASK_SENTINEL)
            .chain(band)
            .collect::<Vec<_>>();
        if cache.is_none_or(|cached| cached.input != input) {
            let mut regions = regions.clone();
            regions.extend(band.map(band_region));
            client
                .set_layer_composed_input_region(layer, &regions)
                .map_err(|error| error.to_string())?;
            changed = true;
        }
        input
    } else {
        let input = layout
            .input_geometry(scene)
            .map_err(|error| error.to_string())?
            .into_iter()
            .map(|geometry| {
                let left = geometry.x.floor() as i32;
                let top = geometry.y.floor() as i32;
                let right = (geometry.x + geometry.width).ceil() as i32;
                let bottom = (geometry.y + geometry.height).ceil() as i32;
                InputRect {
                    x: left,
                    y: top,
                    width: right - left,
                    height: bottom - top,
                }
            })
            .chain(band)
            .collect::<Vec<_>>();
        if cache.is_none_or(|cached| cached.input != input) {
            client.set_input_region(WindowId::Layer(layer), Some(&input));
            changed = true;
        }
        input
    };
    Ok((input, derived_at, changed))
}
