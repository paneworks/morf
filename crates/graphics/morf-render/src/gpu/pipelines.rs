use crate::BlendSpace;
use std::mem;

use super::{Space, glyphs::*, shaders::*};

pub(crate) fn create_blur_layout_sampler(
    device: &wgpu::Device,
) -> (wgpu::BindGroupLayout, wgpu::PipelineLayout, wgpu::Sampler) {
    let layout = device.create_bind_group_layout(&wgpu::BindGroupLayoutDescriptor {
        label: Some("morf blur layout"),
        entries: &[
            wgpu::BindGroupLayoutEntry {
                binding: 0,
                visibility: wgpu::ShaderStages::FRAGMENT,
                ty: wgpu::BindingType::Texture {
                    sample_type: wgpu::TextureSampleType::Float { filterable: true },
                    view_dimension: wgpu::TextureViewDimension::D2,
                    multisampled: false,
                },
                count: None,
            },
            wgpu::BindGroupLayoutEntry {
                binding: 1,
                visibility: wgpu::ShaderStages::FRAGMENT,
                ty: wgpu::BindingType::Sampler(wgpu::SamplerBindingType::Filtering),
                count: None,
            },
            wgpu::BindGroupLayoutEntry {
                binding: 2,
                visibility: wgpu::ShaderStages::FRAGMENT,
                ty: wgpu::BindingType::Buffer {
                    ty: wgpu::BufferBindingType::Uniform,
                    has_dynamic_offset: false,
                    min_binding_size: None,
                },
                count: None,
            },
        ],
    });
    let pipeline_layout = device.create_pipeline_layout(&wgpu::PipelineLayoutDescriptor {
        label: Some("morf blur pipeline layout"),
        bind_group_layouts: &[Some(&layout)],
        immediate_size: 0,
    });
    let sampler = device.create_sampler(&wgpu::SamplerDescriptor {
        label: Some("morf blur sampler"),
        mag_filter: wgpu::FilterMode::Linear,
        min_filter: wgpu::FilterMode::Linear,
        ..Default::default()
    });
    (layout, pipeline_layout, sampler)
}

pub(crate) fn build_blur_pipeline_with_module(
    device: &wgpu::Device,
    pipeline_layout: &wgpu::PipelineLayout,
    shader: &wgpu::ShaderModule,
    format: wgpu::TextureFormat,
    cache: Option<&wgpu::PipelineCache>,
) -> wgpu::RenderPipeline {
    device.create_render_pipeline(&wgpu::RenderPipelineDescriptor {
        label: Some("morf dual-kawase pipeline"),
        layout: Some(pipeline_layout),
        vertex: wgpu::VertexState {
            module: shader,
            entry_point: Some("vs_main"),
            buffers: &[],
            compilation_options: Default::default(),
        },
        primitive: wgpu::PrimitiveState::default(),
        depth_stencil: None,
        multisample: wgpu::MultisampleState::default(),
        fragment: Some(wgpu::FragmentState {
            module: shader,
            entry_point: Some("fs_main"),
            targets: &[Some(wgpu::ColorTargetState {
                format,
                blend: None,
                write_mask: wgpu::ColorWrites::ALL,
            })],
            compilation_options: Default::default(),
        }),
        multiview_mask: None,
        cache,
    })
}

pub(crate) fn create_glyph_layout_sampler(
    device: &wgpu::Device,
) -> (wgpu::BindGroupLayout, wgpu::PipelineLayout, wgpu::Sampler) {
    let texture_layout = device.create_bind_group_layout(&wgpu::BindGroupLayoutDescriptor {
        label: Some("morf glyph texture layout"),
        entries: &[
            wgpu::BindGroupLayoutEntry {
                binding: 0,
                visibility: wgpu::ShaderStages::FRAGMENT,
                ty: wgpu::BindingType::Texture {
                    sample_type: wgpu::TextureSampleType::Float { filterable: true },
                    view_dimension: wgpu::TextureViewDimension::D2,
                    multisampled: false,
                },
                count: None,
            },
            wgpu::BindGroupLayoutEntry {
                binding: 1,
                visibility: wgpu::ShaderStages::FRAGMENT,
                ty: wgpu::BindingType::Sampler(wgpu::SamplerBindingType::Filtering),
                count: None,
            },
        ],
    });
    let pipeline_layout = device.create_pipeline_layout(&wgpu::PipelineLayoutDescriptor {
        label: Some("morf glyph pipeline layout"),
        bind_group_layouts: &[Some(&texture_layout)],
        immediate_size: 0,
    });
    let sampler = device.create_sampler(&wgpu::SamplerDescriptor {
        label: Some("morf glyph sampler"),
        mag_filter: wgpu::FilterMode::Linear,
        min_filter: wgpu::FilterMode::Linear,
        ..Default::default()
    });
    (texture_layout, pipeline_layout, sampler)
}

