// Single rounded-box quad shader sharing the field instance, layer, and material layout.

struct Uniforms {
    viewport: vec4<f32>,
};

struct Layer {
    kinds: vec4<f32>,
    rect: vec4<f32>,
    params: vec4<f32>,
    extra: vec4<f32>,
    color: vec4<f32>,
    radii: vec4<f32>,
    frame: vec4<f32>,
    extras: vec4<f32>,
    corners: vec4<f32>,
    modifiers: vec4<f32>,
    pattern: vec4<f32>,
    stroke: vec4<f32>,
};

struct Material {
    border: vec4<f32>,
    border_color: vec4<f32>,
    shadow: vec4<f32>,
    shadow_color: vec4<f32>,
    effects: vec4<f32>,
    gradient: vec4<f32>,
    gradient_extra: vec4<f32>,
    gradient_positions: array<vec4<f32>, 4>,
    gradient_colors: array<vec4<f32>, 16>,
    // The outline's gradient, which a rectangle never has.
    stroke_gradient: array<vec4<f32>, 22>,
    color_overlay: vec4<f32>,
    shape: vec4<f32>,
    fade_combinations: array<vec4<f32>, 8>,
    // A field's dashes, trim and effects, which a rectangle never has.
    look: array<vec4<f32>, 10>,
};

@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var<storage, read> layers: array<Layer>;
@group(0) @binding(2) var<storage, read> materials: array<Material>;

struct VertexOutput {
    @builtin(position) position: vec4<f32>,
    @location(0) local: vec2<f32>,
    @location(1) @interpolate(flat) fill: vec4<f32>,
    @location(2) @interpolate(flat) outline: vec4<f32>,
    @location(3) @interpolate(flat) style: vec4<f32>,
    @location(4) @interpolate(flat) material: u32,
};

@vertex
fn vs_main(
    @builtin(vertex_index) vertex_index: u32,
    @location(0) bounds: vec4<f32>,
    @location(1) fill: vec4<f32>,
    @location(2) outline: vec4<f32>,
    @location(3) style: vec4<f32>,
    @location(4) transform: vec4<f32>,
    @location(5) transform_offset: vec4<f32>,
    @location(6) area: vec4<f32>,
) -> VertexOutput {
    let corners = array<vec2<f32>, 4>(
        vec2<f32>(area.x, area.y),
        vec2<f32>(area.z, area.y),
        vec2<f32>(area.x, area.w),
        vec2<f32>(area.z, area.w),
    );
    let local = corners[vertex_index];
    let point = bounds.xy + local;
    let placed = vec2<f32>(
        transform.x * point.x + transform.z * point.y + transform_offset.x,
        transform.y * point.x + transform.w * point.y + transform_offset.y,
    );
    var output: VertexOutput;
    output.position = vec4<f32>(
        placed.x / uniforms.viewport.x * 2.0 - 1.0,
        1.0 - placed.y / uniforms.viewport.y * 2.0,
        0.0,
        1.0,
    );
    output.local = local;
    output.fill = fill;
    output.outline = outline;
    output.style = style;
    output.material = u32(transform_offset.z + 0.5) | select(0u, 0x80000000u, transform_offset.w > 0.5);
    return output;
}

const TAU: f32 = 6.28318530718;
override MORF_GAMMA_BLEND: bool = false;

fn morf_blend_output(color: vec4<f32>) -> vec4<f32> {
    if !MORF_GAMMA_BLEND || color.a <= 0.0 {
        return color;
    }
    let straight = clamp(color.rgb / color.a, vec3<f32>(0.0), vec3<f32>(1.0));
    let low = straight * 12.92;
    let high = 1.055 * pow(straight, vec3<f32>(1.0 / 2.4)) - 0.055;
    let encoded = select(high, low, straight <= vec3<f32>(0.0031308));
    return vec4<f32>(encoded * color.a, color.a);
}

fn linear_to_srgb(c: vec3<f32>) -> vec3<f32> {
    let low = c * 12.92;
    let high = 1.055 * pow(max(c, vec3<f32>(0.0)), vec3<f32>(1.0 / 2.4)) - 0.055;
    return select(high, low, c <= vec3<f32>(0.0031308));
}

