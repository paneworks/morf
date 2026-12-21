use crate::{SdfFieldInstance, SdfFieldLayer, SdfFieldMaterial};
use std::mem;

use super::shaders::*;

/// Builds the pipeline that resolves composed distance fields.
///
/// The layers live in a storage buffer rather than in instance attributes: a
/// composition of sixteen layers is far past the vertex-attribute limit, and
/// keeping them in one buffer lets every field in a frame share it.
/// The bind group layouts every field pipeline shares.
///
/// Group zero is the field's own data; group one is a shader's uniforms. The
/// second exists whether or not a pipeline has a shader, so one layout serves
/// both and a shader pipeline is not a different kind of thing.
pub(crate) fn create_field_layouts(
    device: &wgpu::Device,
) -> (wgpu::BindGroupLayout, wgpu::BindGroupLayout) {
    let layout = device.create_bind_group_layout(&wgpu::BindGroupLayoutDescriptor {
        label: Some("morf field layout"),
        entries: &[
            wgpu::BindGroupLayoutEntry {
                binding: 0,
                visibility: wgpu::ShaderStages::VERTEX,
                ty: wgpu::BindingType::Buffer {
                    ty: wgpu::BufferBindingType::Uniform,
                    has_dynamic_offset: false,
                    min_binding_size: None,
                },
                count: None,
            },
            wgpu::BindGroupLayoutEntry {
                binding: 1,
                visibility: wgpu::ShaderStages::FRAGMENT,
                ty: wgpu::BindingType::Buffer {
                    ty: wgpu::BufferBindingType::Storage { read_only: true },
                    has_dynamic_offset: false,
                    min_binding_size: None,
                },
                count: None,
            },
            // One material per instance: the gradient, border, shadow and
            // overlay that used to belong to the quad pipeline alone.
            wgpu::BindGroupLayoutEntry {
                binding: 2,
                visibility: wgpu::ShaderStages::FRAGMENT,
                ty: wgpu::BindingType::Buffer {
                    ty: wgpu::BufferBindingType::Storage { read_only: true },
                    has_dynamic_offset: false,
                    min_binding_size: None,
                },
                count: None,
            },
            // The outline points polygon layers walk.
            wgpu::BindGroupLayoutEntry {
                binding: 3,
                visibility: wgpu::ShaderStages::FRAGMENT,
                ty: wgpu::BindingType::Buffer {
                    ty: wgpu::BufferBindingType::Storage { read_only: true },
                    has_dynamic_offset: false,
                    min_binding_size: None,
                },
                count: None,
            },
        ],
    });
    let shader_layout = device.create_bind_group_layout(&wgpu::BindGroupLayoutDescriptor {
        label: Some("morf field shader layout"),
        entries: &[wgpu::BindGroupLayoutEntry {
            binding: 0,
            visibility: wgpu::ShaderStages::FRAGMENT,
            ty: wgpu::BindingType::Buffer {
                ty: wgpu::BufferBindingType::Uniform,
                has_dynamic_offset: false,
                min_binding_size: None,
            },
            count: None,
        }],
    });
    (layout, shader_layout)
}

/// Compile-time feature sets: ordinary rectangles do not reserve GPU
/// registers for polygon outlines or independently fading CSG layers.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq, Hash)]
pub(crate) enum FieldVariant {
    #[default]
    General,
    Analytic,
    AnalyticOpaque,
    Boxes,
    BoxesOpaque,
    Quad,
    BoxesUniform,
    /// One whole box layer, with or without a shadow.
    OneBox,
    /// The general pipeline with the configuration's registered shapes in it.
    Custom,
}

