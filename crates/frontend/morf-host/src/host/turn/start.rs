//! A host's start: the shell's own surface and its first configure, what it
//! paints with, the first frame and the other windows.

use morf_app::{Backend, Event, PRIMARY_LAYER, WindowId, WindowKind};
use morf_desktop::Desktop;
use morf_lua::Runtime;
use morf_paint::RenderEngine;
use morf_text::TextSystem;
use std::time::{Duration, Instant};

use crate::host::desktop::apply_service_requests;
use crate::host::windows::Windows;
use crate::paint::painter::Painter;
use crate::paint::render_target::surface_backend;
use crate::{
    host::actions::*, host::layers::*, host::surfaces::*, paint::backdrop::*, paint::pacing::*,
    paint::*, process::services::refresh_idle_timeouts,
};

use super::{FrameAccounting, Host, slow};

/// How a host starts.
pub struct StartOptions {
    /// The output's name: where the shell's surfaces go, and what its log
    /// lines say.
    pub name: String,
    /// Paint with the GPU; without, every window is laid out and never drawn.
    pub gpu: bool,
    /// Tell the configuration what the backend, the desktop and the GPU can
    /// do (`morf.capabilities`). A runner that says it itself leaves it off.
    pub publish_capabilities: bool,
    /// A shell drawn over the whole desktop rather than on one output.
    pub desktop_canvas: bool,
    /// Say on stderr when a stage holds the output longer than a person
    /// notices (`MORF_PROFILE=slow`).
    pub report_slow: bool,
    /// Whether this host owns a primary layer surface (false for `morf app`).
    pub has_primary: bool,
}

/// What came before the shell's surface was first configured, for the
/// runner to know: where the pointer already was.
pub struct FirstFrame {
    pub early_pointer: Option<(WindowId, f64, f64)>,
}