pub(crate) fn build_glyph_pipeline_with_module(
    device: &wgpu::Device,
    layout: &wgpu::PipelineLayout,
    shader: &wgpu::ShaderModule,
    space: Space,
    cache: Option<&wgpu::PipelineCache>,
) -> wgpu::RenderPipeline {
    let attributes = glyph_attributes();
    let buffers = [Some(wgpu::VertexBufferLayout {
        array_stride: mem::size_of::<GlyphInstance>() as u64,
        step_mode: wgpu::VertexStepMode::Instance,
        attributes: &attributes,
    })];
    device.create_render_pipeline(&wgpu::RenderPipelineDescriptor {
        label: Some("morf glyph pipeline"),
        layout: Some(layout),
        vertex: wgpu::VertexState {
            module: shader,
            entry_point: Some("vs_main"),
            buffers: &buffers,
            compilation_options: Default::default(),
        },
        primitive: wgpu::PrimitiveState::default(),
        depth_stencil: None,
        multisample: wgpu::MultisampleState::default(),
        fragment: Some(wgpu::FragmentState {
            module: shader,
            entry_point: Some("fs_main"),
            targets: &[Some(wgpu::ColorTargetState {
                format: super::target_format(space),
                blend: Some(wgpu::BlendState::PREMULTIPLIED_ALPHA_BLENDING),
                write_mask: wgpu::ColorWrites::ALL,
            })],
            compilation_options: wgpu::PipelineCompilationOptions {
                constants: super::blend_constants(space),
                ..Default::default()
            },
        }),
        multiview_mask: None,
        cache,
    })
}

/// Builds one glyph-shaped pipeline, optionally with an effect shader in it.
///
/// The layer composite runs through this pass, so an effect shader — one that
/// reads what is already rendered — is spliced in here rather than into the
/// field shader: by the time a layer is composited its subtree is a texture,
/// which is the only thing there is to sample.
pub(crate) struct GlyphPipeline<'a> {
    pub(crate) texture_layout: &'a wgpu::BindGroupLayout,
    pub(crate) shader_layout: Option<&'a wgpu::BindGroupLayout>,
    pub(crate) user: Option<&'a str>,
    pub(crate) textures: Option<&'a wgpu::BindGroupLayout>,
    pub(crate) data: Option<&'a wgpu::BindGroupLayout>,
    pub(crate) space: Space,
    pub(crate) cache: Option<&'a wgpu::PipelineCache>,
}

pub(crate) fn build_glyph_pipeline(
    device: &wgpu::Device,
    built: GlyphPipeline<'_>,
) -> Option<wgpu::RenderPipeline> {
    let GlyphPipeline {
        texture_layout,
        shader_layout,
        user,
        textures,
        data,
        space,
        cache,
    } = built;
    let mut groups = vec![Some(texture_layout)];
    if let Some(shader_layout) = shader_layout {
        groups.push(Some(shader_layout));
        groups.push(textures);
        groups.push(data);
    }
    let layout = device.create_pipeline_layout(&wgpu::PipelineLayoutDescriptor {
        label: Some("morf glyph pipeline layout"),
        bind_group_layouts: &groups,
        immediate_size: 0,
    });
    let source = effect_shader_source(include_str!("../glyph.wgsl"), user)?;
    let shader = device.create_shader_module(wgpu::ShaderModuleDescriptor {
        label: Some("morf glyph shader"),
        source: wgpu::ShaderSource::Wgsl(source.into()),
    });
    Some(build_glyph_pipeline_with_module(
        device, &layout, &shader, space, cache,
    ))
}

