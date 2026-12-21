use morf_scene::NodeHandle;

use crate::ShaderBinding;

use super::backend_types::*;
use super::shader_registry::create_shader_instance;

// Shader sources, with the shared distance functions in front of them.

/// Builds a shader source with `shape.wgsl` prepended.
///
/// WGSL has no `#include`, so a function every shader needs has to be pasted
/// into every shader — either by hand, which is how three copies of the rounded
/// box drifted apart, or here, once, at the point the module is created.
pub(crate) fn shader_source(body: &str) -> String {
    let mut source = String::with_capacity(SHARED_SHAPES.len() + body.len() + 1);
    source.push_str(SHARED_SHAPES);
    source.push('\n');
    source.push_str(body);
    source
}

pub(crate) const SHARED_SHAPES: &str = include_str!("../shape.wgsl");

/// The default hook bodies, replaced when a configuration attaches a shader.
///
/// Each is a whole line carrying an explicit marker, so an edit to the WGSL
/// around it cannot make a splice silently match nothing or the wrong line.
pub(crate) const FILL_HOOK: &str = "    return base; // morf-hook: fill";
pub(crate) const COVERAGE_HOOK: &str = "    return filled; // morf-hook: coverage";
pub(crate) const VERTEX_HOOK: &str = "    return corner; // morf-hook: vertex";
pub(crate) const EFFECT_HOOK: &str = "    return sampled; // morf-hook: effect";
/// The registered shapes' switch, spliced when a configuration registers any.
pub(crate) const SHAPE_HOOK: &str =
    "    return sd_box(p, half, vec4<f32>(0.0)); // morf-hook: shape";

/// The hooks `field.wgsl` and `glyph.wgsl` must each hold exactly once.
pub(crate) const FIELD_HOOKS: [&str; 3] = [FILL_HOOK, COVERAGE_HOOK, VERTEX_HOOK];
pub(crate) const GLYPH_HOOKS: [&str; 1] = [EFFECT_HOOK];

/// Whether every hook appears in `source` exactly once.
pub(crate) fn hooks_intact(source: &str, hooks: &[&str]) -> bool {
    hooks.iter().all(|hook| source.matches(hook).count() == 1)
}

/// Replaces a hook line, or `None` when the source does not hold it once.
fn splice(source: &str, hook: &str, with: &str) -> Option<String> {
    (source.matches(hook).count() == 1).then(|| source.replacen(hook, with, 1))
}

/// Builds the field shader with a configuration's own shader spliced in.
///
/// The generated module is appended and the hook's body is replaced with a call
/// into it. A distinct pipeline per shader rather than a branch on a uniform:
/// WGSL cannot swap a function at run time, and a branch would make every node
/// without a shader pay for the ones that have one.
///
/// Returns `None` when the hook is missing, which can only mean `field.wgsl`
/// was edited without this — better a clear failure at startup than a shader
/// that silently never runs.
pub(crate) fn field_shader_source(
    body: &str,
    shader: Option<&str>,
    owns_coverage: bool,
    vertex: Option<&str>,
) -> Option<String> {
    let base = shader_source(body);
    debug_assert!(
        hooks_intact(&base, &FIELD_HOOKS),
        "field.wgsl must hold each hook marker exactly once"
    );
    // A vertex displacement is spliced whether or not there is also a fragment
    // shader: moving a node and colouring it are separate things a
    // configuration may want either of.
    let base = match vertex {
        None => base,
        Some(vertex) => {
            // Both stages compile to a function called `morf_shader_main`, and
            // a module cannot hold two. The vertex one is renamed on the way
            // in, which is cheaper than teaching the compiler which stage it is
            // emitting for a second time.
            let vertex = vertex.replace("morf_shader_main", "morf_vertex_main");
            let hooked = splice(
                &base,
                VERTEX_HOOK,
                "    return morf_vertex_main(corner, size, time);",
            )?;
            format!("{vertex}\n{hooked}")
        }
    };
    let Some(shader) = shader else {
        return Some(base);
    };
    let mut hooked = splice(
        &base,
        FILL_HOOK,
        "    return morf_shader_main(uv, local, coverage, base);",
    )?;
    if owns_coverage {
        // A surface shader decides its own alpha, so the field's coverage is
        // not consulted at all — which is what stops a shaped node and a
        // surface shader from each half-deciding what is drawn.
        hooked = splice(&hooked, COVERAGE_HOOK, "    return shader_alpha;")?;
    }
    Some(format!("{shader}\n{hooked}"))
}