impl Host {
    /// Starts a host for a loaded configuration on `backend`: opens the
    /// shell's own surface when the backend has not (the Wayland client opens
    /// it as it connects), waits for its first configure, paints the first
    /// frame and opens the other windows the configuration declared.
    pub fn start(
        runtime: &mut Runtime,
        backend: Box<dyn Backend>,
        mut desktop: Box<dyn Desktop>,
        options: StartOptions,
    ) -> Result<Self, String> {
        let name = options.name;
        let has_primary = options.has_primary;
        let mut backend = dense(runtime, backend);
        let options_report = options.report_slow;
        let layer_config = runtime.layer_surface_config();
        backend.set_waker(crate::host::desktop::loop_wakeup());
        refresh_idle_timeouts(runtime, &mut *desktop);

        let (first, painter, primary_root, layout, clock, clock_second) = if has_primary {
            primary_surface_root(runtime)?;
            let mut config = runtime_bar_config(&layer_config, &name)?;
            if options.desktop_canvas {
                config.output = None;
            }
            if !backend.has_window(WindowId::Layer(PRIMARY_LAYER)) {
                backend.open(WindowId::Layer(PRIMARY_LAYER), WindowKind::Layer(config))?;
            } else if runtime.density() != morf_value::density::Density::Compositor {
                backend.set_layer_geometry(PRIMARY_LAYER, &config)?;
            } else {
                backend.adopt_layer(PRIMARY_LAYER, config);
            }
            open_reserve_layers(&mut *backend, &layer_config, &name)?;
            open_backdrop_layer(&mut *backend, &layer_config, &name)?;
            let configuring = Instant::now();
            let first = wait_for_configure(&mut *backend)?;
            slow(
                options_report,
                &name,
                "waiting for the compositor's first configure",
                configuring,
            );

            let gpu = Instant::now();
            let mut painter = if options.gpu {
                let (width, height) = backend.physical_size();
                let target = backend
                    .render_target(WindowId::Layer(PRIMARY_LAYER))
                    .ok_or_else(|| "the primary surface is gone".to_owned())?;
                let renderer =
                    surface_backend(target, width, height).map_err(|error| error.to_string())?;
                Painter::Gpu(Box::new(RenderEngine::new(renderer)))
            } else {
                Painter::Layout(Box::new(TextSystem::new()))
            };
            if options.publish_capabilities {
                let mut capabilities = capabilities_of(&*backend, &*desktop, &mut painter);
                if options.desktop_canvas {
                    for (key, value) in &mut capabilities {
                        if key == "desktop_canvas" {
                            *value = "true".to_owned();
                        }
                    }
                }
                runtime.set_capabilities(&capabilities);
            }
            slow(options_report, &name, "starting the GPU", gpu);
            if let Some(renderer) = painter.gpu() {
                let shaders = Instant::now();
                crate::host::run::register_shaders(runtime, renderer)?;
                slow(options_report, &name, "building shaders", shaders);
            }
            let clock_second = super::steps::unix_second();
            let clock = clock_text();
            runtime
                .update_clock(&clock)
                .map_err(|error| error.to_string())?;
            apply_parent_transitions(runtime, &mut painter, &*backend)?;
            let primary_root = primary_surface_root(runtime)?;
            let painting = Instant::now();
            let layout = paint(
                runtime,
                &mut painter,
                &*backend,
                primary_root,
                None,
                None,
                runtime.shaders_animate(),
            )?;
            slow(options_report, &name, "the first frame", painting);
            (first, painter, primary_root, layout, clock, clock_second)
        } else {
            let mut painter = if options.gpu {
                Painter::GpuNoPrimary(None)
            } else {
                Painter::Layout(Box::new(TextSystem::new()))
            };
            if options.publish_capabilities {
                let mut capabilities = capabilities_of(&*backend, &*desktop, &mut painter);
                if options.desktop_canvas {
                    for (key, value) in &mut capabilities {
                        if key == "desktop_canvas" {
                            *value = "true".to_owned();
                        }
                    }
                }
                runtime.set_capabilities(&capabilities);
            }
            let primary_root = primary_surface_root(runtime)
                .unwrap_or_else(|_| morf_scene::NodeHandle::from_bits(0));
            let (clock, clock_second) = if runtime.clock_precision().is_some() {
                let sec = super::steps::unix_second();
                let c = clock_text();
                runtime
                    .update_clock(&c)
                    .map_err(|error| error.to_string())?;
                (c, sec)
            } else {
                (String::new(), i64::MIN)
            };
            (
                FirstFrame {
                    early_pointer: None,
                },
                painter,
                primary_root,
                CachedLayout::uncached(morf_layout::Layout::default()),
                clock,
                clock_second,
            )
        };
        let animating_shaders = runtime.shaders_animate();
        let started = Instant::now();
        let windows_opening = Instant::now();
        let mut windows = Windows::default();
        runtime.take_window_surface_change();
        runtime.take_layer_surface_change();
        if has_primary {
            apply_backdrop(&mut *backend, &runtime.layer_surface_config(), &name);
        }
        let _ = sync_window_surfaces(runtime, &mut *backend, &mut windows, &name)?;
        apply_service_requests(runtime, &mut *backend, &mut *desktop);
        slow(
            options_report,
            &name,
            "opening the other surfaces",
            windows_opening,
        );

        let state = SurfaceEventState {
            has_primary,
            layout,
            primary_root,
            windows,
            animating_shaders,
            last_frame: None,
            primary_last_frame: None,
            pacer: FramePacer::new(),
            refresh: Duration::from_micros(16_667),
            input: PointerInput {
                pointer: first.early_pointer,
                ..PointerInput::default()
            },
            drag: None,
            primary_deferred: false,
            primary_skipped: false,
            keyboard_changes: Vec::new(),
            fallback_tick: None,
            forced_paint: None,
            transform: crate::paint::cover::transform_of(backend.outputs(), &name),
            turning: None,
            painter,
        };
        Ok(Self {
            native_contacts: Default::default(),
            primary_configured: has_primary,
            name,
            backend,
            desktop,
            pending_desktop: std::collections::VecDeque::new(),
            pending_toplevels_changed: false,
            state,
            reserve: layer_config.reserve,
            clock,
            clock_second,
            started,
            a11y: crate::a11y::surface::A11ySurfaces::default(),
            layout_complaint: super::LayoutComplaint::default(),
            frame_accounting: FrameAccounting::default(),
            motion_reported: None,
            jit_logged: None,
            follow_up: true,
            runtime_generation: 1,
            pending_streak: 0,
            services_rang: false,
            alarm_rings: 0,
            containment_repaint: false,
            report_slow: options_report,
            retired: None,
            last_input: None,
        })
    }

