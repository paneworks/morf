use morf_image::ImageCache;
use morf_text::TextSystem;
use std::collections::HashMap;
use std::error::Error as StdError;
use std::fmt;
use std::sync::{Arc, OnceLock};

use super::{glyphs::*, targets::*, textures::*};

/// Adapter selected for the wgpu renderer.
/// A published GPU texture: the texture, its size, and its bind group, made
/// once because the texture never changes size or format.
pub(crate) struct ExternalTexture {
    pub(crate) texture: wgpu::Texture,
    pub(crate) size: (u32, u32),
    pub(crate) bind_group: wgpu::BindGroup,
    /// A frame this renderer drew (`WgpuBackend::snapshot`): premultiplied
    /// and in the target's own space, so composited as a layer is rather
    /// than decoded as a picture.
    pub(crate) drawn: bool,
    /// The exported image behind a capture, kept for as long as it shows.
    pub(crate) _export: Option<crate::gpu::dmabuf::DmabufImage>,
}

#[derive(Clone, Debug, Eq, PartialEq)]
pub struct GpuInfo {
    /// Human-readable driver adapter name.
    pub name: String,
    /// Active wgpu backend.
    pub backend: wgpu::Backend,
    /// PCI vendor identifier when available.
    pub vendor: u32,
    /// PCI device identifier when available.
    pub device: u32,
    /// Whether the adapter is a renderer that draws on the processor.
    pub software: bool,
    /// Whether this device can export images as dmabufs, for zero-copy
    /// capture. False on GLES, and on a Vulkan driver without the extensions.
    pub dmabuf: bool,
}

/// wgpu initialization or submission failure, each kind with its message.
#[derive(Clone, Debug, Eq, PartialEq)]
pub enum GpuError {
    /// The driver lost the device; the backend has to be opened again.
    DeviceLost(String),
    /// A shader or pipeline was refused or could not be built.
    Pipeline(String),
    /// The window surface could not be made or would not hand out a frame.
    Surface(String),
    /// No adapter, format or mode this renderer can use.
    Unsupported(String),
    /// Anything else.
    Other(String),
}

impl GpuError {
    pub fn message(&self) -> &str {
        match self {
            Self::DeviceLost(message)
            | Self::Pipeline(message)
            | Self::Surface(message)
            | Self::Unsupported(message)
            | Self::Other(message) => message,
        }
    }

    pub fn is_device_lost(&self) -> bool {
        matches!(self, Self::DeviceLost(_))
    }
}

impl fmt::Display for GpuError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.write_str(self.message())
    }
}

impl StdError for GpuError {}

/// wgpu SDF renderer targeting a persistent texture.
/// Everything the host knows about one shader when it registers it.
///
/// A struct rather than nine arguments: the surface grew a field per section of
/// the coverage plan, and a call site with nine positional booleans and slices
/// is a call site nobody can read.
pub struct ShaderRegistration<'a> {
    /// Hash of the generated WGSL, which is what a node carries.
    pub program: u64,
    /// The fragment or material shader, if there is one.
    pub wgsl: Option<&'a str>,
    /// The vertex displacement, if there is one.
    pub vertex: Option<&'a str>,
    /// Byte offset of each parameter in the uniform block.
    pub offsets: &'a [u32],
    pub uniform_size: u32,
    /// Whether the shader decides its own coverage.
    pub owns_coverage: bool,
    /// Whether it reads what is underneath, and so runs in the composite pass.
    pub effect: bool,
    /// Image paths for the textures it declared, in binding order.
    pub textures: &'a [String],
    /// Element counts for the data blocks it declared, in binding order.
    pub data: &'a [(String, u32)],
}

/// One registered shader: its pipeline, and how to lay out what a node gives it.
///
/// Only what every node wearing it shares. The buffers its parameters and data
/// go in are a node's own (`ShaderInstance`): every write to one lands before
/// the frame's commands run, so a buffer shared between nodes would draw all of
/// them with whichever node was written last.
pub(crate) struct ShaderProgram {
    pub(crate) pipeline: wgpu::RenderPipeline,
    /// Byte offsets of each parameter, from the compiler, so the host and the
    /// shader cannot disagree about the layout.
    pub(crate) offsets: Vec<u32>,
    pub(crate) size: u32,
    /// The shader's own textures, if it declared any. Shared: they are the
    /// shader's, not any node's, and never written during a frame.
    pub(crate) textures: Option<wgpu::BindGroup>,
    /// Its data blocks, if it declared any: the group layout each node's
    /// buffers are bound through, and each block's name and element count.
    pub(crate) data: Option<(wgpu::BindGroupLayout, Vec<(String, u32)>)>,
}

