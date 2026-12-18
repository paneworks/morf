//! Device-scoped layouts, samplers, shader modules, and compiled pipelines.

use std::sync::{Mutex, OnceLock};

use morf_scene::FastMap;
use morf_text::LcdFilter;

use super::super::clear_pipeline::create_clear_pipeline;
use super::super::depth::Transfer;
use super::super::field_pass::{
    FieldVariant, build_field_pipeline_with_module, create_field_layouts,
};
use super::super::pipelines::{
    build_blur_pipeline_with_module, build_glyph_pipeline_with_module,
    build_lcd_pipeline_with_module, build_mask_pipeline_with_module, create_blur_layout_sampler,
    create_glyph_layout_sampler,
};
use super::super::quad_pass::build_quad_pipeline_with_module;
use super::super::shaders::{
    effect_shader_source, field_shader_source, fullscreen_source, shader_source,
};
use super::super::targets::{
    CompositePipeline, build_composite_pipeline_with_module, create_composite_layout_sampler,
};
use super::super::{Space, target_format};
use super::pipeline_cache::DiskPipelineCache;

type LcdKey = (Space, bool, u8);
type TransferKey = (u64, bool, u64);

#[derive(Default)]
struct PipelineStore {
    clear: FastMap<wgpu::TextureFormat, wgpu::RenderPipeline>,
    glyph: FastMap<Space, wgpu::RenderPipeline>,
    blur: FastMap<wgpu::TextureFormat, wgpu::RenderPipeline>,
    mask: FastMap<wgpu::TextureFormat, wgpu::RenderPipeline>,
    lcd: FastMap<LcdKey, wgpu::RenderPipeline>,
    field: FastMap<(Space, FieldVariant), wgpu::RenderPipeline>,
    composite: FastMap<(wgpu::TextureFormat, TransferKey), wgpu::RenderPipeline>,
}

/// Shared layouts, samplers, shader modules, and compiled pipelines for one GPU device.
pub(crate) struct SharedPipelines {
    device: wgpu::Device,
    pipeline_cache: Option<DiskPipelineCache>,
    pub(crate) viewport_layout: wgpu::BindGroupLayout,
    clear_layout: wgpu::PipelineLayout,
    clear_shader: OnceLock<wgpu::ShaderModule>,
    pub(crate) glyph_layout: wgpu::BindGroupLayout,
    glyph_pipeline_layout: wgpu::PipelineLayout,
    pub(crate) glyph_sampler: wgpu::Sampler,
    pub(crate) nearest_sampler: wgpu::Sampler,
    glyph_shader: OnceLock<wgpu::ShaderModule>,
    mask_layout: wgpu::PipelineLayout,
    mask_shader: OnceLock<wgpu::ShaderModule>,
    lcd_shader: OnceLock<wgpu::ShaderModule>,
    pub(crate) blur_layout: wgpu::BindGroupLayout,
    blur_pipeline_layout: wgpu::PipelineLayout,
    pub(crate) blur_sampler: wgpu::Sampler,
    blur_shader: OnceLock<wgpu::ShaderModule>,
    pub(crate) field_layout: wgpu::BindGroupLayout,
    pub(crate) field_shader_layout: wgpu::BindGroupLayout,
    field_pipeline_layout: wgpu::PipelineLayout,
    quad_shader: OnceLock<wgpu::ShaderModule>,
    field_shader: OnceLock<wgpu::ShaderModule>,
    field_shader_subgroup: OnceLock<wgpu::ShaderModule>,
    composite_layout: wgpu::BindGroupLayout,
    composite_pipeline_layout: wgpu::PipelineLayout,
    composite_sampler: wgpu::Sampler,
    composite_shader: OnceLock<wgpu::ShaderModule>,
    store: Mutex<PipelineStore>,
}

