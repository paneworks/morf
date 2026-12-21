use crate::SdfFieldInstance;
use morf_image::ImageCache;
use morf_text::{RasterContent, TextSystem};
use morf_value::present::BufferSink;
use raw_window_handle::{HasDisplayHandle, HasWindowHandle};
use std::collections::HashMap;

mod device;
mod pipeline_cache;
mod recover;
mod settings;
mod shared_pipelines;

pub(crate) use device::ready;
use device::{SharedDevice, device_for, shared_instance};
pub use device::{lose_devices, opened_device_count, prewarm_device};
pub(crate) use shared_pipelines::SharedPipelines;

/// How many buffers a surface presents through at most
/// (`MORF_PRESENT=buffers` overrides it). A compositor holds the buffer it
/// shows, the one committed after it, and -- until the GPU work that read it
/// has finished -- the one before; on a busy GPU that one lingers. A fourth
/// leaves one to draw into.
fn ring_buffers() -> usize {
    morf_value::env::flags("MORF_PRESENT")
        .parsed("buffers")
        .filter(|count| (1..=8).contains(count))
        .unwrap_or(4)
}

use wgpu::util::DeviceExt;

use super::{backend_types::*, field_pass::*, glyphs::*, pipelines::*, targets::*};

impl WgpuBackend {
    /// Selects a Vulkan or GLES adapter and creates an offscreen render target.
    pub async fn new(width: u32, height: u32) -> Result<Self, GpuError> {
        Self::initialize(shared_instance(), None, width, height).await
    }

    /// Creates a renderer presenting to an owned native window target.
    ///
    /// `sink` is the window's own way of showing dmabufs, when its backend
    /// has one (or why not): then the frames are presented through buffers
    /// of this engine's own (`present`), and a frame costs what it changed.
    /// Without one, or a device that cannot, the window gets a swapchain.
    /// `MORF_PRESENT=swapchain` asks for the swapchain.
    pub async fn new_surface<T>(
        window: T,
        sink: Result<Box<dyn BufferSink>, String>,
        width: u32,
        height: u32,
    ) -> Result<Self, GpuError>
    where
        T: HasWindowHandle + HasDisplayHandle + Send + Sync + 'static,
    {
        let instance = shared_instance();
        let wanted = !morf_value::env::flags("MORF_PRESENT").has("swapchain");
        let mut reusable: Option<SharedDevice> = None;
        let linked: Result<(), String> = match sink {
            Ok(sink) if wanted => {
                let shared = device_for(&instance, None).await?;
                match super::present_link::BufferLink::connect(
                    &shared.device,
                    shared.dmabuf.as_ref(),
                    sink,
                ) {
                    Ok(link) => {
                        drop(window);
                        let mut backend = Self::build(shared, None, width, height)?;
                        backend.hdr = super::hdr::HdrRequest::from_env();
                        backend.attach_link(link);
                        backend.set_output_depth(super::depth::OutputDepth::from_env());
                        return Ok(backend);
                    }
                    Err(error) => {
                        reusable = Some(shared);
                        Err(error)
                    }
                }
            }
            Ok(_) => Err("MORF_PRESENT=swapchain".to_owned()),
            Err(error) => Err(error),
        };
        if let Err(error) = linked
            && morf_value::env::log("gpu")
        {
            eprintln!("morf: gpu: presenting through the swapchain: {error}");
        }
        let surface = instance
            .create_surface(window)
            .map_err(|error| GpuError::Surface(format!("could not create GPU surface: {error}")))?;
        let shared = match reusable {
            Some(shared) if shared.adapter.is_surface_supported(&surface) => shared,
            _ => device_for(&instance, Some(&surface)).await?,
        };
        let mut backend = Self::build(shared, Some(surface), width, height)?;
        backend.hdr = super::hdr::HdrRequest::from_env();
        backend.set_output_depth(super::depth::OutputDepth::from_env());
        Ok(backend)
    }

    pub(crate) fn attach_sink(&mut self, sink: Box<dyn BufferSink>) -> Result<(), String> {
        let link =
            super::present_link::BufferLink::connect(&self.device, self.dmabuf.as_ref(), sink)?;
        self.attach_link(link);
        Ok(())
    }