/// One node's use of a shader: its own uniform block and data buffers.
pub(crate) struct ShaderInstance {
    pub(crate) uniforms: wgpu::Buffer,
    pub(crate) bind_group: wgpu::BindGroup,
    /// Its data blocks: the buffers to write and the group to bind.
    pub(crate) data: Option<(Vec<wgpu::Buffer>, wgpu::BindGroup)>,
    /// The last frame that drew it, so one whose node went away is dropped.
    pub(crate) frame: u64,
}

/// Which node wears which program, and as what: a node can carry a material
/// shader on its own drawing and an effect shader on its layer at once.
#[derive(Clone, Copy, Debug, Eq, Hash, PartialEq)]
pub(crate) struct ShaderInstanceKey {
    pub(crate) node: morf_scene::NodeHandle,
    pub(crate) program: u64,
    pub(crate) effect: bool,
}

pub struct WgpuBackend {
    pub(crate) device: wgpu::Device,
    pub(crate) queue: wgpu::Queue,
    pub(crate) shared: Arc<super::backend_init::SharedPipelines>,
    pub(crate) space: super::Space,
    pub(crate) depth: super::depth::OutputDepth,
    pub(crate) present: super::depth::PresentFormat,
    pub(crate) hdr: super::hdr::HdrRequest,
    pub(crate) encoding: morf_value::present::Encoding,
    pub(crate) registered: Vec<super::shader_registry::KeptShader>,
    /// The field shader with the registered shapes in it, and the pipeline
    /// built from it in this space.
    pub(crate) shape_source: Option<String>,
    pub(crate) shape_pipeline: Option<wgpu::RenderPipeline>,
    pub(crate) clear_pipeline: OnceLock<wgpu::RenderPipeline>,
    pub(crate) viewport_buffer: wgpu::Buffer,
    pub(crate) viewport_bind_group: wgpu::BindGroup,
    pub(crate) glyph_pipeline: OnceLock<wgpu::RenderPipeline>,
    pub(crate) mask_pipeline: Option<wgpu::RenderPipeline>,
    pub(crate) lcd_supported: bool,
    pub(crate) subpixel: Option<crate::SubpixelText>,
    pub(crate) lcd_pipeline: Option<wgpu::RenderPipeline>,
    pub(crate) opaque_surface: bool,
    pub(crate) glyph_layout: wgpu::BindGroupLayout,
    pub(crate) glyph_sampler: wgpu::Sampler,
    pub(crate) nearest_sampler: wgpu::Sampler,
    pub(crate) glyph_mask_atlas: GlyphAtlas,
    pub(crate) glyph_color_atlas: GlyphAtlas,
    pub(crate) kept_text: super::glyph_batch::KeptText,
    pub(crate) kept_fields: super::batches::KeptFields,
    pub(crate) warmed_text: std::collections::HashMap<morf_scene::NodeHandle, u64>,
    pub(crate) text_warmup: super::warm::TextWarmup,
    pub(crate) blur_pipeline: OnceLock<wgpu::RenderPipeline>,
    pub(crate) blur_layout: wgpu::BindGroupLayout,
    pub(crate) blur_sampler: wgpu::Sampler,
    pub(crate) glyph_buffer: wgpu::Buffer,
    pub(crate) glyph_capacity: usize,
    pub(crate) texture_buffer: wgpu::Buffer,
    pub(crate) texture_capacity: usize,
    pub(crate) field_pipeline: OnceLock<wgpu::RenderPipeline>,
    pub(crate) field_variants: super::field_variants::FieldVariants,
    pub(crate) field_layout: wgpu::BindGroupLayout,
    pub(crate) field_buffer: wgpu::Buffer,
    pub(crate) field_capacity: usize,
    /// Field instances copied end to end in the order a frame's batches draw
    /// them, so fields of one pipeline that are not neighbours in the list
    /// draw in one call; and how many the last frame wanted to copy.
    pub(crate) field_gather_buffer: wgpu::Buffer,
    pub(crate) field_gather_capacity: usize,
    pub(crate) field_gather_wanted: usize,
    pub(crate) field_layer_buffer: wgpu::Buffer,
    pub(crate) field_material_buffer: wgpu::Buffer,
    pub(crate) field_outline_capacity: usize,
    pub(crate) field_outline_buffer: wgpu::Buffer,
    pub(crate) field_material_capacity: usize,
    pub(crate) field_layer_capacity: usize,
    pub(crate) field_bind_group: wgpu::BindGroup,
    /// Layout for a shader's own uniform block, group one of every field
    /// pipeline whether or not it has a shader.
    pub(crate) field_shader_layout: wgpu::BindGroupLayout,
    /// The empty block bound when a node has no shader, so the base pipeline
    /// still has something at group one.
    pub(crate) field_shader_default: wgpu::BindGroup,
    /// Configuration shaders, by the hash of their generated WGSL.
    ///
    /// Filled at configuration load and never during a frame: building a
    /// pipeline takes tens of milliseconds, which a compositor cannot spend at
    /// paint time.
    pub(crate) shaders: HashMap<u64, ShaderProgram>,
    /// Effect shaders, which splice into the composite pass rather than the
    /// field pass and so need a pipeline built from a different shader.
    pub(crate) effect_shaders: HashMap<u64, ShaderProgram>,
    /// Each drawn node's own buffers for the shader it wears, kept between
    /// frames and dropped the first frame its node no longer wears it.
    pub(crate) shader_instances: HashMap<ShaderInstanceKey, ShaderInstance>,
    /// Counts frames, to tell which instances the last one drew.
    pub(crate) shader_frame: u64,
    /// Seconds since the shell started, as shaders read it.
    ///
    /// Held here rather than passed through `render`, because the render
    /// signature belongs to the backend trait and every other backend would
    /// have to carry a clock it does not use.
    pub(crate) elapsed: f32,
    pub(crate) images: ImageCache,
    pub(crate) image_textures: HashMap<TextureKey, TextureImage>,
    /// `Path` outlines already drawn, by everything that shaped their pixels,
    /// and the path data already parsed.
    pub(crate) path_textures: HashMap<u64, TextureImage>,
    pub(crate) path_outlines: morf_paint::path::PathOutlines,
    /// Offscreen layer targets, kept between frames and handed to whichever
    /// layer fits: each layer is rendered only over what is read of it, into
    /// a texture about that size. See `layer_pool`.
    pub(crate) layer_pool: super::layer_pool::LayerPool,
    /// Frosted-glass backdrops: their blurred textures, kept until what is
    /// beneath them changes, and the scratch target they are drawn from.
    pub(crate) backdrops: super::backdrops::BackdropCache,
    pub(crate) text: TextSystem,
    /// Documents already read, so an icon is parsed and resampled once rather
    /// than once a frame.
    pub(crate) drawings: morf_vector::svg::SvgOutlines,
    /// What the device said it could do about dmabufs, when it could.
    pub(crate) dmabuf: Option<crate::gpu::dmabuf::DmabufSupport>,
    /// Textures this engine did not decode: captures the compositor drew
    /// straight into GPU memory, published under a name `ui.Image` resolves
    /// as `gpu:<name>`. The GPU-side twin of `ImageCache`'s `memory:` images.
    pub(crate) external_textures: HashMap<String, ExternalTexture>,
    /// Exported images handed to a compositor and not yet drawn into, by
    /// capture request.
    ///
    /// Held here because the image is this device's: it cannot outlive the
    /// device, and nothing outside the backend should be asked to keep it.
    pub(crate) pending_exports: HashMap<u64, super::dmabuf::DmabufImage>,
    pub(crate) texture: wgpu::Texture,
    pub(crate) view: wgpu::TextureView,
    pub(crate) surface: Option<SurfaceState>,
    /// Buffers of the engine's own it presents into instead of a swapchain,
    /// when the platform allows; see `present`.
    pub(crate) buffers: Option<super::present::BufferRing>,
    /// The last frame went to no buffer: the compositor held them all. A
    /// paint is owed; see [`WgpuBackend::take_skipped`].
    pub(crate) skipped: bool,
    /// `MORF_PROFILE=gpu`: timestamps between a frame's stages.
    pub(crate) profile: Option<super::profile::GpuProfile>,
    /// What the last frame's passes issued.
    pub(crate) draw_stats: DrawStats,
    pub(crate) width: u32,
    pub(crate) height: u32,
    pub(crate) info: GpuInfo,
    /// Raised by the driver when the device is lost; see `device_lost`.
    pub(crate) lost: std::sync::Arc<std::sync::atomic::AtomicBool>,
}
impl WgpuBackend {
    /// Observes a skipped submission without consuming the host's repaint debt.
    pub fn last_frame_skipped(&self) -> bool {
        self.skipped
    }

    /// The draw calls and pipeline changes the last frame issued.
    pub fn draw_stats(&self) -> DrawStats {
        self.draw_stats
    }
}

/// How much a frame asked of the GPU's command stream: every draw call of
/// every pass, and every time a pass changed pipeline.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct DrawStats {
    pub draws: u32,
    pub pipelines: u32,
}

impl DrawStats {
    pub(crate) fn add(&mut self, draws: u32, pipelines: u32) {
        self.draws += draws;
        self.pipelines += pipelines;
    }
}
