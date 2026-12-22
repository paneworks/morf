//! Shapes a configuration registers, in WGSL or in Lua: drawn by their own
//! function in logical pixels, with their parameters, as a box when refused,
//! and one in Lua exactly where its CPU half measures it.

use super::field_pass::FieldVariant;
use super::field_tests::{alpha_at, field_command, field_layer, read_back, read_frame};
use crate::{DamageRect, DrawList, RenderBackend, SdfShapeRegistration, Shape};

const SIZE: u32 = 64;

/// A diamond touching the middle of each side, pulled in by `inset`.
const DIAMOND: &str = "abs(p.x) + abs(p.y) - (min(half.x, half.y) - inset)";

fn list(shape: Shape, inset: f32) -> DrawList {
    let mut scene = morf_scene::Scene::new();
    let node = scene.create(morf_scene::Element::Sdf);
    let mut layer = field_layer(0.0, 0.0, 64.0, shape);
    layer.custom = [inset, 0.0, 0.0, 0.0];
    DrawList {
        commands: vec![field_command(node, vec![layer])],
        layers: Vec::new(),
    }
}

fn register(backend: &mut super::WgpuBackend, shapes: &[(u16, &str, &str)]) -> Vec<String> {
    let params = ["inset".to_owned()];
    let registrations: Vec<_> = shapes
        .iter()
        .map(|(id, name, wgsl)| SdfShapeRegistration {
            id: *id,
            name,
            wgsl,
            params: &params,
        })
        .collect();
    backend.register_sdf_shapes(&registrations)
}

#[test]
fn a_registered_shape_draws_with_the_general_constants() {
    let mut scene = morf_scene::Scene::new();
    let node = scene.create(morf_scene::Element::Sdf);
    let mut layer = field_layer(0.0, 0.0, 64.0, Shape::Box);
    let variant = |layer| FieldVariant::for_command(&field_command(node, vec![layer]));
    layer.morph_to = Shape::Custom(0);
    layer.morph = 0.5;
    assert_eq!(variant(layer.clone()), FieldVariant::Custom);
    layer.morph = 0.0;
    assert_eq!(variant(layer.clone()), FieldVariant::OneBox);
    layer.shape = Shape::Custom(2);
    assert_eq!(variant(layer), FieldVariant::Custom);
    assert_eq!(Shape::Custom(2).code(), morf_value::region::CUSTOM_CODE + 2);
    assert!(
        morf_paint::FIELD_WGSL.contains(&format!("kind >= {}u", morf_value::region::CUSTOM_CODE))
    );
}

#[test]
#[ignore = "requires a GPU adapter"]
fn a_registered_shape_draws_its_own_distance_with_its_parameters() {
    require_gpu!();
    let mut backend = pollster::block_on(super::WgpuBackend::new(SIZE, SIZE)).unwrap();
    assert!(register(&mut backend, &[(0, "diamond", DIAMOND)]).is_empty());
    let drawn = read_frame(&mut backend, &list(Shape::Custom(0), 0.0), SIZE);
    assert!(alpha_at(&drawn, SIZE, 32, 32) > 250, "the centre is inside");
    assert!(
        alpha_at(&drawn, SIZE, 2, 32) > 200,
        "the left point reaches the edge"
    );
    assert_eq!(alpha_at(&drawn, SIZE, 6, 6), 0, "a box's corner is outside");
    let inset = read_frame(&mut backend, &list(Shape::Custom(0), 8.0), SIZE);
    assert_eq!(
        alpha_at(&inset, SIZE, 2, 32),
        0,
        "the parameter pulls it in"
    );
    assert!(alpha_at(&inset, SIZE, 32, 32) > 250);
}

#[test]
#[ignore = "requires a GPU adapter"]
fn a_registered_shape_measures_in_logical_pixels() {
    require_gpu!();
    let size = SIZE * 2;
    let mut backend = pollster::block_on(super::WgpuBackend::new(size, size)).unwrap();
    register(&mut backend, &[(0, "diamond", DIAMOND)]);
    let damage = [DamageRect {
        x: 0,
        y: 0,
        width: size,
        height: size,
    }];
    backend
        .render(&list(Shape::Custom(0), 8.0), &damage, 240)
        .unwrap();
    let drawn = read_back(&mut backend, size);
    assert_eq!(alpha_at(&drawn, size, 12, 64), 0, "eight logical pixels in");
    assert!(alpha_at(&drawn, size, 24, 64) > 250);
}

