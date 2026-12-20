//! Every shader that reads the field's layer and material buffers declares
//! them as the CPU packs them.

use std::mem::size_of;

use crate::{SdfFieldLayer, SdfFieldMaterial};

/// How many vectors the struct `name` in `source` holds, an array of `n`
/// counting `n` times its element.
fn vectors(source: &str, name: &str) -> usize {
    let start = source
        .find(&format!("struct {name} {{"))
        .unwrap_or_else(|| panic!("no struct {name}"));
    let end = start + source[start..].find("};").expect("a closed struct");
    source[start..end]
        .lines()
        .map(str::trim)
        .filter(|line| !line.starts_with("//"))
        .map(|line| match line.split_once("array<") {
            Some((_, array)) => {
                let (element, count) = array.rsplit_once(", ").expect("an array length");
                let count: usize = count
                    .trim_end_matches(',')
                    .trim_end_matches('>')
                    .parse()
                    .unwrap();
                let each = if element == "vec4<f32>" {
                    1
                } else {
                    vectors(source, element)
                };
                each * count
            }
            None => usize::from(line.ends_with("vec4<f32>,")),
        })
        .sum()
}

#[test]
fn the_field_and_quad_shaders_read_the_layout_the_cpu_packs() {
    let quad = include_str!("../quad.wgsl");
    for (source, what) in [(morf_paint::FIELD_WGSL, "field"), (quad, "quad")] {
        assert_eq!(
            vectors(source, "Layer") * 16,
            size_of::<SdfFieldLayer>(),
            "{what} layer"
        );
        assert_eq!(
            vectors(source, "Material") * 16,
            size_of::<SdfFieldMaterial>(),
            "{what} material"
        );
    }
}