impl FieldVariant {
    pub(crate) fn for_command(command: &crate::DrawCommand) -> Self {
        use crate::DrawCommand;
        use morf_value::region::{BlendProfile, Shape};
        match command {
            DrawCommand::Quad { .. } => Self::Quad,
            DrawCommand::Field { layers, .. }
                if layers.iter().any(|layer| {
                    layer.shape.is_custom() || (layer.morph > 0.0 && layer.morph_to.is_custom())
                }) =>
            {
                Self::Custom
            }
            DrawCommand::Field { layers, look, .. } => {
                // Dashes and trim: the general pipeline reads the traced outline.
                if look.as_ref().is_some_and(|look| look.traced()) {
                    return Self::General;
                }
                // Box-only pipelines draw round corners alone, unmodified, in
                // the field's own outline.
                let plain_box = |layer: &crate::SdfLayer| {
                    layer.shape == Shape::Box
                        && (layer.morph <= 0.0 || layer.morph_to == Shape::Box)
                        && layer.corners.is_round()
                        && layer.modifiers.is_empty()
                        && layer.scanlines[0] <= 0.0
                        && layer.stroke_color.alpha <= 0.0
                        && layer.stroke_width < 0.0
                };
                if let [layer] = layers.as_slice()
                    && plain_box(layer)
                    && layer.opacity >= 1.0
                {
                    return Self::OneBox;
                }
                let fading = layers
                    .iter()
                    .any(|layer| layer.opacity > 0.0 && layer.opacity < 1.0);
                if layers.iter().all(plain_box) {
                    return if fading
                        && look.is_none()
                        && morf_paint::field::same_fill(layers)
                        && layers.iter().all(|layer| {
                            (layer.opacity <= 0.0 || layer.blend_group == 0)
                                && matches!(
                                    layer.profile,
                                    BlendProfile::Quadratic | BlendProfile::Circular
                                )
                        }) {
                        Self::BoxesUniform
                    } else if fading {
                        Self::Boxes
                    } else {
                        Self::BoxesOpaque
                    };
                }
                if layers.iter().any(|layer| {
                    layer.shape == Shape::Polygon
                        || (layer.morph > 0.0 && layer.morph_to == Shape::Polygon)
                }) {
                    Self::General
                } else if layers
                    .iter()
                    .any(|layer| layer.opacity > 0.0 && layer.opacity < 1.0)
                {
                    Self::Analytic
                } else {
                    Self::AnalyticOpaque
                }
            }
            _ => Self::General,
        }
    }
}

/// Builds one field pipeline, optionally with a configuration's shader in it.
///
/// `None` back means the generated WGSL did not compile, which is a bug in the
/// compiler rather than in the configuration — the configuration's own mistakes
/// were caught and reported before anything reached here.
/// What one field pipeline is built from.
///
/// A struct rather than eight arguments: four of them are optional bind group
/// layouts and two are booleans, which is a call site nobody can read.
pub(crate) struct FieldPipeline<'a> {
    pub(crate) layout: &'a wgpu::BindGroupLayout,
    pub(crate) variant: FieldVariant,
    pub(crate) shader_layout: &'a wgpu::BindGroupLayout,
    /// The fragment shader spliced into the hook, if there is one.
    pub(crate) user: Option<&'a str>,
    /// Whether that shader decides its own coverage.
    pub(crate) owns_coverage: bool,
    /// The vertex displacement, if there is one.
    pub(crate) vertex: Option<&'a str>,
    pub(crate) textures: Option<&'a wgpu::BindGroupLayout>,
    pub(crate) data: Option<&'a wgpu::BindGroupLayout>,
    /// The space it blends in, which decides its target and what it writes.
    pub(crate) space: super::Space,
    /// The field shader with registered shapes spliced in, in place of the
    /// plain one.
    pub(crate) shapes: Option<&'a str>,
}

pub(crate) fn build_field_pipeline(
    device: &wgpu::Device,
    built: FieldPipeline<'_>,
    cache: Option<&wgpu::PipelineCache>,
) -> Option<wgpu::RenderPipeline> {
    let FieldPipeline {
        layout,
        shader_layout,
        user,
        owns_coverage,
        vertex,
        textures,
        data,
        space,
        variant,
        shapes,
    } = built;
    let pipeline_layout = device.create_pipeline_layout(&wgpu::PipelineLayoutDescriptor {
        label: Some("morf field pipeline layout"),
        bind_group_layouts: &[Some(layout), Some(shader_layout), textures, data],
        immediate_size: 0,
    });
    let body = shapes.unwrap_or(morf_paint::FIELD_WGSL);
    let mut source = field_shader_source(body, user, owns_coverage, vertex)?;
    if variant == FieldVariant::BoxesUniform && device.features().contains(wgpu::Features::SUBGROUP)
    {
        source = source.replace(
            "fn isolated_group(value: bool) -> bool { return false; }",
            "fn isolated_group(value: bool) -> bool { return subgroupAll(value); }",
        );
    }
    let shader = device.create_shader_module(wgpu::ShaderModuleDescriptor {
        label: Some("morf field shader"),
        source: wgpu::ShaderSource::Wgsl(source.into()),
    });
    Some(build_field_pipeline_with_module(
        device,
        &pipeline_layout,
        &shader,
        variant,
        space,
        cache,
    ))
}