#[test]
#[ignore = "requires a GPU adapter"]
fn a_refused_function_is_drawn_as_its_box() {
    require_gpu!();
    let mut backend = pollster::block_on(super::WgpuBackend::new(SIZE, SIZE)).unwrap();
    let unregistered = read_frame(&mut backend, &list(Shape::Custom(0), 0.0), SIZE);
    assert!(
        alpha_at(&unregistered, SIZE, 6, 6) > 250,
        "nothing registered: a box"
    );
    let refused = register(
        &mut backend,
        &[(0, "broken", "this is not wgsl"), (1, "diamond", DIAMOND)],
    );
    assert_eq!(refused, ["broken"]);
    let broken = read_frame(&mut backend, &list(Shape::Custom(0), 0.0), SIZE);
    assert!(
        alpha_at(&broken, SIZE, 6, 6) > 250,
        "the refused shape is its box"
    );
    let diamond = read_frame(&mut backend, &list(Shape::Custom(1), 0.0), SIZE);
    assert_eq!(alpha_at(&diamond, SIZE, 6, 6), 0, "the others still draw");
}

/// Shapes in Lua whose GPU and CPU halves are compared, each with `inset`.
const WRITTEN_IN_LUA: [(&str, &str); 3] = [
    (
        "hexagon",
        "function distance(p, half, inset)
           local q = abs(p)
           local k = 12 / max(half.y, 0.001)
           return max(q.y - half.y, (q.x + q.y * k - half.x) / sqrt(1 + k * k)) + inset
         end",
    ),
    (
        "flower",
        "function distance(p, half, inset)
           local best = length(p) - half.x * 0.3
           for i = 0, 5 do
             local a = i * math.pi / 3
             best = min(best, length(p - vec2(cos(a), sin(a)) * half * 0.6) - half.x * 0.3)
           end
           return best + inset
         end",
    ),
    (
        "ticket",
        "function distance(p, half, inset)
           local box = abs(p) - half
           local d = max(box.x, box.y)
           if p.x < 0 and p.y < 0 then
             d = max(d, 14 - length(p + half))
           elseif not (p.x > half.x / 2) then
             d = select(d, max(d, p.y - half.y / 2), p.y > 0)
           end
           return d + inset
         end",
    ),
];

#[test]
#[ignore = "requires a GPU adapter"]
fn a_shape_in_lua_paints_exactly_where_its_cpu_half_says() {
    require_gpu!();
    let mut backend = pollster::block_on(super::WgpuBackend::new(SIZE, SIZE)).unwrap();
    let half = SIZE as f32 / 2.0;
    for (name, source) in WRITTEN_IN_LUA {
        let shape = morf_shader::compile_shape(source, &["inset".to_owned()])
            .unwrap_or_else(|found| panic!("{}", morf_shader::report(name, &found)));
        let refused = register(&mut backend, &[(0, name, &shape.wgsl)]);
        assert!(
            refused.is_empty(),
            "the GPU refused {name}:\n{}",
            shape.wgsl
        );
        for inset in [0.0f32, 4.0] {
            let drawn = read_frame(&mut backend, &list(Shape::Custom(0), inset), SIZE);
            let (mut inside, mut outside) = (0, 0);
            for (x, y) in (0..SIZE).flat_map(|y| (0..SIZE).map(move |x| (x, y))) {
                let point = [x as f32 + 0.5 - half, y as f32 + 0.5 - half];
                let signed = shape.distance(point, [half; 2], |_| inset).unwrap();
                let alpha = alpha_at(&drawn, SIZE, x, y);
                if signed < -1.5 {
                    inside += 1;
                    assert_eq!(alpha, 255, "{name}: {signed:.2} px inside at ({x}, {y})");
                } else if signed > 1.5 {
                    outside += 1;
                    assert_eq!(alpha, 0, "{name}: {signed:.2} px outside at ({x}, {y})");
                }
            }
            assert!(
                inside > 200 && outside > 100,
                "{name}: {inside} in, {outside} out"
            );
        }
    }
}