impl WgpuBackend {
    /// Releases everything this backend holds for nodes that no longer exist.
    ///
    /// A shaped text buffer is not small — cosmic-text keeps the runs and the
    /// per-glyph vectors, and the cache holds one per Text node ever measured.
    /// Nothing in the scene can reach in here to drop one, so without this call
    /// every view switch, Loader swap and list recycle leaks one per node for
    /// the life of the process.
    pub fn forget_nodes(&mut self, nodes: &[NodeHandle]) {
        for node in nodes {
            self.text.remove(*node);
            self.warmed_text.remove(node);
        }
    }
}

/// Builds a shader source for a pass that covers the whole target.
///
/// These want the full-screen triangle rather than the shape functions, and
/// define their own `VertexOutput`, so they take a different prelude.
pub(crate) fn fullscreen_source(body: &str) -> String {
    let mut source = String::with_capacity(FULLSCREEN.len() + body.len() + 1);
    source.push_str(FULLSCREEN);
    source.push('\n');
    source.push_str(body);
    source
}

pub(crate) const FULLSCREEN: &str = include_str!("../fullscreen.wgsl");

impl WgpuBackend {
    /// Writes each shaded node's uniform block and data for this frame.
    ///
    /// The frame's own values — the clock and the surface size — sit at a fixed
    /// offset the compiler reserved, so writing them does not depend on what a
    /// particular shader declared afterwards. Parameters go at the offsets the
    /// compiler computed, which is the same computation the generated WGSL was
    /// built from, so the two cannot drift.
    ///
    /// One block per node rather than per program. Every `write_buffer` lands
    /// before any of the frame's commands run, so nodes sharing one block would
    /// all draw with whichever was written last — which is how a row of bars
    /// wearing one shader came out as one bar drawn many times. Each node's
    /// buffers are made the first frame it draws with a program, kept while it
    /// does, and dropped the first frame it no longer does; the pipeline stays
    /// the program's.
    ///
    /// Layers are read alongside the commands because an effect shader is a
    /// different thing in two ways that both land here: its parameters live on
    /// the layer it turned into rather than on any command, and it is
    /// registered in its own table because it splices into a different
    /// pipeline. Looking only at the commands and only at `shaders` left every
    /// effect in the session reading zeros for everything it declared, which
    /// looks exactly like an effect that does nothing.
    pub(crate) fn write_shader_uniforms(&mut self, list: &crate::DrawList, scale_120: u32) {
        // The clock rides in the viewport uniform's third slot so the *vertex*
        // stage can read it: a shader that displaces a corner needs the time
        // before there is a fragment to hand it to.
        let viewport = [self.width as f32, self.height as f32, self.elapsed, 0.0];
        self.queue
            .write_buffer(&self.viewport_buffer, 0, bytemuck::cast_slice(&viewport));
        if self.shaders.is_empty() && self.effect_shaders.is_empty() {
            self.shader_instances.clear();
            return;
        }
        self.shader_frame += 1;
        let frame = self.shader_frame;
        let scale = scale_120.max(1) as f32 / 120.0;
        let header = [
            self.width as f32 / scale,
            self.height as f32 / scale,
            self.elapsed,
            0.0,
        ];
        let commands = list.commands.iter().filter_map(|command| {
            command_shader(command).map(|binding| (command.node(), binding, false))
        });
        let layers = list.layers.iter().filter_map(|layer| {
            layer
                .shader
                .as_ref()
                .map(|binding| (layer.node, binding, true))
        });
        for (node, binding, effect) in commands.chain(layers) {
            let registry = if effect {
                &self.effect_shaders
            } else {
                &self.shaders
            };
            let Some(program) = registry.get(&binding.program) else {
                continue;
            };
            let key = ShaderInstanceKey {
                node,
                program: binding.program,
                effect,
            };
            let instance = self.shader_instances.entry(key).or_insert_with(|| {
                create_shader_instance(&self.device, &self.field_shader_layout, program, frame)
            });
            instance.frame = frame;
            Self::write_shader_block(&self.queue, program, instance, binding, &header);
        }
        // A node that went away, or took its shader off, or changed to
        // another, leaves its buffers behind: drop them, or a list that
        // recycles its rows would grow this without end.
        if self
            .shader_instances
            .values()
            .any(|instance| instance.frame != frame)
        {
            self.shader_instances
                .retain(|_, instance| instance.frame == frame);
        }
    }

    /// The buffers a command or a layer draws its shader with this frame.
    ///
    /// `None` when it wears none, or a program nothing registered, which the
    /// draw treats as no shader at all.
    pub(crate) fn shader_instance(
        &self,
        node: NodeHandle,
        binding: Option<&ShaderBinding>,
        effect: bool,
    ) -> Option<(&ShaderProgram, &ShaderInstance)> {
        let binding = binding?;
        let registry = if effect {
            &self.effect_shaders
        } else {
            &self.shaders
        };
        let program = registry.get(&binding.program)?;
        let instance = self.shader_instances.get(&ShaderInstanceKey {
            node,
            program: binding.program,
            effect,
        })?;
        Some((program, instance))
    }