pub(crate) fn build_field_pipeline_with_module(
    device: &wgpu::Device,
    pipeline_layout: &wgpu::PipelineLayout,
    shader: &wgpu::ShaderModule,
    variant: FieldVariant,
    space: super::Space,
    cache: Option<&wgpu::PipelineCache>,
) -> wgpu::RenderPipeline {
    let mut constants = super::blend_constants(space).to_vec();
    constants.push((
        "MORF_ANALYTIC",
        if matches!(variant, FieldVariant::General | FieldVariant::Custom) {
            0.0
        } else {
            1.0
        },
    ));
    constants.push((
        "MORF_LAYER_FADES",
        if matches!(
            variant,
            FieldVariant::AnalyticOpaque
                | FieldVariant::BoxesOpaque
                | FieldVariant::Quad
                | FieldVariant::OneBox
        ) {
            0.0
        } else {
            1.0
        },
    ));
    constants.push((
        "MORF_BOX_ONLY",
        if matches!(
            variant,
            FieldVariant::Boxes
                | FieldVariant::BoxesOpaque
                | FieldVariant::Quad
                | FieldVariant::BoxesUniform
                | FieldVariant::OneBox
        ) {
            1.0
        } else {
            0.0
        },
    ));
    constants.push((
        "MORF_SINGLE_BOX",
        if variant == FieldVariant::Quad {
            1.0
        } else {
            0.0
        },
    ));
    constants.push((
        "MORF_UNIFORM_COLOR",
        if variant == FieldVariant::BoxesUniform {
            1.0
        } else {
            0.0
        },
    ));
    constants.push((
        "MORF_ONE_BOX",
        if variant == FieldVariant::OneBox {
            1.0
        } else {
            0.0
        },
    ));
    let attributes = wgpu::vertex_attr_array![
        0 => Float32x4,
        1 => Float32x4,
        2 => Float32x4,
        3 => Float32x4,
        4 => Float32x4,
        5 => Float32x4,
        6 => Float32x4
    ];
    let buffers = [Some(wgpu::VertexBufferLayout {
        array_stride: mem::size_of::<SdfFieldInstance>() as u64,
        step_mode: wgpu::VertexStepMode::Instance,
        attributes: &attributes,
    })];
    device.create_render_pipeline(&wgpu::RenderPipelineDescriptor {
        label: Some("morf field pipeline"),
        layout: Some(pipeline_layout),
        vertex: wgpu::VertexState {
            module: shader,
            entry_point: Some("vs_main"),
            buffers: &buffers,
            compilation_options: Default::default(),
        },
        primitive: wgpu::PrimitiveState {
            topology: wgpu::PrimitiveTopology::TriangleStrip,
            ..Default::default()
        },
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
                constants: &constants,
                ..Default::default()
            },
        }),
        multiview_mask: None,
        cache,
    })
}

pub(crate) fn create_field_layer_buffer(device: &wgpu::Device, capacity: usize) -> wgpu::Buffer {
    device.create_buffer(&wgpu::BufferDescriptor {
        label: Some("morf field layers"),
        size: (capacity.max(1) * mem::size_of::<SdfFieldLayer>()) as u64,
        usage: wgpu::BufferUsages::STORAGE | wgpu::BufferUsages::COPY_DST,
        mapped_at_creation: false,
    })
}

