//! Shapes written in Lua: what the GPU is given, and what the CPU measures.

use super::*;

fn shape(source: &str, params: &[&str]) -> ShapeFunction {
    let params: Vec<String> = params.iter().map(|name| (*name).to_owned()).collect();
    compile_shape(source, &params)
        .unwrap_or_else(|found| panic!("expected this to compile:\n{}", report("shape", &found)))
}

fn refused(source: &str, phrase: &str) {
    let found = compile_shape(source, &["cut".to_owned()]).expect_err("it compiled");
    assert!(mentions(&found, phrase), "{phrase}: {found:?}");
}

const HEXAGON: &str = "function distance(p, half, slant)
  local q = abs(p)
  local k = slant / max(half.y, 0.001)
  return max(q.y - half.y, (q.x + q.y * k - half.x) / sqrt(1 + k * k))
end";

#[test]
fn a_shape_becomes_a_wgsl_body_with_its_parameters_by_name() {
    let hexagon = shape(HEXAGON, &["slant"]);
    assert!(
        hexagon.wgsl.contains("let morf_in0: vec2<f32> = p;"),
        "{}",
        hexagon.wgsl
    );
    assert!(
        hexagon.wgsl.contains("let morf_in2: f32 = slant;"),
        "{}",
        hexagon.wgsl
    );
    assert!(hexagon.wgsl.contains("return max("), "{}", hexagon.wgsl);
}

#[test]
fn the_cpu_measures_what_the_function_says() {
    let hexagon = shape(HEXAGON, &["slant"]);
    let at = |x, y| hexagon.distance([x, y], [40.0, 20.0], |_| 10.0).unwrap();
    assert!((at(0.0, 0.0) + 20.0).abs() < 1e-4, "{}", at(0.0, 0.0));
    assert!(at(39.0, 0.0) < 0.0 && at(41.0, 0.0) > 0.0);
    assert!(at(39.0, 19.0) > 0.0, "off the slanted end");
    assert!(at(0.0, 21.0) > 0.0);
}

#[test]
fn parameters_come_in_the_functions_own_order() {
    let source = "function distance(p, half, b, a) return a * 10 + b end";
    let swapped = shape(source, &["a", "b"]);
    let value = swapped.distance(
        [0.0; 2],
        [1.0; 2],
        |name| if name == "a" { 2.0 } else { 3.0 },
    );
    assert_eq!(value, Some(23.0));
}

#[test]
fn branches_loops_and_vectors_run_on_the_cpu() {
    let source = "function distance(p, half)
      local best = 1000.0
      for i = 0, 3 do
        if i == 2 then goto continue end
        local corner = vec2(i * 10, 0)
        best = min(best, length(p - corner) - 2)
        ::continue::
      end
      local inside = p.x > 0 and not (p.y > 5)
      if inside then return best elseif p.x < -50 then return p.yx.x end
      return select(best, best + 1, p.y > 5 or p.x > 90)
    end";
    let dots = shape(source, &[]);
    let at = |x, y| dots.distance([x, y], [8.0; 2], |_| 0.0).unwrap();
    assert_eq!(at(10.0, 0.0), -2.0);
    assert_eq!(at(20.0, 0.0), 8.0, "the third is skipped");
    assert_eq!(at(-60.0, 7.0), 7.0, "a swizzle");
    assert_eq!(at(0.0, 7.0), 6.0, "one more past the comparison");
}

#[test]
fn the_math_functions_follow_wgsl() {
    let value = |body: &str, x: f32| {
        shape(
            &format!("function distance(p, half) return {body} end"),
            &[],
        )
        .distance([x, 2.0], [4.0, 3.0], |_| 0.0)
        .unwrap()
    };
    for (body, x, wanted) in [
        ("fract(p.x)", -0.25, 0.75),
        ("round(p.x)", 2.5, 2.0),
        ("sign(p.x)", 0.0, 0.0),
        ("mix(1.0, 3.0, 0.25)", 0.0, 1.5),
        ("smoothstep(0.0, 2.0, p.x)", 1.0, 0.5),
        ("step(1.0, p.x)", 1.0, 1.0),
        ("clamp(p.x, -1.0, 1.0)", 9.0, 1.0),
        ("dot(p, half)", 1.0, 10.0),
        ("p.x // 2.0", 5.0, 2.0),
        ("p.x ^ 2.0", 3.0, 9.0),
        ("1 / 2", 0.0, 0.5),
        ("length(vec3(p, 2.0))", 1.0, 3.0),
        ("max(p, 0.5).x", 0.0, 0.5),
        ("math.pi", 0.0, std::f32::consts::PI),
    ] {
        let got = value(body, x);
        assert!(
            (got - wanted).abs() < 1e-5,
            "{body} at {x}: {got}, not {wanted}"
        );
    }
}

#[test]
fn a_loop_that_never_ends_is_cut_off() {
    let endless = shape(
        "function distance(p, half)
           local n = 0.0
           while true do n = n + 1 end
           return n
         end",
        &[],
    );
    assert_eq!(
        endless.distance([0.0; 2], [1.0; 2], |_| 0.0),
        Some(MAX_ITERATIONS as f32)
    );
    assert!(
        endless.wgsl.contains("var morf_shape_work: u32 = 0u;"),
        "{}",
        endless.wgsl
    );
}

#[test]
fn no_number_is_no_distance() {
    let nan = shape("function distance(p, half) return sqrt(p.x) end", &[]);
    assert_eq!(nan.distance([-1.0, 0.0], [1.0; 2], |_| 0.0), None);
}

#[test]
fn what_a_shape_cannot_be_is_said() {
    refused(
        "function other(p, half) return 1 end",
        "no `function distance",
    );
    refused(
        "function distance(q, half) return 1.0 end",
        "takes `p` and `half` first",
    );
    refused(
        "function distance(p, half, wide) return wide end",
        "not among the shape's params",
    );
    refused("function distance(p, half) return p end", "one number");
    refused(
        "function distance(p, half) if p.x > 0 then return 1.0 end end",
        "without returning",
    );
    refused(
        "function distance(p, half) return fwidth(p.x) end",
        "pixels round it",
    );
    refused("function distance(p, half) return time end", "not defined");
    refused(
        "function distance(p, half) discard() return 1.0 end",
        "cannot use `discard()`",
    );
    refused(
        "function distance(p, half) local t = { 1.0, 2.0 } return t[1] end",
        "cannot use",
    );
    refused(
        "function distance(p, half) local m = mat2(p, half) return p.x end",
        "cannot use mat2",
    );
    refused(
        "local function f(x) return x end
         function distance(p, half) return p.x end",
        "one function",
    );
    refused("function distance(p, half", "");
}