    /// Fills one node's uniform block: the frame's own values, then whatever
    /// the configuration declared, at the offsets the compiler computed.
    fn write_shader_block(
        queue: &wgpu::Queue,
        program: &ShaderProgram,
        instance: &ShaderInstance,
        binding: &ShaderBinding,
        header: &[f32; 4],
    ) {
        let mut block = vec![0u8; program.size as usize];
        block[..16].copy_from_slice(bytemuck::cast_slice(header));
        for (index, offset) in program.offsets.iter().enumerate() {
            let Some(value) = binding.params.get(index) else {
                break;
            };
            let start = *offset as usize;
            if start + 4 <= block.len() {
                block[start..start + 4].copy_from_slice(&value.to_le_bytes());
            }
        }
        queue.write_buffer(&instance.uniforms, 0, &block);
        // Data blocks are the configuration's own numbers, written whole each
        // frame: they are small, and a diff would cost more to track than the
        // write costs to do. A block given more values than it declared is
        // cut to its length rather than written past its end.
        if let Some((buffers, _)) = &instance.data {
            for (buffer, values) in buffers.iter().zip(&binding.data) {
                let room = (buffer.size() / 4) as usize;
                let values = &values[..values.len().min(room)];
                if !values.is_empty() {
                    queue.write_buffer(buffer, 0, bytemuck::cast_slice(values));
                }
            }
        }
    }
}

/// The shader a command wears, if it is one that can wear one.
pub(crate) fn command_shader(command: &crate::DrawCommand) -> Option<&ShaderBinding> {
    match command {
        crate::DrawCommand::Field { shader, .. } | crate::DrawCommand::Quad { shader, .. } => {
            shader.as_ref()
        }
        _ => None,
    }
}

/// Builds the glyph shader with a configuration's effect shader spliced in.
///
/// The effect shader sees what the layer already rendered and returns what
/// should be composited instead, so a distortion samples around the point it
/// was asked about rather than only at it.
pub(crate) fn effect_shader_source(body: &str, shader: Option<&str>) -> Option<String> {
    let base = shader_source(body);
    debug_assert!(
        hooks_intact(&base, &GLYPH_HOOKS),
        "glyph.wgsl must hold its hook marker exactly once"
    );
    let Some(shader) = shader else {
        return Some(base);
    };
    let hooked = splice(
        &base,
        EFFECT_HOOK,
        "    return morf_shader_main(uv, uv, sampled.a, sampled);",
    )?;
    Some(format!("{shader}\n{hooked}"))
}

#[cfg(test)]
mod tests {
    use super::*;

    const FIELD: &str = morf_paint::FIELD_WGSL;
    const GLYPH: &str = include_str!("../glyph.wgsl");

    #[test]
    fn every_hook_marker_appears_exactly_once() {
        for hook in FIELD_HOOKS {
            assert_eq!(FIELD.matches(hook).count(), 1, "field.wgsl: {hook}");
        }
        for hook in GLYPH_HOOKS {
            assert_eq!(GLYPH.matches(hook).count(), 1, "glyph.wgsl: {hook}");
        }
        assert_eq!(
            FIELD.matches(SHAPE_HOOK).count(),
            1,
            "field.wgsl: {SHAPE_HOOK}"
        );
        assert_eq!(FIELD.matches("morf-hook:").count(), FIELD_HOOKS.len() + 1);
        assert_eq!(GLYPH.matches("morf-hook:").count(), GLYPH_HOOKS.len());
    }

    #[test]
    fn every_hook_is_replaced_when_a_shader_is_spliced() {
        let shaped = super::super::sdf_shapes::with_shapes(FIELD, &[]).expect("shapes splice");
        let field = field_shader_source(&shaped, Some("// user"), true, Some("// vertex"))
            .expect("the field hooks splice");
        assert!(!field.contains("morf-hook:"), "{field}");
        let glyph = effect_shader_source(GLYPH, Some("// user")).expect("the glyph hook splices");
        assert!(!glyph.contains("morf-hook:"));
    }

    #[test]
    fn a_missing_or_doubled_marker_refuses_to_splice() {
        assert_eq!(splice("nothing here", FILL_HOOK, "x"), None);
        let doubled = format!("{FILL_HOOK}\n{FILL_HOOK}");
        assert_eq!(splice(&doubled, FILL_HOOK, "x"), None);
        assert!(!hooks_intact(&doubled, &[FILL_HOOK]));
    }
}