pub(crate) fn build_mask_pipeline_with_module(
    device: &wgpu::Device,
    layout: &wgpu::PipelineLayout,
    shader: &wgpu::ShaderModule,
    format: wgpu::TextureFormat,
    cache: Option<&wgpu::PipelineCache>,
) -> wgpu::RenderPipeline {
    let attributes = glyph_attributes();
    let buffers = [Some(wgpu::VertexBufferLayout {
        array_stride: mem::size_of::<GlyphInstance>() as u64,
        step_mode: wgpu::VertexStepMode::Instance,
        attributes: &attributes,
    })];
    device.create_render_pipeline(&wgpu::RenderPipelineDescriptor {
        label: Some("morf mask composite pipeline"),
        layout: Some(layout),
        vertex: wgpu::VertexState {
            module: shader,
            entry_point: Some("vs_main"),
            buffers: &buffers,
            compilation_options: Default::default(),
        },
        primitive: wgpu::PrimitiveState::default(),
        depth_stencil: None,
        multisample: wgpu::MultisampleState::default(),
        fragment: Some(wgpu::FragmentState {
            module: shader,
            entry_point: Some("fs_main"),
            targets: &[Some(wgpu::ColorTargetState {
                format,
                blend: Some(wgpu::BlendState::PREMULTIPLIED_ALPHA_BLENDING),
                write_mask: wgpu::ColorWrites::ALL,
            })],
            compilation_options: Default::default(),
        }),
        multiview_mask: None,
        cache,
    })
}

pub(crate) fn build_lcd_pipeline_with_module(
    device: &wgpu::Device,
    layout: &wgpu::PipelineLayout,
    shader: &wgpu::ShaderModule,
    space: Space,
    text: crate::SubpixelText,
    cache: Option<&wgpu::PipelineCache>,
) -> wgpu::RenderPipeline {
    let attributes = glyph_attributes();
    let buffers = [Some(wgpu::VertexBufferLayout {
        array_stride: mem::size_of::<GlyphInstance>() as u64,
        step_mode: wgpu::VertexStepMode::Instance,
        attributes: &attributes,
    })];
    let gamma = match space.blend {
        BlendSpace::Linear => 0.0,
        BlendSpace::Srgb => 1.0,
    };
    let constants = [
        ("MORF_GAMMA_BLEND", gamma),
        ("MORF_LCD_BGR", f64::from(u8::from(text.bgr))),
        ("MORF_LCD_SPREAD", f64::from(text.spread())),
    ];
    device.create_render_pipeline(&wgpu::RenderPipelineDescriptor {
        label: Some("morf lcd glyph pipeline"),
        layout: Some(layout),
        vertex: wgpu::VertexState {
            module: shader,
            entry_point: Some("vs_main"),
            buffers: &buffers,
            compilation_options: Default::default(),
        },
        primitive: wgpu::PrimitiveState::default(),
        depth_stencil: None,
        multisample: wgpu::MultisampleState::default(),
        fragment: Some(wgpu::FragmentState {
            module: shader,
            entry_point: Some("fs_main"),
            targets: &[Some(wgpu::ColorTargetState {
                format: super::target_format(space),
                blend: Some(wgpu::BlendState {
                    color: wgpu::BlendComponent {
                        src_factor: wgpu::BlendFactor::One,
                        dst_factor: wgpu::BlendFactor::OneMinusSrc1,
                        operation: wgpu::BlendOperation::Add,
                    },
                    alpha: wgpu::BlendComponent {
                        src_factor: wgpu::BlendFactor::One,
                        dst_factor: wgpu::BlendFactor::OneMinusSrcAlpha,
                        operation: wgpu::BlendOperation::Add,
                    },
                }),
                write_mask: wgpu::ColorWrites::ALL,
            })],
            compilation_options: wgpu::PipelineCompilationOptions {
                constants: &constants,
                ..Default::default()
            },
        }),
        multiview_mask: None,
        cache,
    })
}

/// The glyph instance, attribute by attribute, as both glyph pipelines read it.
fn glyph_attributes() -> [wgpu::VertexAttribute; 15] {
    wgpu::vertex_attr_array![
        0 => Float32x2,
        1 => Float32x4,
        2 => Float32x4,
        3 => Float32x4,
        4 => Float32x4,
        5 => Float32x4,
        6 => Float32x4,
        7 => Float32x4,
        8 => Float32x4,
        9 => Float32x4,
        10 => Float32x4,
        11 => Float32x4,
        12 => Float32x4,
        13 => Float32x4,
        14 => Float32
    ]
}

pub(crate) fn create_glyph_buffer(device: &wgpu::Device, capacity: usize) -> wgpu::Buffer {
    create_instance_buffer_for::<GlyphInstance>(device, capacity, "morf glyph instances")
}

pub(crate) fn create_instance_buffer_for<T>(
    device: &wgpu::Device,
    capacity: usize,
    label: &'static str,
) -> wgpu::Buffer {
    device.create_buffer(&wgpu::BufferDescriptor {
        label: Some(label),
        size: (capacity * mem::size_of::<T>()) as u64,
        usage: wgpu::BufferUsages::VERTEX | wgpu::BufferUsages::COPY_DST,
        mapped_at_creation: false,
    })
}