/// The outline points every polygon layer in a frame walks.
pub(crate) fn create_field_outline_buffer(device: &wgpu::Device, capacity: usize) -> wgpu::Buffer {
    device.create_buffer(&wgpu::BufferDescriptor {
        label: Some("morf field outlines"),
        size: (capacity.max(1) * mem::size_of::<[f32; 2]>()) as u64,
        usage: wgpu::BufferUsages::STORAGE | wgpu::BufferUsages::COPY_DST,
        mapped_at_creation: false,
    })
}

pub(crate) fn create_field_material_buffer(device: &wgpu::Device, capacity: usize) -> wgpu::Buffer {
    device.create_buffer(&wgpu::BufferDescriptor {
        label: Some("morf field materials"),
        size: (capacity.max(1) * mem::size_of::<SdfFieldMaterial>()) as u64,
        usage: wgpu::BufferUsages::STORAGE | wgpu::BufferUsages::COPY_DST,
        mapped_at_creation: false,
    })
}

pub(crate) fn create_field_bind_group(
    device: &wgpu::Device,
    layout: &wgpu::BindGroupLayout,
    viewport: &wgpu::Buffer,
    layers: &wgpu::Buffer,
    materials: &wgpu::Buffer,
    outlines: &wgpu::Buffer,
) -> wgpu::BindGroup {
    device.create_bind_group(&wgpu::BindGroupDescriptor {
        label: Some("morf field bind group"),
        layout,
        entries: &[
            wgpu::BindGroupEntry {
                binding: 0,
                resource: viewport.as_entire_binding(),
            },
            wgpu::BindGroupEntry {
                binding: 1,
                resource: layers.as_entire_binding(),
            },
            wgpu::BindGroupEntry {
                binding: 2,
                resource: materials.as_entire_binding(),
            },
            wgpu::BindGroupEntry {
                binding: 3,
                resource: outlines.as_entire_binding(),
            },
        ],
    })
}

/// The uniform buffer one shader's parameters live in.
pub(crate) fn create_shader_uniform_buffer(device: &wgpu::Device, size: u32) -> wgpu::Buffer {
    device.create_buffer(&wgpu::BufferDescriptor {
        label: Some("morf shader uniforms"),
        // A uniform binding has a minimum size whatever the shader declared, so
        // a parameterless shader still gets a block rather than a zero-length
        // buffer wgpu will refuse to bind.
        size: u64::from(size.max(16)),
        usage: wgpu::BufferUsages::UNIFORM | wgpu::BufferUsages::COPY_DST,
        mapped_at_creation: false,
    })
}

pub(crate) fn create_shader_bind_group(
    device: &wgpu::Device,
    layout: &wgpu::BindGroupLayout,
    uniforms: &wgpu::Buffer,
) -> wgpu::BindGroup {
    device.create_bind_group(&wgpu::BindGroupDescriptor {
        label: Some("morf shader bind group"),
        layout,
        entries: &[wgpu::BindGroupEntry {
            binding: 0,
            resource: uniforms.as_entire_binding(),
        }],
    })
}

#[cfg(test)]
mod variant_tests {
    use super::FieldVariant;
    use crate::Shape;
    use crate::gpu::field_tests::{field_command, field_layer};

    #[test]
    fn specialisation_preserves_outlines_and_partial_opacity() {
        let mut scene = morf_scene::Scene::default();
        let node = scene.create(morf_scene::Element::Sdf);
        let mut layer = field_layer(0.0, 0.0, 100.0, Shape::Box);
        let variant = |layer| FieldVariant::for_command(&field_command(node, vec![layer]));
        assert_eq!(variant(layer.clone()), FieldVariant::OneBox);
        layer.opacity = 0.5;
        assert_eq!(variant(layer.clone()), FieldVariant::BoxesUniform);
        layer.opacity = 0.0;
        assert_eq!(variant(layer.clone()), FieldVariant::BoxesOpaque);
        layer.opacity = 1.0;
        layer.morph_to = Shape::Polygon;
        layer.morph = 0.5;
        assert_eq!(variant(layer.clone()), FieldVariant::General);
        layer.morph = 0.0;
        layer.shape = Shape::Polygon;
        assert_eq!(variant(layer), FieldVariant::General);
    }
}