    fn attach_link(&mut self, link: super::present_link::BufferLink) {
        self.buffers = Some(super::present::BufferRing::new(
            &self.device,
            &self.shared,
            &self.texture,
            ring_buffers(),
            Some(link),
            (self.present, self.transfer()),
        ));
        self.select_depth();
    }

    pub(crate) async fn initialize(
        instance: wgpu::Instance,
        surface: Option<wgpu::Surface<'static>>,
        width: u32,
        height: u32,
    ) -> Result<Self, GpuError> {
        let started = std::time::Instant::now();
        let opened_before = opened_device_count();
        let shared = device_for(&instance, surface.as_ref()).await?;
        let device_ready = started.elapsed();
        let backend = Self::build(shared, surface, width, height)?;
        // `MORF_LOG=gpu`: what bringing a backend up cost, and how much of
        // it was the device.
        if morf_value::env::log("gpu") {
            eprintln!(
                "morf: gpu: backend {}x{} ready in {:.1} ms; device {} in {:.1} ms",
                width,
                height,
                started.elapsed().as_secs_f64() * 1000.0,
                if opened_device_count() > opened_before {
                    "opened"
                } else {
                    "shared"
                },
                device_ready.as_secs_f64() * 1000.0
            );
        }
        Ok(backend)
    }