fn srgb_to_linear(c: vec3<f32>) -> vec3<f32> {
    let low = c / 12.92;
    let high = pow((max(c, vec3<f32>(0.0)) + 0.055) / 1.055, vec3<f32>(2.4));
    return select(high, low, c <= vec3<f32>(0.04045));
}

fn linear_to_oklab(c: vec3<f32>) -> vec3<f32> {
    let l = 0.4122214708 * c.r + 0.5363325363 * c.g + 0.0514459929 * c.b;
    let m = 0.2119034982 * c.r + 0.6806995451 * c.g + 0.1073969566 * c.b;
    let s = 0.0883024619 * c.r + 0.2817188376 * c.g + 0.6299787005 * c.b;
    let l_ = sign(l) * pow(abs(l), 1.0 / 3.0);
    let m_ = sign(m) * pow(abs(m), 1.0 / 3.0);
    let s_ = sign(s) * pow(abs(s), 1.0 / 3.0);
    return vec3<f32>(
        0.2104542553 * l_ + 0.7936177850 * m_ - 0.0040720468 * s_,
        1.9779984951 * l_ - 2.4285922050 * m_ + 0.4505937099 * s_,
        0.0259040371 * l_ + 0.7827717662 * m_ - 0.8086757660 * s_,
    );
}

fn oklab_to_linear(c: vec3<f32>) -> vec3<f32> {
    let l_ = c.x + 0.3963377774 * c.y + 0.2158037573 * c.z;
    let m_ = c.x - 0.1055613458 * c.y - 0.0638541728 * c.z;
    let s_ = c.x - 0.0894841775 * c.y - 1.2914855480 * c.z;
    let l = l_ * l_ * l_;
    let m = m_ * m_ * m_;
    let s = s_ * s_ * s_;
    return vec3<f32>(
        4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
        -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
        -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s,
    );
}

fn mix_stops(a: vec4<f32>, b: vec4<f32>, t: f32, space: f32) -> vec4<f32> {
    let weight_a = (1.0 - t) * a.a;
    let weight_b = t * b.a;
    let alpha = weight_a + weight_b;
    if alpha <= 0.000001 {
        return vec4<f32>(mix(a.rgb, b.rgb, t), 0.0);
    }
    let ta = weight_a / alpha;
    let tb = weight_b / alpha;
    var rgb: vec3<f32>;
    if space == 0.0 {
        rgb = srgb_to_linear(linear_to_srgb(a.rgb) * ta + linear_to_srgb(b.rgb) * tb);
    } else {
        let lab_a = linear_to_oklab(a.rgb);
        let lab_b = linear_to_oklab(b.rgb);
        if space == 1.0 {
            rgb = oklab_to_linear(lab_a * ta + lab_b * tb);
        } else {
            let chroma_a = length(lab_a.yz);
            let chroma_b = length(lab_b.yz);
            let hue_a = atan2(lab_a.z, lab_a.y);
            var hue_b = atan2(lab_b.z, lab_b.y);
            let turn = hue_b - hue_a;
            if turn > 3.14159265359 {
                hue_b = hue_b - TAU;
            } else if turn < -3.14159265359 {
                hue_b = hue_b + TAU;
            }
            let lightness = lab_a.x * ta + lab_b.x * tb;
            let chroma = chroma_a * ta + chroma_b * tb;
            let hue = hue_a * ta + hue_b * tb;
            rgb = oklab_to_linear(vec3<f32>(lightness, chroma * cos(hue), chroma * sin(hue)));
        }
    }
    return vec4<f32>(rgb, alpha);
}

fn stop_position(material: u32, index: u32) -> f32 {
    return materials[material].gradient_positions[index / 4u][index % 4u];
}

fn gradient_sample(material: u32, amount: f32) -> vec4<f32> {
    let count = u32(materials[material].gradient_extra.y);
    let space = materials[material].gradient_extra.z;
    var previous_position = stop_position(material, 0u);
    var previous_color = materials[material].gradient_colors[0];
    if amount <= previous_position {
        return previous_color;
    }
    for (var index = 1u; index < count; index++) {
        let position = stop_position(material, index);
        let color = materials[material].gradient_colors[index];
        if amount <= position {
            let span = position - previous_position;
            let t = select(1.0, (amount - previous_position) / span, span > 0.000001);
            return mix_stops(previous_color, color, t, space);
        }
        previous_position = position;
        previous_color = color;
    }
    return previous_color;
}

