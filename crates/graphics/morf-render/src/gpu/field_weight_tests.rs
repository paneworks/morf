//! How much code the field shader is once a driver has inlined every call.
//! NVIDIA's compiles each call as a copy, and its time grows faster than
//! the count: at 20 copies of every shape one pipeline took ten seconds.

use wgpu::naga::{Block, Function, Handle, Module, Statement};

/// Expressions a function holds with every call it makes copied into it.
fn weight(module: &Module, function: &Function) -> usize {
    function.expressions.len() + block_weight(module, &function.body)
}

fn block_weight(module: &Module, block: &Block) -> usize {
    let called = |handle: Handle<Function>| weight(module, &module.functions[handle]);
    block
        .iter()
        .map(|statement| match statement {
            Statement::Call { function, .. } => called(*function),
            Statement::Block(inner) => block_weight(module, inner),
            Statement::If { accept, reject, .. } => {
                block_weight(module, accept) + block_weight(module, reject)
            }
            Statement::Switch { cases, .. } => cases
                .iter()
                .map(|case| block_weight(module, &case.body))
                .sum(),
            Statement::Loop {
                body, continuing, ..
            } => block_weight(module, body) + block_weight(module, continuing),
            _ => 0,
        })
        .sum()
}

fn inlined_weight(body: &str) -> usize {
    let source = super::shaders::field_shader_source(body, None, false, None).unwrap();
    let module = wgpu::naga::front::wgsl::parse_str(&source).unwrap();
    let entry = module
        .entry_points
        .iter()
        .find(|entry| entry.name == "fs_main")
        .unwrap();
    weight(&module, &entry.function)
}

#[test]
fn the_field_shader_stays_small_once_inlined() {
    let weight = inlined_weight(morf_paint::FIELD_WGSL);
    assert!(
        weight < 40_000,
        "{weight} expressions inlined: call a shape once in a loop rather than twice"
    );
}