    /// A backend drawing with `shared`, into `surface` or offscreen.
    pub(crate) fn build(
        shared: SharedDevice,
        surface: Option<wgpu::Surface<'static>>,
        width: u32,
        height: u32,
    ) -> Result<Self, GpuError> {
        let SharedDevice {
            adapter,
            device,
            queue,
            dmabuf,
            lcd_supported,
            lost,
            pipelines,
            glyph_fields,
        } = shared;
        let adapter_info = adapter.get_info();
        let viewport = [width.max(1) as f32, height.max(1) as f32, 0.0, 0.0];
        let viewport_buffer = device.create_buffer_init(&wgpu::util::BufferInitDescriptor {
            label: Some("morf viewport"),
            contents: bytemuck::cast_slice(&viewport),
            usage: wgpu::BufferUsages::UNIFORM | wgpu::BufferUsages::COPY_DST,
        });
        let viewport_bind_group = device.create_bind_group(&wgpu::BindGroupDescriptor {
            label: Some("morf viewport bind group"),
            layout: &pipelines.viewport_layout,
            entries: &[wgpu::BindGroupEntry {
                binding: 0,
                resource: viewport_buffer.as_entire_binding(),
            }],
        });
        let space = super::Space::default();
        let format = super::target_format(space);
        let glyph_layout = pipelines.glyph_layout.clone();
        let glyph_sampler = pipelines.glyph_sampler.clone();
        let nearest_sampler = pipelines.nearest_sampler.clone();
        let glyph_mask_atlas =
            GlyphAtlas::new(&device, &glyph_layout, &glyph_sampler, RasterContent::Mask);
        let glyph_color_atlas =
            GlyphAtlas::new(&device, &glyph_layout, &glyph_sampler, RasterContent::Color);
        let blur_layout = pipelines.blur_layout.clone();
        let blur_sampler = pipelines.blur_sampler.clone();
        let glyph_capacity = 1;
        let glyph_buffer = create_glyph_buffer(&device, glyph_capacity);
        let texture_capacity = 1;
        let texture_buffer = create_instance_buffer_for::<GlyphInstance>(
            &device,
            texture_capacity,
            "morf texture instances",
        );
        let field_layout = pipelines.field_layout.clone();
        let field_shader_layout = pipelines.field_shader_layout.clone();
        let field_shader_default = create_shader_bind_group(
            &device,
            &field_shader_layout,
            &create_shader_uniform_buffer(&device, morf_value::shader_abi::HEADER_BYTES),
        );
        let field_capacity = 1;
        let field_buffer = create_instance_buffer_for::<SdfFieldInstance>(
            &device,
            field_capacity,
            "morf field instances",
        );
        let field_gather_buffer = create_instance_buffer_for::<SdfFieldInstance>(
            &device,
            field_capacity,
            "morf gathered field instances",
        );
        let field_layer_capacity = 1;
        let field_layer_buffer = create_field_layer_buffer(&device, field_layer_capacity);
        let field_material_capacity = 1;
        let field_material_buffer = create_field_material_buffer(&device, field_material_capacity);
        let field_outline_capacity = 1;
        let field_outline_buffer = create_field_outline_buffer(&device, field_outline_capacity);
        let field_bind_group = create_field_bind_group(
            &device,
            &field_layout,
            &viewport_buffer,
            &field_layer_buffer,
            &field_material_buffer,
            &field_outline_buffer,
        );
        let (texture, view) = create_target(&device, width, height, format);
        let surface = surface
            .map(|surface| {
                create_surface_state(
                    &device,
                    &pipelines,
                    &adapter,
                    surface,
                    &composite_view(&texture),
                    width,
                    height,
                )
            })
            .transpose()?;
        let profile = super::profile::GpuProfile::new(&device, &queue);
        Ok(Self {
            device,
            queue,
            shared: pipelines,
            space,
            depth: super::depth::OutputDepth::Eight,
            present: super::depth::PresentFormat::Eight,
            hdr: super::hdr::HdrRequest::default(),
            encoding: morf_value::present::Encoding::Srgb,
            registered: Vec::new(),
            shape_source: None,
            shape_pipeline: None,
            clear_pipeline: std::sync::OnceLock::new(),
            viewport_buffer,
            viewport_bind_group,
            glyph_pipeline: std::sync::OnceLock::new(),
            mask_pipeline: None,
            lcd_supported,
            subpixel: None,
            lcd_pipeline: None,
            opaque_surface: false,
            glyph_layout,
            glyph_sampler,
            nearest_sampler,
            glyph_mask_atlas,
            glyph_color_atlas,
            kept_text: Default::default(),
            kept_fields: Default::default(),
            warmed_text: std::collections::HashMap::new(),
            text_warmup: super::warm::TextWarmup::default(),
            blur_pipeline: std::sync::OnceLock::new(),
            blur_layout,
            blur_sampler,
            glyph_buffer,
            glyph_capacity,
            texture_buffer,
            texture_capacity,
            field_pipeline: std::sync::OnceLock::new(),
            field_variants: Default::default(),
            field_layout,
            field_buffer,
            field_capacity,
            field_gather_buffer,
            field_gather_capacity: field_capacity,
            field_gather_wanted: 0,
            field_layer_buffer,
            field_layer_capacity,
            field_material_buffer,
            field_material_capacity,
            field_outline_capacity,
            field_outline_buffer,
            field_bind_group,
            field_shader_layout,
            field_shader_default,
            shaders: HashMap::new(),
            effect_shaders: HashMap::new(),
            shader_instances: HashMap::new(),
            shader_frame: 0,
            elapsed: 0.0,
            images: ImageCache::default(),
            image_textures: HashMap::new(),
            path_textures: HashMap::new(),
            path_outlines: Default::default(),
            layer_pool: Default::default(),
            backdrops: Default::default(),
            text: TextSystem::with_field_cache(glyph_fields),
            drawings: morf_vector::svg::SvgOutlines::new(),
            texture,
            view,
            surface,
            buffers: None,
            skipped: false,
            profile,
            draw_stats: DrawStats::default(),
            width: width.max(1),
            height: height.max(1),
            info: GpuInfo {
                name: adapter_info.name,
                backend: adapter_info.backend,
                vendor: adapter_info.vendor,
                device: adapter_info.device,
                software: adapter_info.device_type == wgpu::DeviceType::Cpu,
                dmabuf: dmabuf.is_some(),
            },
            dmabuf,
            external_textures: HashMap::new(),
            pending_exports: HashMap::new(),
            lost,
        })
    }

    /// Whether the GPU device this backend draws with was lost.
    ///
    /// A lost device runs nothing again, so every frame fails from then on
    /// until [`WgpuBackend::recover`] moves the backend to a fresh one.
    pub fn device_lost(&self) -> bool {
        self.lost.load(std::sync::atomic::Ordering::Acquire)
    }
}