impl SharedPipelines {
    pub(crate) fn new(device: &wgpu::Device, adapter_info: &wgpu::AdapterInfo) -> Self {
        let pipeline_cache = DiskPipelineCache::open(device, adapter_info);
        let viewport_layout = device.create_bind_group_layout(&wgpu::BindGroupLayoutDescriptor {
            label: Some("morf viewport layout"),
            entries: &[wgpu::BindGroupLayoutEntry {
                binding: 0,
                visibility: wgpu::ShaderStages::VERTEX,
                ty: wgpu::BindingType::Buffer {
                    ty: wgpu::BufferBindingType::Uniform,
                    has_dynamic_offset: false,
                    min_binding_size: None,
                },
                count: None,
            }],
        });
        let clear_layout = device.create_pipeline_layout(&wgpu::PipelineLayoutDescriptor {
            label: Some("morf clear pipeline layout"),
            bind_group_layouts: &[Some(&viewport_layout)],
            immediate_size: 0,
        });
        let (glyph_layout, glyph_pipeline_layout, glyph_sampler) =
            create_glyph_layout_sampler(device);
        let nearest_sampler = device.create_sampler(&wgpu::SamplerDescriptor {
            label: Some("morf nearest sampler"),
            mag_filter: wgpu::FilterMode::Nearest,
            min_filter: wgpu::FilterMode::Nearest,
            ..Default::default()
        });
        let mask_layout = device.create_pipeline_layout(&wgpu::PipelineLayoutDescriptor {
            label: Some("morf mask composite pipeline layout"),
            bind_group_layouts: &[Some(&glyph_layout), Some(&glyph_layout)],
            immediate_size: 0,
        });
        let (blur_layout, blur_pipeline_layout, blur_sampler) = create_blur_layout_sampler(device);
        let (field_layout, field_shader_layout) = create_field_layouts(device);
        let field_pipeline_layout =
            device.create_pipeline_layout(&wgpu::PipelineLayoutDescriptor {
                label: Some("morf field pipeline layout"),
                bind_group_layouts: &[Some(&field_layout), Some(&field_shader_layout), None, None],
                immediate_size: 0,
            });
        let (composite_layout, composite_pipeline_layout, composite_sampler) =
            create_composite_layout_sampler(device);
        Self {
            device: device.clone(),
            pipeline_cache,
            viewport_layout,
            clear_layout,
            clear_shader: OnceLock::new(),
            glyph_layout,
            glyph_pipeline_layout,
            glyph_sampler,
            nearest_sampler,
            glyph_shader: OnceLock::new(),
            mask_layout,
            mask_shader: OnceLock::new(),
            lcd_shader: OnceLock::new(),
            blur_layout,
            blur_pipeline_layout,
            blur_sampler,
            blur_shader: OnceLock::new(),
            field_layout,
            field_shader_layout,
            field_pipeline_layout,
            quad_shader: OnceLock::new(),
            field_shader: OnceLock::new(),
            field_shader_subgroup: OnceLock::new(),
            composite_layout,
            composite_pipeline_layout,
            composite_sampler,
            composite_shader: OnceLock::new(),
            store: Mutex::new(PipelineStore::default()),
        }
    }

    pub(crate) fn pipeline_cache(&self) -> Option<&wgpu::PipelineCache> {
        self.pipeline_cache.as_ref().map(DiskPipelineCache::as_wgpu)
    }

    pub(crate) fn flush_pipeline_cache(&self) {
        if let Some(cache) = &self.pipeline_cache {
            cache.flush();
        }
    }

