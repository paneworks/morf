//! Distance functions written in Lua: one source, compiled to the WGSL a
//! field draws with and to steps the CPU runs for presses and input regions.

use luna::compiler::{interning::BasicInterner, parser::parse_chunk};

use crate::diagnostics::Diagnostic;
use crate::emit::emit_shape;
use crate::ir::{self, Binding};
use crate::limits::MAX_SOURCE_BYTES;
use crate::shape_steps::Steps;
use crate::types::Type;
use crate::{loop_work, lower, validate};

/// The function a shape's source defines.
const ENTRY: &str = "distance";

/// A compiled distance function.
#[derive(Clone, Debug)]
pub struct ShapeFunction {
    /// The body of a WGSL function of `p` and `half` (`vec2<f32>`) and the
    /// parameters (`f32`) by name, returning the signed distance.
    pub wgsl: String,
    /// The parameters the function takes, in its own order.
    params: Vec<String>,
    steps: Steps,
}

impl ShapeFunction {
    /// The signed distance at `p` from the centre of a layer `half` wide and
    /// high; `param` gives each parameter by name. `None` when it is no
    /// finite number.
    pub fn distance(
        &self,
        p: [f32; 2],
        half: [f32; 2],
        param: impl Fn(&str) -> f32,
    ) -> Option<f32> {
        let mut inputs = Vec::with_capacity(self.params.len() + 2);
        inputs.push([p[0], p[1], 0.0, 0.0]);
        inputs.push([half[0], half[1], 0.0, 0.0]);
        inputs.extend(self.params.iter().map(|name| [param(name); 4]));
        self.steps.run(&inputs).filter(|value| value.is_finite())
    }
}

/// Compiles `function distance(p, half, ...)`, whose arguments past the
/// second are among `declared`, in any order.
pub fn compile_shape(source: &str, declared: &[String]) -> Result<ShapeFunction, Vec<Diagnostic>> {
    if source.len() > MAX_SOURCE_BYTES {
        return Err(vec![Diagnostic::new(
            1,
            format!(
                "the shape is {} bytes, over the {MAX_SOURCE_BYTES} limit",
                source.len()
            ),
        )]);
    }
    let chunk = parse_chunk(source.as_bytes(), BasicInterner::default()).map_err(|error| {
        vec![Diagnostic::new(
            lower::line_of(error.line_number),
            error.kind.to_string(),
        )]
    })?;
    let mut diagnostics = Vec::new();
    let functions = lower::functions(&chunk, ENTRY, &mut diagnostics);
    if let Some((name, _)) = functions.helpers.first() {
        diagnostics.push(
            Diagnostic::new(1, format!("a shape is one function, so not `{name}` too"))
                .note("write its arithmetic where it is used"),
        );
    }
    let Some(definition) = functions.entry else {
        return Err(diagnostics);
    };
    let line = functions.entry_line;
    let taken: Vec<String> = definition.parameters.iter().map(lower::text).collect();
    let params = arguments(
        &taken,
        declared,
        definition.has_varargs,
        line,
        &mut diagnostics,
    );
    let inputs = inputs(&params);

    let mut lowerer = lower::Lowerer::new(&inputs, &[]);
    lowerer.diagnostics = diagnostics;
    let mut body = lowerer.block(&definition.body);
    body.resolve_mutability();
    if let Some(at) = lowerer.takes_derivative.or(lowerer.samples_behind) {
        lowerer.error_note(
            at,
            "a shape cannot read the pixels round it",
            "it is measured one point at a time, on the CPU too",
        );
    }
    let program = ir::Program {
        entry: ir::Function {
            returns: Type::F32,
            body,
        },
        helpers: Vec::new(),
        inputs: inputs.clone(),
        params: Vec::new(),
        reads_time: false,
        samples_behind: None,
        takes_derivative: None,
        entry_line: line,
        textures: Vec::new(),
        data: Vec::new(),
    };
    let mut diagnostics = lowerer.diagnostics;
    validate::check_shape(&program, &mut diagnostics);
    loop_work::check(&program, &mut diagnostics);
    let steps = Steps::build(&program.entry.body, line, &mut diagnostics);
    if !diagnostics.is_empty() {
        return Err(diagnostics);
    }
    Ok(ShapeFunction {
        wgsl: emit_shape(&program),
        params,
        steps,
    })
}

/// The function's parameters past `p` and `half`, each of them declared.
fn arguments(
    taken: &[String],
    declared: &[String],
    varargs: bool,
    line: u32,
    diagnostics: &mut Vec<Diagnostic>,
) -> Vec<String> {
    if varargs
        || taken.first().is_none_or(|name| name != "p")
        || taken.get(1).is_none_or(|name| name != "half")
    {
        diagnostics.push(
            Diagnostic::new(line, "a shape's function takes `p` and `half` first")
                .note("write `function distance(p, half)`, then its parameters by name"),
        );
    }
    let params: Vec<String> = taken.iter().skip(2).cloned().collect();
    for name in &params {
        if !declared.contains(name) {
            diagnostics.push(
                Diagnostic::new(line, format!("`{name}` is not among the shape's params"))
                    .note(format!("declare it: `params = {{ {name} = 0 }}`")),
            );
        }
    }
    params
}

fn inputs(params: &[String]) -> Vec<Binding> {
    let point = |name: &str| Binding {
        name: name.to_owned(),
        ty: Type::Vec2,
    };
    let mut inputs = vec![point("p"), point("half")];
    inputs.extend(params.iter().map(|name| Binding {
        name: name.clone(),
        ty: Type::F32,
    }));
    inputs
}
