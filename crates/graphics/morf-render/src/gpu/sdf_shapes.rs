//! Shapes a configuration registers: each a WGSL distance function spliced
//! into the field shader, checked on its own before it joins the others,
//! and drawn by one pipeline of the field shader with all of them in it.

use super::backend_types::*;
use super::field_pass::*;
use super::shaders::SHAPE_HOOK;

/// One registered shape, as the renderer is handed it.
#[derive(Clone, Copy, Debug)]
pub struct SdfShapeRegistration<'a> {
    /// The id the scene gave it, which its layers carry.
    pub id: u16,
    pub name: &'a str,
    /// The body of a function of `p` (from the layer's centre) and `half`
    /// (its half width and height), both in logical pixels, returning the
    /// signed distance; a body with no `return` is one expression.
    pub wgsl: &'a str,
    /// The parameter names, bound in the function as `f32`s in this order.
    pub params: &'a [String],
}

/// The WGSL function one shape becomes.
fn shape_function(shape: &SdfShapeRegistration<'_>) -> String {
    let lets: String = shape
        .params
        .iter()
        .zip(["x", "y", "z", "w"])
        .map(|(name, lane)| format!("    let {name} = morf_params.{lane};\n"))
        .collect();
    let returns = shape
        .wgsl
        .split(|c: char| !c.is_alphanumeric() && c != '_')
        .any(|word| word == "return");
    let body = if returns {
        shape.wgsl.trim().to_owned()
    } else {
        format!("return {};", shape.wgsl.trim().trim_end_matches(';'))
    };
    format!(
        "fn morf_sdf_shape_{}(p: vec2<f32>, half: vec2<f32>, morf_params: vec4<f32>) -> f32 {{\n{lets}    {body}\n}}\n",
        shape.id
    )
}

/// The field shader with `shapes` (id and function) spliced into its hook.
pub(crate) fn with_shapes(source: &str, shapes: &[(u16, String)]) -> Option<String> {
    if source.matches(SHAPE_HOOK).count() != 1 {
        return None;
    }
    let cases: String = shapes
        .iter()
        .map(|(id, _)| {
            format!("        case {id}u: {{ return morf_sdf_shape_{id}(p, half, params); }}\n")
        })
        .collect();
    let switch = format!(
        "    switch id {{\n{cases}        default: {{}}\n    }}\n    return sd_box(p, half, vec4<f32>(0.0));"
    );
    let functions: String = shapes
        .iter()
        .map(|(_, function)| function.as_str())
        .collect();
    Some(format!(
        "{functions}\n{}",
        source.replacen(SHAPE_HOOK, &switch, 1)
    ))
}

impl WgpuBackend {
    /// Registers the configuration's shapes, replacing any registered before,
    /// and builds the pipeline that draws them. A shape whose function the
    /// GPU refuses is drawn as its box instead, and logged; its name is among
    /// those returned.
    pub fn register_sdf_shapes(&mut self, shapes: &[SdfShapeRegistration<'_>]) -> Vec<String> {
        let mut valid = Vec::new();
        let mut refused = Vec::new();
        for shape in shapes {
            let function = shape_function(shape);
            match self.check_shape(&function, shape.id) {
                Ok(()) => valid.push((shape.id, function)),
                Err(error) => {
                    eprintln!(
                        "morf: gpu: shape `{}` is drawn as a box: {error}",
                        shape.name
                    );
                    refused.push(shape.name.to_owned());
                }
            }
        }
        let source = (!valid.is_empty())
            .then(|| with_shapes(morf_paint::FIELD_WGSL, &valid))
            .flatten();
        if source != self.shape_source {
            self.shape_source = source;
            self.build_shape_pipeline();
            if !self.registered.is_empty() {
                self.rebuild_shaders();
            }
        }
        refused
    }

    /// Compiles the field shader with one shape in it, for the GPU's verdict.
    fn check_shape(&self, function: &str, id: u16) -> Result<(), String> {
        let source = with_shapes(morf_paint::FIELD_WGSL, &[(id, function.to_owned())])
            .ok_or("the field shader has no hook for shapes")?;
        let source = super::shaders::shader_source(&source);
        let scope = self.device.push_error_scope(wgpu::ErrorFilter::Validation);
        let _module = self
            .device
            .create_shader_module(wgpu::ShaderModuleDescriptor {
                label: Some("morf shape check"),
                source: wgpu::ShaderSource::Wgsl(source.into()),
            });
        match super::backend_init::ready(scope.pop()) {
            Some(error) => Err(error.to_string()),
            None => Ok(()),
        }
    }

    /// Builds the pipeline that draws fields with registered shapes in them,
    /// in this backend's space, through the shared pipeline cache.
    pub(crate) fn build_shape_pipeline(&mut self) {
        self.shape_pipeline = None;
        let Some(source) = self.shape_source.as_deref() else {
            return;
        };
        let scope = self.device.push_error_scope(wgpu::ErrorFilter::Validation);
        let pipeline = build_field_pipeline(
            &self.device,
            FieldPipeline {
                variant: FieldVariant::Custom,
                layout: &self.field_layout,
                shader_layout: &self.field_shader_layout,
                user: None,
                owns_coverage: false,
                vertex: None,
                textures: None,
                data: None,
                space: self.space,
                shapes: Some(source),
            },
            self.shared.pipeline_cache(),
        );
        if let Some(error) = super::backend_init::ready(scope.pop()) {
            eprintln!(
                "morf: gpu: the shape pipeline was refused, shapes are drawn as boxes: {error}"
            );
            return;
        }
        self.shared.flush_pipeline_cache();
        self.shape_pipeline = pipeline;
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_body_without_return_is_one_expression() {
        let params = ["radius".to_owned()];
        let shape = SdfShapeRegistration {
            id: 3,
            name: "dot",
            wgsl: "length(p) - radius",
            params: &params,
        };
        let function = shape_function(&shape);
        assert!(
            function.contains("let radius = morf_params.x;"),
            "{function}"
        );
        assert!(
            function.contains("return length(p) - radius;"),
            "{function}"
        );
        let spliced = with_shapes(morf_paint::FIELD_WGSL, &[(3, function)]).unwrap();
        assert!(spliced.contains("case 3u: { return morf_sdf_shape_3(p, half, params); }"));
        assert!(!spliced.contains(SHAPE_HOOK));
    }
}