    fn lock_store(&self) -> std::sync::MutexGuard<'_, PipelineStore> {
        self.store
            .lock()
            .unwrap_or_else(std::sync::PoisonError::into_inner)
    }

    fn clear_shader(&self) -> &wgpu::ShaderModule {
        self.clear_shader.get_or_init(|| {
            self.device
                .create_shader_module(wgpu::ShaderModuleDescriptor {
                    label: Some("morf damage clear shader"),
                    source: wgpu::ShaderSource::Wgsl(
                        fullscreen_source(include_str!("../../clear.wgsl")).into(),
                    ),
                })
        })
    }

    fn glyph_shader(&self) -> &wgpu::ShaderModule {
        self.glyph_shader.get_or_init(|| {
            let source = effect_shader_source(include_str!("../../glyph.wgsl"), None)
                .expect("the glyph shader carries its own hook");
            self.device
                .create_shader_module(wgpu::ShaderModuleDescriptor {
                    label: Some("morf glyph shader"),
                    source: wgpu::ShaderSource::Wgsl(source.into()),
                })
        })
    }

    fn mask_shader(&self) -> &wgpu::ShaderModule {
        self.mask_shader.get_or_init(|| {
            self.device
                .create_shader_module(wgpu::ShaderModuleDescriptor {
                    label: Some("morf mask composite shader"),
                    source: wgpu::ShaderSource::Wgsl(
                        shader_source(include_str!("../../mask.wgsl")).into(),
                    ),
                })
        })
    }

    fn lcd_shader(&self) -> &wgpu::ShaderModule {
        self.lcd_shader.get_or_init(|| {
            let source = format!(
                "enable dual_source_blending;\n{}",
                shader_source(include_str!("../../glyph_lcd.wgsl"))
            );
            self.device
                .create_shader_module(wgpu::ShaderModuleDescriptor {
                    label: Some("morf lcd glyph shader"),
                    source: wgpu::ShaderSource::Wgsl(source.into()),
                })
        })
    }

    fn blur_shader(&self) -> &wgpu::ShaderModule {
        self.blur_shader.get_or_init(|| {
            self.device
                .create_shader_module(wgpu::ShaderModuleDescriptor {
                    label: Some("morf dual-kawase shader"),
                    source: wgpu::ShaderSource::Wgsl(
                        fullscreen_source(include_str!("../../blur.wgsl")).into(),
                    ),
                })
        })
    }

    fn quad_shader(&self) -> &wgpu::ShaderModule {
        self.quad_shader.get_or_init(|| {
            self.device
                .create_shader_module(wgpu::ShaderModuleDescriptor {
                    label: Some("morf quad shader"),
                    source: wgpu::ShaderSource::Wgsl(
                        shader_source(include_str!("../../quad.wgsl")).into(),
                    ),
                })
        })
    }

    fn field_shader(&self, subgroup: bool) -> &wgpu::ShaderModule {
        if subgroup {
            self.field_shader_subgroup.get_or_init(|| {
                let source = field_shader_source(morf_paint::FIELD_WGSL, None, false, None)
                    .expect("the field shader carries its own hook")
                    .replace(
                        "fn isolated_group(value: bool) -> bool { return false; }",
                        "fn isolated_group(value: bool) -> bool { return subgroupAll(value); }",
                    );
                self.device
                    .create_shader_module(wgpu::ShaderModuleDescriptor {
                        label: Some("morf field subgroup shader"),
                        source: wgpu::ShaderSource::Wgsl(source.into()),
                    })
            })
        } else {
            self.field_shader.get_or_init(|| {
                let source = field_shader_source(morf_paint::FIELD_WGSL, None, false, None)
                    .expect("the field shader carries its own hook");
                self.device
                    .create_shader_module(wgpu::ShaderModuleDescriptor {
                        label: Some("morf field shader"),
                        source: wgpu::ShaderSource::Wgsl(source.into()),
                    })
            })
        }
    }

    fn composite_shader(&self) -> &wgpu::ShaderModule {
        self.composite_shader.get_or_init(|| {
            self.device
                .create_shader_module(wgpu::ShaderModuleDescriptor {
                    label: Some("morf composite shader"),
                    source: wgpu::ShaderSource::Wgsl(
                        fullscreen_source(include_str!("../../composite.wgsl")).into(),
                    ),
                })
        })
    }

    pub(crate) fn clear_pipeline(&self, space: Space) -> wgpu::RenderPipeline {
        let format = target_format(space);
        if let Some(cached) = self.lock_store().clear.get(&format) {
            return cached.clone();
        }
        let built = create_clear_pipeline(
            &self.device,
            &self.clear_layout,
            self.clear_shader(),
            format,
            self.pipeline_cache(),
        );
        self.flush_pipeline_cache();
        self.lock_store()
            .clear
            .entry(format)
            .or_insert(built)
            .clone()
    }

    pub(crate) fn glyph_pipeline(&self, space: Space) -> wgpu::RenderPipeline {
        if let Some(cached) = self.lock_store().glyph.get(&space) {
            return cached.clone();
        }
        let built = build_glyph_pipeline_with_module(
            &self.device,
            &self.glyph_pipeline_layout,
            self.glyph_shader(),
            space,
            self.pipeline_cache(),
        );
        self.flush_pipeline_cache();
        self.lock_store()
            .glyph
            .entry(space)
            .or_insert(built)
            .clone()
    }

    pub(crate) fn blur_pipeline(&self, space: Space) -> wgpu::RenderPipeline {
        let format = target_format(space);
        if let Some(cached) = self.lock_store().blur.get(&format) {
            return cached.clone();
        }
        let built = build_blur_pipeline_with_module(
            &self.device,
            &self.blur_pipeline_layout,
            self.blur_shader(),
            format,
            self.pipeline_cache(),
        );
        self.flush_pipeline_cache();
        self.lock_store()
            .blur
            .entry(format)
            .or_insert(built)
            .clone()
    }

    pub(crate) fn mask_pipeline(&self, space: Space) -> wgpu::RenderPipeline {
        let format = target_format(space);
        if let Some(cached) = self.lock_store().mask.get(&format) {
            return cached.clone();
        }
        let built = build_mask_pipeline_with_module(
            &self.device,
            &self.mask_layout,
            self.mask_shader(),
            format,
            self.pipeline_cache(),
        );
        self.flush_pipeline_cache();
        self.lock_store()
            .mask
            .entry(format)
            .or_insert(built)
            .clone()
    }

    pub(crate) fn lcd_pipeline(
        &self,
        space: Space,
        text: crate::SubpixelText,
    ) -> wgpu::RenderPipeline {
        let filter = match text.filter {
            LcdFilter::None => 0,
            LcdFilter::Default => 1,
            LcdFilter::Light => 2,
            LcdFilter::Legacy => 3,
        };
        let key = (space, text.bgr, filter);
        if let Some(cached) = self.lock_store().lcd.get(&key) {
            return cached.clone();
        }
        let built = build_lcd_pipeline_with_module(
            &self.device,
            &self.glyph_pipeline_layout,
            self.lcd_shader(),
            space,
            text,
            self.pipeline_cache(),
        );
        self.flush_pipeline_cache();
        self.lock_store().lcd.entry(key).or_insert(built).clone()
    }

    pub(crate) fn field_pipeline(
        &self,
        space: Space,
        variant: FieldVariant,
    ) -> wgpu::RenderPipeline {
        let key = (space, variant);
        if let Some(cached) = self.lock_store().field.get(&key) {
            return cached.clone();
        }
        let built = if variant == FieldVariant::Quad {
            build_quad_pipeline_with_module(
                &self.device,
                &self.field_pipeline_layout,
                self.quad_shader(),
                space,
                self.pipeline_cache(),
            )
        } else {
            let subgroup = variant == FieldVariant::BoxesUniform
                && self.device.features().contains(wgpu::Features::SUBGROUP);
            build_field_pipeline_with_module(
                &self.device,
                &self.field_pipeline_layout,
                self.field_shader(subgroup),
                variant,
                space,
                self.pipeline_cache(),
            )
        };
        self.flush_pipeline_cache();
        self.lock_store().field.entry(key).or_insert(built).clone()
    }

    pub(crate) fn composite_pipeline(
        &self,
        format: wgpu::TextureFormat,
        transfer: Transfer,
    ) -> CompositePipeline {
        let key = (
            format,
            (
                transfer.mode.to_bits(),
                transfer.source_srgb,
                transfer.white.to_bits(),
            ),
        );
        let pipeline = if let Some(cached) = self.lock_store().composite.get(&key) {
            cached.clone()
        } else {
            let built = build_composite_pipeline_with_module(
                &self.device,
                &self.composite_pipeline_layout,
                self.composite_shader(),
                format,
                transfer,
                self.pipeline_cache(),
            );
            self.flush_pipeline_cache();
            self.lock_store()
                .composite
                .entry(key)
                .or_insert(built)
                .clone()
        };
        CompositePipeline {
            pipeline,
            layout: self.composite_layout.clone(),
            sampler: self.composite_sampler.clone(),
        }
    }
}