fn gradient_fill(material: u32, local: vec2<f32>, flat_color: vec4<f32>) -> vec4<f32> {
    let kind = materials[material].gradient.x;
    if kind == 0.0 {
        return flat_color;
    }
    let shape = materials[material].shape;
    let point = local - shape.xy;
    let angle = materials[material].gradient_extra.x;
    let centre = materials[material].gradient.yz;
    var amount = 0.0;
    if kind == 1.0 {
        let direction = vec2<f32>(sin(angle), -cos(angle));
        let length = abs(shape.z * direction.x) + abs(shape.w * direction.y);
        amount = dot(point - shape.zw * 0.5, direction) / max(length, 0.000001) + 0.5;
    } else if kind == 2.0 {
        let normalized = point / max(shape.zw, vec2<f32>(0.000001));
        amount = distance(normalized, centre) / max(materials[material].gradient.w, 0.000001);
    } else {
        let delta = point - centre * shape.zw;
        amount = fract((atan2(delta.x, -delta.y) - angle) / TAU);
    }
    return gradient_sample(material, clamp(amount, 0.0, 1.0));
}

@fragment
@diagnostic(off, derivative_uniformity)
fn fs_main(input: VertexOutput) -> @location(0) vec4<f32> {
    let first = u32(input.style.z);
    let material_index = input.material & 0x7fffffffu;
    let solid = (input.material & 0x80000000u) != 0u;
    let material = materials[material_index];
    let layer = layers[first];
    var distance = -1.0e4;
    if !solid {
        distance = sd_box(input.local - layer.rect.xy, layer.rect.zw, layer.radii);
    }
    let edge = max(fwidth(distance), 0.0001) * 0.5;
    let softness = max(input.style.y, edge);
    let antialiased = material.border.y > 0.5;
    let ramp = select(0.0001, softness, antialiased);
    let width = max(input.style.x, 0.0);
    let alignment = material.border.x;
    let outset = select(select(0.0, width, alignment >= 1.5), width * 0.5, alignment == 1.0);
    let inset = width - outset;
    let coverage = smoothstep(ramp, -ramp, distance - outset);
    let filled = smoothstep(ramp, -ramp, distance + inset);

    let casts = material.shadow_color.a > 0.0;
    let spread = material.effects.z;
    let shadow_softness = max(material.effects.y, edge);
    let inner = material.shadow.z > 0.5;
    var shadowed = 0.0;
    if casts {
        var shadow_distance = distance - spread;
        if any(material.shadow.xy != vec2<f32>(0.0)) {
            let offset_point = input.local - material.shadow.xy;
            shadow_distance = sd_box(offset_point - layer.rect.xy, layer.rect.zw, layer.radii) - spread;
        }
        shadowed = select(
            smoothstep(shadow_softness, -shadow_softness, shadow_distance),
            coverage * smoothstep(-shadow_softness, shadow_softness, shadow_distance),
            inner,
        );
    }

    let fill_color = gradient_fill(material_index, input.local, layer.color);
    let fill_alpha = fill_color.a * filled;
    let outline_alpha = input.outline.a * max(coverage - filled, 0.0);
    let shape = vec4<f32>(
        fill_color.rgb * fill_alpha + input.outline.rgb * outline_alpha,
        fill_alpha + outline_alpha,
    );

    var result = shape;
    if casts {
        if inner {
            let amount = material.shadow_color.a * shadowed;
            result = vec4<f32>(
                mix(result.rgb, material.shadow_color.rgb * result.a, amount),
                result.a,
            );
        } else {
            let alpha = material.shadow_color.a * shadowed;
            let shadow_layer = vec4<f32>(material.shadow_color.rgb * alpha, alpha);
            result = shape + shadow_layer * (1.0 - shape.a);
        }
    }

    return morf_blend_output(vec4<f32>(
        mix(result.rgb, material.color_overlay.rgb * result.a, material.color_overlay.a),
        result.a,
    ));
}