    /// Hands the host a new connection after [`super::Turn::Recreate`]: a
    /// new surface, so a new renderer, and every window opened again.
    pub fn replace_backend(
        &mut self,
        runtime: &mut Runtime,
        backend: Box<dyn Backend>,
        desktop: Box<dyn Desktop>,
    ) -> Result<(), String> {
        self.primary_configured = false;
        self.native_contacts.new_connection();
        let mut backend = dense(runtime, backend);
        if self.state.has_primary {
            let config = runtime_bar_config(&runtime.layer_surface_config(), &self.name)?;
            if runtime.density() != morf_value::density::Density::Compositor {
                backend.set_layer_geometry(PRIMARY_LAYER, &config)?;
            } else {
                backend.adopt_layer(PRIMARY_LAYER, config);
            }
            if self.state.painter.gpu().is_some() {
                let (width, height) = backend.physical_size();
                let target = backend
                    .render_target(WindowId::Layer(PRIMARY_LAYER))
                    .ok_or_else(|| "the primary surface is gone".to_owned())?;
                let renderer =
                    surface_backend(target, width, height).map_err(|error| error.to_string())?;
                self.state.painter = Painter::Gpu(Box::new(RenderEngine::new(renderer)));
                if let Some(renderer) = self.state.painter.gpu() {
                    crate::host::run::register_shaders(runtime, renderer)?;
                }
            }
        }
        self.state.windows.clear();
        self.pending_desktop.clear();
        self.pending_toplevels_changed = false;
        backend.set_waker(crate::host::desktop::loop_wakeup());
        self.backend = backend;
        self.desktop = desktop;
        refresh_idle_timeouts(runtime, &mut *self.desktop);
        self.reserve = runtime.layer_surface_config().reserve;
        Ok(())
    }
}

/// Waits for the shell's surface's first configure, keeping where the
/// pointer went meanwhile.
fn wait_for_configure(backend: &mut dyn Backend) -> Result<FirstFrame, String> {
    let mut early_pointer = None;
    loop {
        let came = backend.dispatch(None)?;
        let mut any = false;
        while let Some(event) = backend.next_event() {
            any = true;
            match event {
                Event::Configure { id, .. } if id == PRIMARY_LAYER => {
                    return Ok(FirstFrame { early_pointer });
                }
                Event::Closed { id } if id == PRIMARY_LAYER => {
                    return Err(crate::process::supervisor::SURFACE_CLOSED.to_owned());
                }
                Event::PointerMotion { surface, x, y } => {
                    early_pointer = Some((surface, x, y));
                }
                Event::PointerLeave { surface }
                    if early_pointer.is_some_and(|(role, _, _)| role == surface) =>
                {
                    early_pointer = None;
                }
                _ => {}
            }
        }
        // A backend that has nothing more to send (headless) will never
        // configure the surface: say so rather than wait forever.
        if !came && !any {
            return Err("the shell's surface was never configured".to_owned());
        }
    }
}

/// What this output can do, as name = value pairs.
///
/// Booleans for the protocols, because "is there screencopy here" is the
/// question; strings for the GPU, because "which one" is.
fn capabilities_of(
    client: &dyn Backend,
    desktop: &dyn Desktop,
    painter: &mut Painter,
) -> Vec<(String, String)> {
    let can = desktop.capabilities();
    let info = painter
        .gpu()
        .map(|renderer| renderer.backend_mut().info().clone());
    let mut list = vec![
        (
            "gpu".to_owned(),
            info.as_ref()
                .map_or("none".to_owned(), |info| info.name.clone()),
        ),
        (
            "gpu_backend".to_owned(),
            info.as_ref()
                .map_or("none".to_owned(), |info| format!("{:?}", info.backend)),
        ),
        (
            "scale_120".to_owned(),
            client.primary_scale_120().to_string(),
        ),
    ];
    for (name, supported) in [
        ("desktop_canvas", false),
        ("layer_shell", client.supports_layer_shell()),
        ("layer_surfaces", client.supports_layer_surfaces()),
        ("clipboard", client.supports_clipboard()),
        ("drag_and_drop", client.supports_drag_and_drop()),
        ("virtual_keyboard", client.supports_virtual_keyboard()),
        ("input_method", client.supports_input_method()),
        ("text_input", client.supports_text_input()),
        ("backdrop_blur", client.supports_backdrop_blur()),
        ("idle_inhibit", client.supports_idle_inhibit()),
    ] {
        list.push((name.to_owned(), supported.to_string()));
    }
    // HDR: whether the compositor can be told a frame is PQ or scRGB, and
    // which of the two (`MORF_HDR=1` uses them).
    let color = client.color_support();
    list.push(("hdr".to_owned(), color.hdr().to_string()));
    let transfers = color.transfer_names().join(",");
    let transfers = if transfers.is_empty() {
        "none".to_owned()
    } else {
        transfers
    };
    list.push(("hdr_transfer".to_owned(), transfers));
    // A dmabuf capture needs the GPU's half too.
    let gpu_dmabuf = info.as_ref().is_some_and(|info| info.dmabuf);
    for (name, supported) in can.named() {
        let supported = supported && (name != "dmabuf_capture" || gpu_dmabuf);
        list.push((name.to_owned(), supported.to_string()));
    }
    list
}

/// `backend`, seen in morf's pixels at the density the configuration asked
/// for (converting nothing while that is the compositor's).
fn dense(runtime: &Runtime, backend: Box<dyn Backend>) -> Box<morf_app::Dense> {
    Box::new(morf_app::Dense::new(backend, runtime.density()))
}
