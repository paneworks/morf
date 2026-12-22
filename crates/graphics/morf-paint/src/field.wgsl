// Composed signed-distance fields.
//
// Every layer is a closed-form distance function evaluated per fragment, so an
// edge stays exact at any magnification and two shapes can be interpolated as
// fields rather than as outlines. That is the whole reason for this pass: a
// field morph passes through shapes neither end describes and survives a change
// of topology — one blob splitting into two — which no vertex interpolation
// can express.

struct Uniforms {
    // Logical surface size, and the scale the surface is presented at.
    viewport: vec4<f32>,
};

struct Layer {
    // [shape, morph_to, morph, operation]
    kinds: vec4<f32>,
    // Layer rectangle in the field's own space: centre then half-extents.
    rect: vec4<f32>,
    // [outline start, or a registered shape's scale; points, inner radius,
    // thickness]
    params: vec4<f32>,
    // [angle, rotation, blend, unused]
    extra: vec4<f32>,
    // Linear-light fill for this layer.
    color: vec4<f32>,
    // Corner radii: top-left, top-right, bottom-right, bottom-left.
    radii: vec4<f32>,
    // The inverse of the layer's linear map, column major: field (once
    // turned) into the shape's own frame. The identity for most layers.
    frame: vec4<f32>,
    // [blend group, distance scale, blend profile, fade]. The fade is one
    // minus the layer's opacity, so a zeroed layer is a whole one.
    extras: vec4<f32>,
    // [corner kinds, corner steps, corner mix, seam steps]. The kinds are
    // three bits a corner, top-left lowest: 0 round, 1 chamfer, 2 notch,
    // 3 square, 4 steps. All zero is the plain rounded box.
    corners: vec4<f32>,
    // [noise amplitude, noise scale, noise phase, repeat cell]. Zero
    // amplitude and cell are the shape alone.
    modifiers: vec4<f32>,
    // [repeat gap, scanline period, scanline strength, outline width]. The
    // width and `stroke` are the layer's own outline, or the field's when it
    // has none; read only when `Material.trace.w` says layers have their own.
    pattern: vec4<f32>,
    stroke: vec4<f32>,
    // A registered shape's parameters, in the order it declared them.
    custom: vec4<f32>,
};

/// Everything about a field's surface that is not its shape.
///
/// A gradient as a material carries it: the fill's, then the outline's.
struct GradientBlock {
    // [kind, centre x, centre y, radius]. Kind is 0 none, 1 linear, 2 radial,
    // 3 conic; the centre and radius are fractions of `shape`.
    kind: vec4<f32>,
    // [angle in radians, stop count, space, unused]. Space is 0 sRGB, 1 OkLab,
    // 2 OkLCh.
    extra: vec4<f32>,
    // Stop positions, four to a vector.
    positions: array<vec4<f32>, 4>,
    // Linear-light stop colours, straight alpha.
    colors: array<vec4<f32>, 16>,
};

/// One per composed field, found by the index the instance carries in
/// `transform_offset.z` — not by the instance index, since a large field is
/// drawn as several tiles that share one material. It lives in a
/// storage buffer rather than in attributes because the quad pipeline this
/// pass absorbed already used sixteen of them, and sixteen is the limit.
struct Material {
    // [alignment, antialiased, union-only composition, edge grid]. Alignment is
    // 0 inside, 1 centred, 2 outside; the width itself rides in `style.x`,
    // where the host already needs it to size the quad. The grid is the cell
    // size positions snap to, zero for none.
    border: vec4<f32>,
    border_color: vec4<f32>,
    // [offset x, offset y, inner, fade combination count]
    shadow: vec4<f32>,
    shadow_color: vec4<f32>,
    // [absent layers, shadow blur, shadow spread, fading layers]. The two
    // masks are bit `i` for the field's layer `i`: a layer with no opacity,
    // left out of the composition, and one partly there, mixed in.
    effects: vec4<f32>,
    // The fill's gradient, then the outline's.
    gradients: array<GradientBlock, 2>,
    color_overlay: vec4<f32>,
    // The rectangle a gradient is measured across, in the field's own space:
    // origin then size.
    shape: vec4<f32>,
    // Precomputed per draw: [weight, omitted-layer mask, unused, unused].
    fade_combinations: array<vec4<f32>, 8>,
    // [dash offset, dash count, trim start, trim end], the trim as fractions
    // of the traced length.
    stroke_style: vec4<f32>,
    // Dash then gap lengths, four to a vector.
    dashes: array<vec4<f32>, 2>,
    // [first traced point, traced point count, traced length, layers' own
    // outlines]. Each traced point is two entries of `outline`: where it is,
    // then how far along the whole outline and along its own loop, the loop
    // distance negative on a loop's closing point.
    trace: vec4<f32>,
    // [offset x, offset y, blur, spread].
    inner_shadow: vec4<f32>,
    inner_shadow_color: vec4<f32>,
    // [radius, falloff, unused, unused].
    glow: vec4<f32>,
    glow_color: vec4<f32>,
    // [towards the light x, towards the light y, width, sample step].
    rim: vec4<f32>,
    rim_color: vec4<f32>,
};

@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var<storage, read> layers: array<Layer>;
@group(0) @binding(2) var<storage, read> materials: array<Material>;
// The outlines polygon layers walk. One flat buffer for the whole frame; a
// layer says where its own run starts and how long it is.
@group(0) @binding(3) var<storage, read> outline: array<vec2<f32>>;

/// Only `local` varies across the quad. Everything else here is one number per
/// instance, written identically at all four corners — so it is `flat`, and not
/// only to save three interpolators.
///
/// `style.z` and `style.w` are the first layer's index and the layer count,
/// carried as floats because that is what a varying is. Interpolated, a value
/// written as 7.0 at every corner comes back as 6.9999997 in the middle, and
/// `u32()` truncates towards zero: the field then reads the *previous* field's
/// layers and draws nothing anyone asked for. Which fields it hit depended on
/// their layer index, so it looked like shapes going missing at random.
struct VertexOutput {
    @builtin(position) position: vec4<f32>,
    @location(0) local: vec2<f32>,
    @location(1) @interpolate(flat) fill: vec4<f32>,
    @location(2) @interpolate(flat) outline: vec4<f32>,
    // [stroke width, softness, first layer, layer count]
    @location(3) @interpolate(flat) style: vec4<f32>,
    @location(4) @interpolate(flat) material: u32,
    // Where the node's own origin lands on the surface, which the edge grid
    // is aligned to.
    @location(5) @interpolate(flat) origin: vec2<f32>,
};

/// Where a configuration's own shader gets to move a corner.
///
/// The default returns it untouched, so an ordinary field costs nothing.
/// A vertex shader moves the *quad*, not the shape inside it: the fragment
/// stage still walks the field in the node's own space, so a displaced node
/// keeps its geometry and takes it somewhere else.
fn morf_vertex_hook(corner: vec2<f32>, size: vec2<f32>, time: f32) -> vec2<f32> {
    return corner; // morf-hook: vertex
}

@vertex
fn vs_main(
    @builtin(vertex_index) vertex_index: u32,
    @builtin(instance_index) instance_index: u32,
    @location(0) bounds: vec4<f32>,
    @location(1) fill: vec4<f32>,
    @location(2) outline: vec4<f32>,
    @location(3) style: vec4<f32>,
    @location(4) transform: vec4<f32>,
    @location(5) transform_offset: vec4<f32>,
    @location(6) area: vec4<f32>,
) -> VertexOutput {
    // `area` is everything the surface can reach, in the node's own space:
    // the layers — which are free to sit outside the node that composes them —
    // widened by the outline, the softened edge and the bulge a smooth seam
    // adds. The host computes it, because only the host can see every layer.
    let corners = array<vec2<f32>, 4>(
        vec2<f32>(area.x, area.y),
        vec2<f32>(area.z, area.y),
        vec2<f32>(area.x, area.w),
        vec2<f32>(area.z, area.w),
    );
    // Where a configuration's own shader gets to move a corner.
    //
    // The default returns it untouched, so an ordinary field costs nothing.
    // A vertex shader moves the *quad*, not the shape inside it: the fragment
    // stage still walks the field in the node's own space, so a displaced node
    // keeps its geometry and takes it somewhere else.
    let local = corners[vertex_index];
    // The displacement moves where the corner is *drawn*, not where the
    // fragment stage looks. `local` goes to the fragment unchanged, so the
    // field is still evaluated in the node's own space — displacing both would
    // move the quad and the shape inside it by the same amount and cancel out,
    // which is the shape this took before the GPU test caught it.
    let point = bounds.xy + morf_vertex_hook(local, bounds.zw, uniforms.viewport.z);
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
    output.origin = vec2<f32>(
        transform.x * bounds.x + transform.z * bounds.y + transform_offset.x,
        transform.y * bounds.x + transform.w * bounds.y + transform_offset.y,
    );
    output.fill = fill;
    output.outline = outline;
    output.style = style;
    // Carried rather than taken from the instance index: a field drawn as
    // several tiles is several instances of one material.
    output.material = u32(transform_offset.z + 0.5) | select(0u, 0x80000000u, transform_offset.w > 0.5);
    return output;
}

fn rotate(point: vec2<f32>, degrees: f32) -> vec2<f32> {
    if degrees == 0.0 {
        return point;
    }
    let radians = -degrees * 0.017453292519943295;
    let c = cos(radians);
    let s = sin(radians);
    return vec2<f32>(point.x * c - point.y * s, point.x * s + point.y * c);
}

fn sd_circle(point: vec2<f32>, radius: f32) -> f32 {
    return length(point) - radius;
}

/// A box with a radius per corner, so an ordinary rect keeps its own shape when
/// a field absorbs it. `y` grows downwards here, as it does on the surface.
fn sd_capsule(point: vec2<f32>, half: vec2<f32>, corners: vec4<f32>) -> f32 {
    // The stadium is a box whose corner radius is its own short half-extent.
    let radius = min(half.x, half.y);
    return sd_box_cut(point, half, vec4<f32>(radius, radius, radius, radius), corners);
}

const SQRT_HALF: f32 = 0.7071067811865476;

/// A box with a radius and a kind per corner. The CPU twin is
/// `morf_value::region::sd_box_cut`: every cut is the square box intersected
/// with what the corner keeps, so the sign is exact.
fn sd_box_cut(point: vec2<f32>, half: vec2<f32>, radii: vec4<f32>, corners: vec4<f32>) -> f32 {
    let round = sd_box(point, half, radii);
    if corners.x == 0.0 {
        return round;
    }
    let corner = select(
        select(0u, 3u, point.y >= 0.0),
        select(1u, 2u, point.y >= 0.0),
        point.x >= 0.0,
    );
    let kind = (u32(corners.x) >> (corner * 3u)) & 7u;
    if kind == 0u {
        return round;
    }
    let r = min(max(radii[corner], 0.0), min(half.x, half.y));
    let w = abs(point) - half;
    let square = length(max(w, vec2<f32>(0.0))) + min(max(w.x, w.y), 0.0);
    var cut = square;
    switch kind {
        case 1u: { cut = max(square, (w.x + w.y + r) * SQRT_HALF); }
        case 2u: { cut = max(square, r - length(w)); }
        case 4u: { cut = max(square, staircase(w, r, corners.y)); }
        default: {}
    }
    return mix(round, cut, min(corners.z, 1.0));
}

/// What a stepped corner keeps, blending the whole counts either side of a
/// fractional one.
fn staircase(w: vec2<f32>, r: f32, steps: f32) -> f32 {
    let n = max(steps, 1.0);
    let lower = floor(n);
    let fraction = n - lower;
    let whole = staircase_n(w, r, lower);
    if fraction <= 0.0001 {
        return whole;
    }
    return mix(whole, staircase_n(w, r, lower + 1.0), fraction);
}

/// The distance to a staircase of `n` steps whose outer corners sit on the
/// chamfer line, folded into one step along the diagonal.
fn staircase_n(w: vec2<f32>, r: f32, n: f32) -> f32 {
    let s = r / n;
    if s <= 0.0001 {
        return -1e20;
    }
    let a = w.x + r;
    let b = -w.y;
    let across = (b - a) * SQRT_HALF;
    let along = (a + b) * SQRT_HALF;
    let period = s * 1.4142135623730951;
    let folded = along - period * floor(along / period) - period * 0.5;
    return (s * SQRT_HALF - across - abs(folded)) * SQRT_HALF;
}

fn sd_triangle(point: vec2<f32>, half: vec2<f32>) -> f32 {
    // An equilateral triangle inscribed in the layer box, pointing up.
    let k = sqrt(3.0);
    let r = min(half.x, half.y);
    var p = vec2<f32>(point.x / max(half.x, 0.0001), point.y / max(half.y, 0.0001)) * r;
    p.y = -p.y;
    p.x = abs(p.x) - r;
    p.y = p.y + r / k;
    if p.x + k * p.y > 0.0 {
        p = vec2<f32>(p.x - k * p.y, -k * p.x - p.y) / 2.0;
    }
    p.x = p.x - clamp(p.x, -2.0 * r, 0.0);
    return -length(p) * sign(p.y);
}

/// A regular hexagon inscribed in the layer box.
///
/// The classic form takes the apothem, whose circumradius is `2r/sqrt(3)` —
/// so passing the box's half-extent gave a hexagon 15% wider than the box it
/// was in, and the field's drawn area is computed from layer *rectangles*, so
/// the overhang was clipped off. Scaling to the apothem that inscribes puts
/// the widest points on the box edge, which is where every other family in the
/// vocabulary sits.
fn sd_hexagon(point: vec2<f32>, circumradius: f32) -> f32 {
    let radius = circumradius * 0.8660254037844386;
    let k = vec3<f32>(-0.8660254037844386, 0.5, 0.5773502691896258);
    var p = abs(point);
    p = p - 2.0 * min(dot(k.xy, p), 0.0) * k.xy;
    p = p - vec2<f32>(clamp(p.x, -k.z * radius, k.z * radius), radius);
    return length(p) * sign(p.y);
}

/// A star with a whole number of points.
fn sd_star_n(point: vec2<f32>, radius: f32, n: f32, inner: f32) -> f32 {
    let m = clamp(inner, 0.02, 0.98);
    // iq's regular polygon star, parameterised by the waist ratio.
    let an = 3.141592653589793 / n;
    let en = 3.141592653589793 / max(2.0 + m * (n - 2.0), 2.001);
    let racs = radius * vec2<f32>(cos(an), sin(an));
    let ecs = vec2<f32>(cos(en), sin(en));
    let bn = (atan2(abs(point.x), max(point.y, -1e20)) % (2.0 * an)) - an;
    var p = length(point) * vec2<f32>(cos(bn), abs(sin(bn)));
    p = p - racs;
    p = p + ecs * clamp(-dot(p, ecs), 0.0, racs.y / max(ecs.y, 0.0001));
    return length(p) * sign(p.x);
}

/// A star whose point count may be fractional.
///
/// A star is only defined for a whole number of points, so animating the count
/// through `floor` makes a new spike appear at full size between one frame and
/// the next. Blending the two neighbouring stars as *fields* instead grows the
/// new point out of the edge: at 5.5 points the surface is halfway between a
/// five-pointed and a six-pointed star, which is a shape neither of them
/// describes and exactly what the intermediate frames should show.
fn sd_star(point: vec2<f32>, radius: f32, points: f32, inner: f32) -> f32 {
    let n = max(3.0, points);
    let lower = floor(n);
    let fraction = n - lower;
    let a = sd_star_n(point, radius, lower, inner);
    if fraction <= 0.0001 {
        return a;
    }
    return mix(a, sd_star_n(point, radius, lower + 1.0, inner), fraction);
}

fn sd_ring(point: vec2<f32>, radius: f32, thickness: f32) -> f32 {
    let t = max(thickness, 0.0001);
    return abs(length(point) - radius + t * 0.5) - t * 0.5;
}

fn sd_pie(point: vec2<f32>, radius: f32, degrees: f32) -> f32 {
    // Centred on straight up, so a growing angle opens symmetrically.
    let half_angle = clamp(degrees, 0.0, 360.0) * 0.008726646259971648;
    let c = vec2<f32>(sin(half_angle), cos(half_angle));
    let p = vec2<f32>(abs(point.x), -point.y);
    let l = length(p) - radius;
    let m = length(p - c * clamp(dot(p, c), 0.0, radius));
    return max(l, m * sign(c.y * p.x - c.x * p.y));
}

fn sd_cross(point: vec2<f32>, half: vec2<f32>, thickness: f32) -> f32 {
    let t = max(thickness, 0.0001) * 0.5;
    let horizontal = sd_box_uniform(point, vec2<f32>(half.x, min(t, half.y)), 0.0);
    let vertical = sd_box_uniform(point, vec2<f32>(min(t, half.x), half.y), 0.0);
    return min(horizontal, vertical);
}

/// An ellipse filling the layer box.
///
/// The exact ellipse distance needs a root solve; this scales the point into
/// the unit circle and back by the shorter half-extent instead. The sign stays
/// exact — inside is exactly a normalised radius under one — and only the
/// magnitude is an underestimate, which widens the antialiasing ramp slightly
/// on a very eccentric ellipse. The sign is what the input-region rasteriser
/// reads, so a click and a pixel agree regardless.
fn sd_ellipse(point: vec2<f32>, half: vec2<f32>) -> f32 {
    let r = max(half, vec2<f32>(0.0001, 0.0001));
    return (length(point / r) - 1.0) * min(r.x, r.y);
}

/// Edges per bounding box, matching `glyph_layer::OUTLINE_SPAN`, which a test
/// asserts. The boxes are packed after the points, so where they start can be
/// worked out from the run rather than sent.
const OUTLINE_SPAN: u32 = 6u;

/// Distance to a closed outline, with the sign from its winding.
///
/// The same measurement the glyph fields use, done per pixel instead of once
/// into a texture — which is the whole point of a letter being a shape here
/// rather than a picture. A pixel walks the boxes and only opens the runs it
/// could be answered by, but it is still a walk per pixel: this is for the
/// letters a configuration composes with, not for a page of text.
/// How many loops one outline is measured loop by loop; one with more is
/// measured as a single boundary.
const POLYGON_LOOPS: u32 = 8u;

fn sd_polygon(point: vec2<f32>, first: u32, stride: u32, loops: u32) -> f32 {
    if stride < 3u || loops == 0u {
        return 1.0e9;
    }
    // Loop by loop. A variable font draws a letter as overlapping contours
    // (a `4`'s bar laid across its stem), and the nearest edge of all of
    // them is sometimes an edge buried inside another: measured as one
    // boundary, that seam came out as a hairline through the letter. Each
    // loop is its own signed distance instead; the loops wound as the
    // largest one is are the body and join as a union, which has no seam,
    // and the loops wound against it are the counters and are cut out.
    //
    // An outline of more loops than that is one boundary, its winding summed.
    let merged = loops > POLYGON_LOOPS;
    var dist: array<f32, 8>;
    var area: array<f32, 8>;
    var biggest = 0u;
    var biggest_area = 0.0;
    var nearest = 1.0e9;
    var winding = 0;
    let spans = (stride + OUTLINE_SPAN - 1u) / OUTLINE_SPAN;
    let boxes = first + stride * loops;
    for (var contour = 0u; contour < loops; contour = contour + 1u) {
        // Each loop closes on itself rather than on the next one along, which
        // is what lets one layer hold a letter with holes in it: the counters
        // of `8` are wound against its body and cancel it, so they come out
        // hollow instead of being threaded onto it.
        let loop_start = first + contour * stride;
        var twice_area = 0.0;
        if !merged {
            nearest = 1.0e9;
            winding = 0;
        }
        for (var index = 0u; index < stride; index = index + 1u) {
            if merged && index % OUTLINE_SPAN == 0u {
                let corner = boxes + (contour * spans + index / OUTLINE_SPAN) * 2u;
                let low = outline[corner];
                let high = outline[corner + 1u];
                // A rightward ray can only meet a run that straddles the point's
                // height and reaches past it — the same half-open band the edge
                // test below uses, so a run on the boundary is dropped by both.
                let may_cross = point.y >= low.y && point.y < high.y && point.x < high.x;
                // And the box is a floor on how near the run's edges can come, so
                // a run further off than the nearest edge so far cannot win.
                let away = max(max(low - point, point - high), vec2<f32>(0.0, 0.0));
                if !may_cross && dot(away, away) >= nearest {
                    index = index + OUTLINE_SPAN - 1u;
                    continue;
                }
            }
            let a = outline[loop_start + index];
            let b = outline[loop_start + (index + 1u) % stride];
            twice_area = twice_area + (a.x * b.y - b.x * a.y);
            let edge = b - a;
            let to_point = point - a;
            let along = clamp(dot(to_point, edge) / max(dot(edge, edge), 1e-9), 0.0, 1.0);
            let offset = to_point - edge * along;
            nearest = min(nearest, dot(offset, offset));
            // A ray going right: an edge crossing the point's height flips
            // the count, and the total says inside from outside. Wound the
            // other way, a letter's counter cancels its body and comes out
            // hollow.
            let crosses = (a.y <= point.y) != (b.y <= point.y);
            if crosses {
                let t = (point.y - a.y) / (b.y - a.y);
                if a.x + t * edge.x > point.x {
                    winding = winding + select(-1, 1, b.y > a.y);
                }
            }
        }
        if merged {
            continue;
        }
        dist[contour] = select(sqrt(nearest), -sqrt(nearest), winding != 0);
        area[contour] = twice_area;
        if abs(twice_area) > biggest_area {
            biggest_area = abs(twice_area);
            biggest = contour;
        }
    }
    if merged {
        return select(sqrt(nearest), -sqrt(nearest), winding != 0);
    }
    let body = sign(area[biggest]);
    var solid = 1.0e9;
    var hollow = 1.0e9;
    for (var contour = 0u; contour < loops; contour = contour + 1u) {
        if sign(area[contour]) == body {
            solid = min(solid, dist[contour]);
        } else {
            hollow = min(hollow, dist[contour]);
        }
    }
    return max(solid, -hollow);
}

/// One loop of a fitted outline: its signed distance, negative where it
/// winds round the point, walking only the runs of edges that could answer.
fn sd_fitted_loop(point: vec2<f32>, start: u32, count: u32, boxes: u32) -> f32 {
    var nearest = 1.0e18;
    var winding = 0;
    let spans = (count + OUTLINE_SPAN - 1u) / OUTLINE_SPAN;
    for (var span = 0u; span < spans; span = span + 1u) {
        let low = outline[boxes + span * 2u];
        let high = outline[boxes + span * 2u + 1u];
        let may_cross = point.y >= low.y && point.y < high.y && point.x < high.x;
        let away = max(max(low - point, point - high), vec2<f32>(0.0, 0.0));
        if !may_cross && dot(away, away) >= nearest {
            continue;
        }
        for (var step = 0u; step < OUTLINE_SPAN; step = step + 1u) {
            let index = span * OUTLINE_SPAN + step;
            if index >= count {
                break;
            }
            let a = outline[start + index];
            let b = outline[start + (index + 1u) % count];
            let edge = b - a;
            let to_point = point - a;
            let along = clamp(dot(to_point, edge) / max(dot(edge, edge), 1e-9), 0.0, 1.0);
            let offset = to_point - edge * along;
            nearest = min(nearest, dot(offset, offset));
            if (a.y <= point.y) != (b.y <= point.y) {
                let t = (point.y - a.y) / (b.y - a.y);
                if a.x + t * edge.x > point.x {
                    winding = winding + select(-1, 1, b.y > a.y);
                }
            }
        }
    }
    return select(sqrt(nearest), -sqrt(nearest), winding != 0);
}

/// Distance to a fitted outline (`field/fitted.rs` packs it): each body less
/// the holes that follow it, and the bodies joined. A body whose box is no
/// nearer than the answer so far is passed over with its holes, and a hole
/// whose box is further than the body's depth there is passed over: neither
/// could change the answer.
fn sd_fitted(point: vec2<f32>, first: u32, loops: u32) -> f32 {
    var result = 1.0e9;
    var body = 1.0e9;
    var hollow = 1.0e9;
    // Where the holes of the body being measured end.
    var until = 0u;
    var index = 0u;
    loop {
        if index >= loops {
            break;
        }
        let head = outline[first + index * 4u];
        let role = outline[first + index * 4u + 1u];
        let low = outline[first + index * 4u + 2u];
        let high = outline[first + index * 4u + 3u];
        let away = length(max(max(low - point, point - high), vec2<f32>(0.0, 0.0)));
        let hole = index < until;
        if !hole {
            result = min(result, max(body, -hollow));
            body = 1.0e9;
            hollow = 1.0e9;
            until = index + 1u + u32(max(role.y - 1.0, 0.0));
        }
        if away > 0.0 && select(away >= result, body >= -away, hole) {
            index = select(until, index + 1u, hole);
            continue;
        }
        let distance = sd_fitted_loop(point, first + u32(head.x), u32(head.y), first + u32(role.x));
        if hole {
            hollow = min(hollow, distance);
        } else {
            body = distance;
        }
        index = index + 1u;
    }
    return min(result, max(body, -hollow));
}

// Specialised pipelines keep outline walks and subset composition out of
// ordinary rectangles/analytic fields. Uniform branches alone still make
// mobile GPUs reserve registers for the most expensive path.
override MORF_ANALYTIC: bool = false;
override MORF_LAYER_FADES: bool = true;
override MORF_BOX_ONLY: bool = false;
override MORF_SINGLE_BOX: bool = false;
override MORF_UNIFORM_COLOR: bool = false;
// One box layer and nothing to walk: a composition is that layer alone, and a
// shadow is the same box once more at its offset.
override MORF_ONE_BOX: bool = false;

// A shape a configuration registered, by its id, measured in logical pixels.
// The backend splices a switch over the registered shapes in here.
fn custom_shape(id: u32, p: vec2<f32>, half: vec2<f32>, params: vec4<f32>) -> f32 {
    return sd_box(p, half, vec4<f32>(0.0)); // morf-hook: shape
}

fn shape_distance(kind: u32, point: vec2<f32>, half: vec2<f32>, layer: Layer) -> f32 {
    if MORF_BOX_ONLY { return sd_box(point, half, layer.radii); }
    if kind >= 32u {
        let scale = max(layer.params.x, 0.0001);
        return custom_shape(kind - 32u, point / scale, half / scale, layer.custom) * scale;
    }
    let radius = min(half.x, half.y);
    switch kind {
        case 0u: { return sd_circle(point, radius); }
        case 1u: { return sd_box_cut(point, half, layer.radii, layer.corners); }
        case 2u: { return sd_capsule(point, half, layer.corners); }
        case 3u: { return sd_triangle(point, half); }
        case 4u: { return sd_hexagon(point, radius); }
        case 5u: { return sd_star(point, radius, layer.params.y, layer.params.z); }
        case 6u: { return sd_ring(point, radius, layer.params.w); }
        case 7u: { return sd_pie(point, radius, layer.extra.x); }
        case 9u: { return sd_ellipse(point, half); }
        case 10u: {
            // Every contour is resampled to the same length when the outline
            // is built, so the stride is known here rather than sent. It must
            // match `morf_text::GLYPH_CONTOUR_POINTS`, which a test asserts.
            // `thickness` makes a letter or a drawing heavier: its outline
            // grown by that much, a bold that needs no bold face.
            if !MORF_ANALYTIC {
                return sd_polygon(point, u32(layer.params.x), 96u, u32(layer.extra.w)) - layer.params.w;
            }
            return 1e20;
        }
        case 11u: {
            if !MORF_ANALYTIC {
                return sd_fitted(point, u32(layer.params.x), u32(layer.extra.w)) - layer.params.w;
            }
            return 1e20;
        }
        default: { return sd_cross(point, half, layer.params.w); }
    }
}

fn smooth_union(a: f32, b: f32, k: f32) -> f32 {
    let h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
    return mix(b, a, h) - k * h * (1.0 - h);
}

fn smooth_subtract(a: f32, b: f32, k: f32) -> f32 {
    let h = clamp(0.5 - 0.5 * (a + b) / k, 0.0, 1.0);
    return mix(a, -b, h) + k * h * (1.0 - h);
}

fn smooth_intersect(a: f32, b: f32, k: f32) -> f32 {
    let h = clamp(0.5 - 0.5 * (b - a) / k, 0.0, 1.0);
    return mix(b, a, h) + k * h * (1.0 - h);
}

/// How much of the layer's own colour the combined surface takes on.
///
/// The same weight the distance operator uses, so colour follows the surface:
/// across a smooth seam the two fills cross-fade exactly where the two shapes
/// are bulging into one another. Only the operators that *add* surface bring a
/// colour with them — subtracting or intersecting removes area, it does not
/// paint. Where a union's layer is as near as what is there, it paints over
/// it: a line along the edge of the box it lies on.
fn combine_color_weight(
    accumulated: f32,
    layer_distance: f32,
    operation: u32,
    blend: f32,
) -> f32 {
    let k = max(blend, 0.0001);
    switch operation {
        // Union and xor both add surface, so both bring a colour with them.
        // As near within a hundredth of a pixel, which rounding stays under.
        case 0u, 6u: { return select(0.0, 1.0, layer_distance <= accumulated + 0.01); }
        case 3u: {
            let h = clamp(0.5 + 0.5 * (layer_distance - accumulated) / k, 0.0, 1.0);
            return 1.0 - h;
        }
        default: { return 0.0; }
    }
}

/// A union whose inside corner is an arc of radius `r` tangent to both
/// shapes — a quarter circle where two edges meet square — and the plain
/// minimum everywhere at least one shape is further than `r`.
fn round_union(a: f32, b: f32, r: f32) -> f32 {
    return max(r, min(a, b)) - length(max(vec2<f32>(r - a, r - b), vec2<f32>(0.0)));
}

/// Its intersection twin; with the second shape negated, a rounded cut.
fn round_intersect(a: f32, b: f32, r: f32) -> f32 {
    return min(-r, max(a, b)) + length(max(vec2<f32>(r + a, r + b), vec2<f32>(0.0)));
}

/// A union whose inside corner is filled by a straight line meeting each
/// edge `r` from where they cross.
fn chamfer_union(a: f32, b: f32, r: f32) -> f32 {
    return min(min(a, b), (a + b - r) * SQRT_HALF);
}

/// A union whose inside corner is filled by a staircase reaching `r` up each
/// edge, blending the whole counts either side of a fractional one.
fn stairs_union(a: f32, b: f32, r: f32, steps: f32) -> f32 {
    let n = max(steps, 1.0);
    let lower = floor(n);
    let fraction = n - lower;
    let whole = stairs_union_n(a, b, r, lower);
    if fraction <= 0.0001 {
        return whole;
    }
    return mix(whole, stairs_union_n(a, b, r, lower + 1.0), fraction);
}

fn stairs_union_n(a: f32, b: f32, r: f32, n: f32) -> f32 {
    let s = r / n;
    let t = b - a - r;
    let period = 2.0 * s;
    let folded = t - period * floor(t / period);
    return min(min(a, b), 0.5 * (a + b - r - s + abs(folded - s)));
}

/// The hard union (or intersection) with a channel `r` wide and `r` deep
/// cut along the line where the two edges meet.
fn groove(a: f32, b: f32, r: f32, adds: bool) -> f32 {
    let hard = select(max(a, b), min(a, b), adds);
    return max(hard, min(hard + r, r * 0.5 - abs(a - b) * SQRT_HALF));
}

/// A smooth operator with a seam other than the quadratic one. The CPU twin
/// is `morf_value::region::combine_profiled`.
fn seam(a: f32, b: f32, operation: u32, r: f32, profile: u32, steps: f32) -> f32 {
    let adds = operation == 3u;
    let other = select(b, -b, operation == 4u);
    switch profile {
        case 1u: {
            if adds {
                return round_union(a, b, r);
            }
            return round_intersect(a, other, r);
        }
        case 4u: { return groove(a, other, r, adds); }
        default: {
            // An intersection is the union of the outsides, turned inside out.
            let flip = select(-1.0, 1.0, adds);
            var joined = 0.0;
            if profile == 2u {
                joined = chamfer_union(a * flip, other * flip, r);
            } else {
                joined = stairs_union(a * flip, other * flip, r, steps);
            }
            return joined * flip;
        }
    }
}

fn combine(
    accumulated: f32,
    layer_distance: f32,
    operation: u32,
    blend: f32,
    profile: u32,
    steps: f32,
) -> f32 {
    // A smooth operator divides by its radius, so a zero radius is the hard
    // boolean rather than a division by zero.
    let k = max(blend, 0.0001);
    if profile != 0u && operation >= 3u && operation <= 5u {
        return seam(accumulated, layer_distance, operation, k, profile, steps);
    }
    switch operation {
        case 0u: { return min(accumulated, layer_distance); }
        case 1u: { return max(accumulated, -layer_distance); }
        case 2u: { return max(accumulated, layer_distance); }
        case 3u: { return smooth_union(accumulated, layer_distance, k); }
        case 4u: { return smooth_subtract(accumulated, layer_distance, k); }
        case 5u: { return smooth_intersect(accumulated, layer_distance, k); }
        // Symmetric difference: outside the union, or inside the intersection,
        // whichever boundary is nearer.
        default: {
            return max(
                min(accumulated, layer_distance),
                -max(accumulated, layer_distance),
            );
        }
    }
}

/// The composed distance and fill at one point in the field's own space.
struct Composed {
    distance: f32,
    fill: vec4<f32>,
    // The blend group of whichever layer the surface here belongs to: the
    // one that last added the nearest surface. A layer in another non-zero
    // group meets it with a hard edge.
    group: u32,
    // How much of the coverage the scanlines here leave, mixed across seams
    // as the fill is; exactly one where no layer has any.
    scan: f32,
    // The outline colour and width of the layers here, mixed as the fill is.
    outline: vec4<f32>,
    width: f32,
};

/// A lattice value in [0, 1) for three whole coordinates, in integer
/// arithmetic so it is the CPU's to the bit: `morf_value::region::hash3`.
fn hash3(x: i32, y: i32, z: i32) -> f32 {
    var hash = (bitcast<u32>(x) * 0x8da6b343u) ^ (bitcast<u32>(y) * 0xd8163841u)
        ^ (bitcast<u32>(z) * 0xcb1ab31fu);
    hash = (hash ^ (hash >> 16u)) * 0x7feb352du;
    hash = (hash ^ (hash >> 15u)) * 0x846ca68bu;
    hash = hash ^ (hash >> 16u);
    return f32(hash >> 8u) / 16777216.0;
}

fn noise_plane(x: i32, y: i32, z: i32, curve: vec2<f32>) -> f32 {
    let a = hash3(x, y, z);
    let b = hash3(x + 1, y, z);
    let c = hash3(x, y + 1, z);
    let d = hash3(x + 1, y + 1, z);
    let top = a + (b - a) * curve.x;
    let bottom = c + (d - c) * curve.x;
    return top + (bottom - top) * curve.y;
}

/// Smooth value noise in [-1, 1], the third axis wrapping after 256 cells:
/// `morf_value::region::noise3`.
fn noise3(point: vec3<f32>) -> f32 {
    let cell = floor(point);
    let t = point - cell;
    let curve = t * t * t * (t * (t * 6.0 - 15.0) + 10.0);
    let x = i32(cell.x);
    let y = i32(cell.y);
    let near = i32(cell.z) & 255;
    let far = (near + 1) & 255;
    let a = noise_plane(x, y, near, curve.xy);
    let b = noise_plane(x, y, far, curve.xy);
    return (a + (b - a) * curve.z) * 2.0 - 1.0;
}

/// The point a repeated shape is measured at and the half-extents of one
/// copy, as `xy` and `zw`: the copy nearest the point of those that fit in
/// the layer's box. `morf_value::region::Modifiers::repeat`.
fn repeat_cell(point: vec2<f32>, half: vec2<f32>, cell: f32, gap: f32) -> vec4<f32> {
    let spacing = max(gap, 0.0);
    let pitch = cell + spacing;
    let count = max(floor((2.0 * half + spacing) / pitch), vec2<f32>(1.0));
    let middle = (count - 1.0) * 0.5;
    let index = clamp(floor(point / pitch + middle + 0.5), vec2<f32>(0.0), count - 1.0);
    return vec4<f32>(point - (index - middle) * pitch, min(vec2<f32>(cell * 0.5), half));
}

/// How much coverage a layer's scanlines leave at this point: dark lines
/// half their period tall, one where it has none.
fn scanline(local: vec2<f32>, layer: Layer) -> f32 {
    let period = layer.pattern.y;
    if period <= 0.0 {
        return 1.0;
    }
    let dark = fract(local.y / period) >= 0.5;
    return select(1.0, 1.0 - clamp(layer.pattern.z, 0.0, 1.0), dark);
}

fn layer_distance(local: vec2<f32>, layer: Layer) -> f32 {
    let turned = rotate(local - layer.rect.xy, layer.extra.y);
    // Into the shape's own frame through the inverse of its matrix, and
    // the distance scaled back by the map's smallest stretch so it never
    // overstates the distance on the surface.
    let centred = vec2<f32>(
        layer.frame.x * turned.x + layer.frame.z * turned.y,
        layer.frame.y * turned.x + layer.frame.w * turned.y,
    );
    let scale = layer.extras.y;
    var point = centred;
    var half = layer.rect.zw;
    if !MORF_BOX_ONLY && layer.modifiers.w > 0.0 {
        let copy = repeat_cell(centred, half, layer.modifiers.w, layer.pattern.x);
        point = copy.xy;
        half = copy.zw;
    }
    // The morph is a straight interpolation of the two distance fields.
    // Where the fields disagree about which side of the edge a point is on,
    // the crossing moves continuously between them, so the outline can
    // split or merge without any correspondence between the two shapes.
    //
    // A layer that is not morphing — the common case, and every layer of a
    // composition that only moves — evaluates one shape rather than two. One
    // call in a loop, not two: a driver compiles every shape again per call.
    let morphs = !MORF_BOX_ONLY && layer.kinds.z > 0.0 && u32(layer.kinds.y) != u32(layer.kinds.x);
    let shapes = select(1u, 2u, morphs);
    var value = 0.0;
    for (var side = 0u; side < shapes; side = side + 1u) {
        let kind = select(u32(layer.kinds.x), u32(layer.kinds.y), side == 1u);
        let measured = shape_distance(kind, point, half, layer) * scale;
        value = select(measured, mix(value, measured, layer.kinds.z), side == 1u);
    }
    // Noise moves the edge in the shape's own frame, so it travels with it.
    if !MORF_BOX_ONLY && layer.modifiers.x != 0.0 {
        let at = vec3<f32>(centred / max(layer.modifiers.y, 0.0001), layer.modifiers.z);
        value = value + layer.modifiers.x * noise3(at) * scale;
    }
    return value;
}

/// Walks the field's layers and resolves them into one surface.
///
/// Factored out because a shadow is the same composition sampled at an offset
/// point: one function, called twice, rather than a second copy of the loop
/// that could drift from this one. A layer whose bit is set in `omit` is left
/// out as if it were not there: nothing but a composition joined to an
/// empty one, which every operator already answers (a union with nothing is
/// the layer, a subtraction from nothing is nothing).
fn compose(local: vec2<f32>, base: vec4<f32>, first: u32, count: u32, omit: u32) -> Composed {
    var out: Composed;
    out.scan = 1.0;
    if MORF_SINGLE_BOX {
        let layer = layers[first];
        out.distance = sd_box(local - layer.rect.xy, layer.rect.zw, layer.radii);
        out.fill = layer.color;
        out.group = 0u;
        out.outline = layer.stroke;
        out.width = layer.pattern.w;
        return out;
    }
    if MORF_ONE_BOX {
        let layer = layers[first];
        let left_out = (omit & 1u) != 0u;
        out.distance = select(layer_distance(local, layer), 1e20, left_out);
        out.fill = select(layer.color, base, left_out);
        out.group = select(u32(layer.extras.x), 0u, left_out);
        out.outline = layer.stroke;
        out.width = layer.pattern.w;
        return out;
    }
    out.distance = 1e20;
    out.fill = base;
    if MORF_UNIFORM_COLOR { out.fill = layers[first].color; }
    out.group = 0u;
    for (var index = 0u; index < count; index = index + 1u) {
        if ((omit >> index) & 1u) != 0u {
            continue;
        }
        let layer = layers[first + index];
        let value = layer_distance(local, layer);
        let group = u32(layer.extras.x);
        // Box-only pipelines never see a scanline: they route elsewhere.
        var scan = 1.0;
        if !MORF_BOX_ONLY {
            scan = scanline(local, layer);
        }
        if index == 0u {
            out.distance = value;
            out.fill = layer.color;
            out.group = group;
            out.scan = scan;
            out.outline = layer.stroke;
            out.width = layer.pattern.w;
        } else {
            var operation = u32(layer.kinds.w);
            // Two different non-zero groups do not blend: the smooth operator
            // becomes its hard one where the surface here is the other's.
            if !MORF_UNIFORM_COLOR && operation >= 3u && operation <= 5u && group != 0u && out.group != 0u
                && group != out.group {
                operation = operation - 3u;
            }
            if !MORF_UNIFORM_COLOR {
                let weight = combine_color_weight(out.distance, value, operation, layer.extra.z);
                out.fill = mix(out.fill, layer.color, weight);
                if scan != out.scan {
                    out.scan = mix(out.scan, scan, weight);
                }
                if !MORF_BOX_ONLY && (any(layer.stroke != out.outline) || layer.pattern.w != out.width) {
                    out.outline = mix(out.outline, layer.stroke, weight);
                    out.width = mix(out.width, layer.pattern.w, weight);
                }
            }
            let before = out.distance;
            out.distance = combine(
                before,
                value,
                operation,
                layer.extra.z,
                u32(layer.extras.z),
                layer.corners.w,
            );
            // Only an operator that adds surface can make it this layer's.
            let adds = operation == 0u || operation == 3u || operation == 6u;
            if !MORF_UNIFORM_COLOR && adds && value < before {
                out.group = group;
            }
        }
    }
    return out;
}

// Replaced with a subgroup vote when the GPU supports it. An early exit
// must take the whole fragment group so the slow path keeps valid derivatives.
fn isolated_group(value: bool) -> bool { return false; }

// For a union, a layer farther outside than every seam radius cannot
// influence a nearby layer's painted edge. Most pixels in a row of cards
// belong to exactly one card, including while the others fade.
fn nearest_union(local: vec2<f32>, first: u32, count: u32, absent: u32) -> vec4<f32> {
    var nearest = 1e20;
    var second = 1e20;
    var which = 0u;
    var seam = 0.0;
    for (var index=0u; index<count; index++) {
        if ((absent >> index) & 1u) != 0u { continue; }
        let layer = layers[first+index];
        let distance = layer_distance(local,layer);
        if distance < nearest { second = nearest; nearest = distance; which = index; }
        else { second = min(second,distance); }
        if u32(layer.kinds.w) == 3u { seam = max(seam,max(layer.extra.z,0.0001)); }
    }
    return vec4<f32>(nearest,second,f32(which),seam);
}

// A field of one colour and no blend groups only needs the distances of
// its fade subsets. Advance all eight together, loading/measuring each layer
// once. Fixed vectors avoid per-fragment arrays and nested composition loops.
struct FadeDistances { lo: vec4<f32>, hi: vec4<f32> };

fn combine4(a: vec4<f32>, b: f32, operation: u32, blend: f32, profile: u32) -> vec4<f32> {
    let v = vec4<f32>(b);
    let k = max(blend, 0.0001);
    if profile == 1u && operation >= 3u && operation <= 5u {
        if operation == 3u {
            let x = max(vec4<f32>(k) - a, vec4<f32>(0.0));
            let y = max(k - b, 0.0);
            return max(vec4<f32>(k), min(a, v)) - sqrt(x*x + vec4<f32>(y*y));
        }
        let signed_b = select(b, -b, operation == 4u);
        let x = max(vec4<f32>(k) + a, vec4<f32>(0.0));
        let y = max(k + signed_b, 0.0);
        return min(vec4<f32>(-k), max(a, vec4<f32>(signed_b))) + sqrt(x*x + vec4<f32>(y*y));
    }
    switch operation {
        case 0u: { return min(a, v); }
        case 1u: { return max(a, -v); }
        case 2u: { return max(a, v); }
        case 3u: {
            let h = clamp(vec4<f32>(0.5) + 0.5 * (v-a) / k, vec4<f32>(0.0), vec4<f32>(1.0));
            return mix(v,a,h) - k*h*(vec4<f32>(1.0)-h);
        }
        case 4u: {
            let h = clamp(vec4<f32>(0.5) - 0.5 * (a+v) / k, vec4<f32>(0.0), vec4<f32>(1.0));
            return mix(a,-v,h) + k*h*(vec4<f32>(1.0)-h);
        }
        case 5u: {
            let h = clamp(vec4<f32>(0.5) - 0.5 * (v-a) / k, vec4<f32>(0.0), vec4<f32>(1.0));
            return mix(v,a,h) + k*h*(vec4<f32>(1.0)-h);
        }
        default: { return max(min(a,v), -max(a,v)); }
    }
}

fn compose_fades(local: vec2<f32>, first: u32, count: u32,
    omit_lo: vec4<u32>, omit_hi: vec4<u32>) -> FadeDistances {
    var distances = FadeDistances(vec4<f32>(1e20), vec4<f32>(1e20));
    for (var index=0u; index<count; index++) {
        let layer = layers[first+index];
        let value = layer_distance(local,layer);
        var lo = vec4<f32>(value);
        var hi = lo;
        if index != 0u {
            lo = combine4(distances.lo,value,u32(layer.kinds.w),layer.extra.z,u32(layer.extras.z));
            hi = combine4(distances.hi,value,u32(layer.kinds.w),layer.extra.z,u32(layer.extras.z));
        }
        let bit = vec4<u32>(1u << index);
        distances.lo = select(lo,distances.lo,(omit_lo & bit) != vec4<u32>(0u));
        distances.hi = select(hi,distances.hi,(omit_hi & bit) != vec4<u32>(0u));
    }
    return distances;
}

/// Where a configuration's own shader gets to decide the colour.
///
/// The default hands back what the field already resolved, so the base pipeline
/// costs nothing. When a node carries a shader, this body is replaced at
/// pipeline creation with a call into the compiled `morf_shader_main` — a
/// distinct pipeline per shader, because WGSL has no way to swap a function at
/// run time and a branch on a uniform would pay for a shader on every node that
/// does not have one.
///
/// The shape still comes from the field, so clipping, damage, hit testing and
/// the input region are untouched by anything a shader does.
fn morf_shader_hook(
    uv: vec2<f32>,
    local: vec2<f32>,
    coverage: f32,
    base: vec4<f32>,
) -> vec4<f32> {
    return base; // morf-hook: fill
}

/// Who decides how much of this pixel the node covers.
///
/// A material shader colours what the field already shaped, so the default
/// hands back the field's own coverage. A surface shader decides for itself,
/// and this body is replaced with one that returns the shader's alpha —
/// geometry and shader stop composing there, which is inherent to the mode
/// rather than a gap in it.
fn morf_coverage_hook(shader_alpha: f32, filled: f32) -> f32 {
    return filled; // morf-hook: coverage
}

const TAU: f32 = 6.28318530718;

/// Whether this pipeline writes into a gamma-blended target.
///
/// Set per pipeline by the host. Off, the target is sRGB and the hardware
/// encodes what is written, so blending happens in linear light. On, the
/// target is plain and the value written is already encoded, so the blend
/// unit mixes sRGB values the way a browser or Qt does.
override MORF_GAMMA_BLEND: bool = false;

/// A premultiplied linear colour as the target wants it: unchanged for a
/// linear target, and for a gamma one encoded as straight colour and
/// premultiplied again, so an opaque colour lands on the same bytes either
/// way and only the mixing differs.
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

/// Two stop colours mixed in the gradient's space. The mix is weighted by
/// alpha, so a run into `transparent` fades the colour out rather than
/// passing through grey.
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
            // Polar: lightness and chroma straight, hue by the shorter arc.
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

fn stop_position(material: u32, which: u32, index: u32) -> f32 {
    return materials[material].gradients[which].positions[index / 4u][index % 4u];
}

/// The stop list sampled at `amount`: the colour between the two stops it
/// falls among, the end colours beyond them, and a hard edge where two
/// stops share a position.
fn gradient_sample(material: u32, which: u32, amount: f32) -> vec4<f32> {
    let count = u32(materials[material].gradients[which].extra.y);
    let space = materials[material].gradients[which].extra.z;
    var previous_position = stop_position(material, which, 0u);
    var previous_color = materials[material].gradients[which].colors[0];
    if amount <= previous_position {
        return previous_color;
    }
    for (var index = 1u; index < count; index++) {
        let position = stop_position(material, which, index);
        let color = materials[material].gradients[which].colors[index];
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

/// What a gradient paints at this point, or the flat colour if there is none:
/// `which` is 0 for the fill's, 1 for the outline's.
fn gradient_fill(material: u32, which: u32, local: vec2<f32>, flat_color: vec4<f32>) -> vec4<f32> {
    let kind = materials[material].gradients[which].kind.x;
    if kind == 0.0 {
        return flat_color;
    }
    let shape = materials[material].shape;
    let point = local - shape.xy;
    let angle = materials[material].gradients[which].extra.x;
    let centre = materials[material].gradients[which].kind.yz;
    var amount = 0.0;
    if kind == 1.0 {
        // A line through the centre at `angle`, 0 pointing up and turning
        // clockwise, long enough that 0 and 1 land on the corners it points
        // between — the same line a stylesheet draws.
        let direction = vec2<f32>(sin(angle), -cos(angle));
        let length = abs(shape.z * direction.x) + abs(shape.w * direction.y);
        amount = dot(point - shape.zw * 0.5, direction) / max(length, 0.000001) + 0.5;
    } else if kind == 2.0 {
        // Measured as fractions of the rectangle, so the reach is an ellipse
        // the shape of the node.
        let normalized = point / max(shape.zw, vec2<f32>(0.000001));
        amount = distance(normalized, centre) / max(materials[material].gradients[which].kind.w, 0.000001);
    } else {
        let delta = point - centre * shape.zw;
        amount = fract((atan2(delta.x, -delta.y) - angle) / TAU);
    }
    return gradient_sample(material, which, clamp(amount, 0.0, 1.0));
}

/// Where a fragment is evaluated: the centre of its `grid`-sized cell, the
/// grid aligned to the surface through the node's own origin, or the fragment
/// itself when there is no grid. The CPU twin is
/// `morf_value::region::snap_to_grid`.
fn snap_to_grid(local: vec2<f32>, origin: vec2<f32>, grid: f32) -> vec2<f32> {
    if grid == 0.0 {
        return local;
    }
    if grid < 0.0 {
        // The field's own grid, from its corner moved to a whole pixel.
        let at = local + origin - floor(origin + vec2<f32>(0.5));
        return (floor(at / -grid) + vec2<f32>(0.5)) * -grid;
    }
    let at = local + origin;
    return (floor(at / grid) + vec2<f32>(0.5)) * grid - origin;
}

/// How much inner shadow, glow and rim light fall at one point, each zero
/// when the field has none.
struct Lit {
    inner: f32,
    glow: f32,
    rim: f32,
};

/// The composition's distance where the effects sample it, with the layers in
/// `omit` left out: under the shadow's offset, under the inner shadow's, and a
/// step across and a step down for the rim's direction. Each is `distance`
/// where its effect is off or sits where the surface does. One call in a loop
/// whose length the material sets: a driver compiles every shape per call.
fn around(
    local: vec2<f32>,
    distance: f32,
    m: u32,
    base: vec4<f32>,
    first: u32,
    count: u32,
    omit: u32,
) -> vec4<f32> {
    let shadow = materials[m].shadow.xy;
    let inner = materials[m].inner_shadow.xy;
    let rim = materials[m].rim;
    let casts = materials[m].shadow_color.a > 0.0 && any(shadow != vec2<f32>(0.0));
    let sunk = materials[m].inner_shadow_color.a > 0.0 && any(inner != vec2<f32>(0.0));
    let lit = materials[m].rim_color.a > 0.0 && rim.z > 0.0;
    let samples = select(select(select(0u, 1u, casts), 2u, sunk), 4u, lit);
    var found = vec4<f32>(distance);
    for (var index = select(1u, 0u, casts); index < samples; index = index + 1u) {
        if index == 1u && !sunk {
            continue;
        }
        var at = local - shadow;
        if index == 1u {
            at = local - inner;
        } else if index >= 2u {
            at = local + select(vec2<f32>(0.0, rim.w), vec2<f32>(rim.w, 0.0), index == 2u);
        }
        found[index] = compose(at, base, first, count, omit).distance;
    }
    return found;
}

/// The effects a field's distance gives at one point: `distance` and
/// `coverage` are the composition's there, `near` its distances round it
/// (`around`), and `edge` is half its pixel's derivative.
fn light(
    distance: f32,
    near: vec4<f32>,
    coverage: f32,
    outset: f32,
    edge: f32,
    antialiased: bool,
    m: u32,
) -> Lit {
    var lit = Lit(0.0, 0.0, 0.0);
    let floor_edge = select(0.0001, edge, antialiased);
    let inner = materials[m].inner_shadow;
    if materials[m].inner_shadow_color.a > 0.0 {
        // Inside the surface, wherever the surface moved by the offset and
        // shrunk by the spread does not reach.
        let soft = max(inner.z, floor_edge);
        lit.inner = coverage * smoothstep(-soft, soft, near.y + inner.w);
    }
    let glow = materials[m].glow;
    if materials[m].glow_color.a > 0.0 && glow.x > 0.0 {
        let outside = max(distance - outset, 0.0);
        lit.glow = pow(clamp(1.0 - outside / glow.x, 0.0, 1.0), max(glow.y, 0.0001));
    }
    let rim = materials[m].rim;
    if materials[m].rim_color.a > 0.0 && rim.z > 0.0 {
        // The surface's direction from two more samples a pixel away, or a
        // grid cell away on a grid.
        let normal = vec2<f32>(near.z - distance, near.w - distance);
        let facing = max(dot(normal / max(length(normal), 0.000001), rim.xy), 0.0);
        let depth = outset - distance;
        let band = select(
            step(depth, rim.z),
            1.0 - smoothstep(0.0, rim.z, depth),
            antialiased,
        );
        lit.rim = coverage * band * facing;
    }
    return lit;
}

fn dash_length(m: u32, index: u32) -> f32 {
    return max(materials[m].dashes[index / 4u][index % 4u], 0.0);
}

/// How much of the outline is drawn at this point once it is trimmed and
/// dashed: the nearest point of the traced outline says how far along it
/// this point is, and the trim and the dashes keep or drop that distance.
fn outline_mask(local: vec2<f32>, m: u32, ramp: f32) -> f32 {
    let trace = materials[m].trace;
    let first = u32(trace.x);
    let points = u32(trace.y);
    var nearest = 1e20;
    var along = 0.0;
    var looped = 0.0;
    for (var index = 0u; index + 1u < points; index = index + 1u) {
        let measure = outline[first + 2u * index + 1u];
        if measure.y < 0.0 {
            continue;
        }
        let start = outline[first + 2u * index];
        let end = outline[first + 2u * index + 2u];
        let next = outline[first + 2u * index + 3u];
        let span = end - start;
        let t = clamp(dot(local - start, span) / max(dot(span, span), 1e-8), 0.0, 1.0);
        let offset = local - start - span * t;
        let squared = dot(offset, offset);
        if squared < nearest {
            nearest = squared;
            along = mix(measure.x, next.x, t);
            looped = mix(measure.y, abs(next.y), t);
        }
    }
    let style = materials[m].stroke_style;
    var mask = 1.0;
    if style.z > 0.0 {
        mask = mask * smoothstep(-ramp, ramp, along - style.z * trace.z);
    }
    if style.w < 1.0 {
        mask = mask * smoothstep(ramp, -ramp, along - style.w * trace.z);
    }
    let dashes = u32(style.y);
    var period = 0.0;
    for (var index = 0u; index < dashes; index = index + 1u) {
        period = period + dash_length(m, index);
    }
    if period > 0.0 {
        let at = looped + style.x - floor((looped + style.x) / period) * period;
        var low = 0.0;
        var signed = 0.0;
        for (var index = 0u; index < dashes; index = index + 1u) {
            let high = low + dash_length(m, index);
            if at < high || index + 1u == dashes {
                // Negative inside a dash, positive inside a gap.
                let inside = min(at - low, high - at);
                signed = select(inside, -inside, (index & 1u) == 0u);
                break;
            }
            low = high;
        }
        mask = mask * smoothstep(ramp, -ramp, signed);
    }
    return mask;
}

// The fade mask, subset count and weights come from flat instance attributes
// and their storage records. They are uniform within each primitive's quad,
// although WGSL's analysis cannot infer that through storage-buffer reads.
// Keep each subset's derivative beside its composition: carrying eight sets
// of values across the branch crashes Turnip's IR3 DCE on the Adreno 810.
@fragment
@diagnostic(off, derivative_uniformity)
fn fs_main(input: VertexOutput) -> @location(0) vec4<f32> {
    let first = u32(input.style.z);
    let count = u32(input.style.w);
    // The high bit marks a tile the host found deep inside a surface of one
    // colour: every layer there would only agree that the pixel is filled.
    let material_index = input.material & 0x7fffffffu;
    let solid = (input.material & 0x80000000u) != 0u;
    let material = materials[material_index];
    let local = snap_to_grid(input.local, input.origin, material.border.w);
    // Layers with no opacity are left out; layers partly there are mixed in
    // further down. Both masks are empty for almost every field.
    let absent = u32(material.effects.x + 0.5);
    let fading = select(u32(material.effects.w + 0.5), 0u, solid);
    if MORF_UNIFORM_COLOR && fading != 0u && material.border.z > 0.5 && material.shadow_color.a == 0.0 {
        let nearby = nearest_union(local,first,count,absent);
        let antialiased = material.border.y > 0.5;
        let ramp = select(0.0001,max(input.style.y,max(fwidth(nearby.x),0.0001)*0.5),antialiased);
        let width = max(input.style.x,0.0);
        let alignment = material.border.x;
        let outset = select(select(0.0,width,alignment>=1.5),width*0.5,alignment==1.0);
        if isolated_group(nearby.y > nearby.w + ramp + outset) {
            let index = u32(nearby.z);
            // The general path mixes its first three fading layers; later
            // ones are whole. Keep that policy exactly in this fast path.
            let mixes = ((fading >> index) & 1u) != 0u && countOneBits(fading & ((1u << index)-1u)) < 3u;
            let opacity = select(1.0,1.0-layers[first+index].extras.w,mixes);
            let coverage = smoothstep(ramp,-ramp,nearby.x-outset)*opacity;
            let filled = smoothstep(ramp,-ramp,nearby.x+width-outset)*opacity;
            let fill = gradient_fill(material_index,0u,local,layers[first].color);
            let fill_alpha = fill.a*filled;
            let outline_alpha = input.outline.a*max(coverage-filled,0.0);
            let alpha = fill_alpha+outline_alpha;
            let rgb = fill.rgb*fill_alpha+input.outline.rgb*outline_alpha;
            return morf_blend_output(vec4<f32>(mix(rgb,material.color_overlay.rgb*alpha,material.color_overlay.a),alpha));
        }
    }
    var surface: Composed;
    if solid {
        surface.distance = -1.0e4;
        surface.fill = layers[first].color;
        surface.group = 0u;
        surface.scan = 1.0;
        surface.outline = input.outline;
        surface.width = input.style.x;
    } else {
        surface = compose(local, input.fill, first, count, absent);
    }
    let distance = surface.distance;

    // The derivative gives one pixel of coverage whatever the surface scale,
    // and `softness` widens it deliberately on top of that.
    let edge = max(fwidth(distance), 0.0001) * 0.5;
    let softness = max(input.style.y, edge);
    // An unantialiased border is a hard step: the same crossing, with no ramp.
    let antialiased = material.border.y > 0.5;
    let ramp = select(0.0001, softness, antialiased);

    // One outline, placed by its alignment. Inside is what a rectangle border
    // has always meant; centred is what a field stroke has always meant. They
    // were two mechanisms in two shaders for the same band of pixels.
    // Layers with outlines of their own carry them through the composition.
    let layered = material.trace.w > 0.5;
    var stroke = select(input.outline, surface.outline, layered);
    let width = max(select(input.style.x, surface.width, layered), 0.0);
    let alignment = material.border.x;
    let outset = select(select(0.0, width, alignment >= 1.5), width * 0.5, alignment == 1.0);
    let inset = width - outset;

    var coverage = smoothstep(ramp, -ramp, distance - outset);
    var filled = smoothstep(ramp, -ramp, distance + inset);
    if surface.scan != 1.0 {
        coverage = coverage * surface.scan;
        filled = filled * surface.scan;
    }
    var flat_fill = surface.fill;

    // A shadow is this same composition, moved and dilated. Dilating a
    // signed distance field is subtraction — no need to grow every layer's
    // rectangle and hope the corners follow, which is what the rounded-box
    // shadow used to do. `shadowed` is how much of it falls here: outside,
    // the moved surface's coverage; inside, the part of this surface the
    // moved one does not cover.
    let casts = material.shadow_color.a > 0.0;
    let spread = material.effects.z;
    let shadow_softness = max(material.effects.y, edge);
    let inner = material.shadow.z > 0.5;
    let offset_point = local - material.shadow.xy;
    var shadowed = 0.0;
    var near = vec4<f32>(distance);
    if fading == 0u {
        near = around(local, distance, material_index, input.fill, first, count, absent);
    }
    if casts && fading == 0u {
        // A centred shadow has the same distance field as the surface.
        let shadow_distance = near.x - spread;
        shadowed = select(
            smoothstep(shadow_softness, -shadow_softness, shadow_distance),
            coverage * smoothstep(-shadow_softness, shadow_softness, shadow_distance),
            inner,
        );
    }
    var lit = Lit(0.0, 0.0, 0.0);
    if fading == 0u {
        lit = light(distance, near, coverage, outset, edge, antialiased, material_index);
    }

    // A layer partly there. Opacity means the field is mixed between the
    // composition without the layer and the one with it, weighted by the
    // opacity: at 0 it is as if the layer were absent, at 1 it is whole, and
    // in between its shape, the seam it makes with the others and its colour
    // fade together while everything it does not touch stays as it was.
    // Several layers fading at once are each there or not independently, so
    // every combination is composed and weighted by how likely it is -- up to
    // three of them; a fourth fading at the same time is drawn whole.
    if MORF_UNIFORM_COLOR && fading != 0u {
        let c0 = materials[material_index].fade_combinations[0];
        let c1 = materials[material_index].fade_combinations[1];
        let c2 = materials[material_index].fade_combinations[2];
        let c3 = materials[material_index].fade_combinations[3];
        let c4 = materials[material_index].fade_combinations[4];
        let c5 = materials[material_index].fade_combinations[5];
        let c6 = materials[material_index].fade_combinations[6];
        let c7 = materials[material_index].fade_combinations[7];
        let omit_lo = vec4<u32>(vec4<f32>(c0.y,c1.y,c2.y,c3.y));
        let omit_hi = vec4<u32>(vec4<f32>(c4.y,c5.y,c6.y,c7.y));
        let weights_lo = vec4<f32>(c0.x,c1.x,c2.x,c3.x);
        let weights_hi = vec4<f32>(c4.x,c5.x,c6.x,c7.x);
        let parts = compose_fades(local,first,count,omit_lo,omit_hi);
        let ramps_lo = select(vec4<f32>(0.0001),max(vec4<f32>(input.style.y),max(fwidth(parts.lo),vec4<f32>(0.0001))*0.5),antialiased);
        let ramps_hi = select(vec4<f32>(0.0001),max(vec4<f32>(input.style.y),max(fwidth(parts.hi),vec4<f32>(0.0001))*0.5),antialiased);
        let covers_lo = smoothstep(ramps_lo,-ramps_lo,parts.lo-vec4<f32>(outset));
        let covers_hi = smoothstep(ramps_hi,-ramps_hi,parts.hi-vec4<f32>(outset));
        coverage = dot(weights_lo,covers_lo)+dot(weights_hi,covers_hi);
        filled = dot(weights_lo,smoothstep(ramps_lo,-ramps_lo,parts.lo+vec4<f32>(inset)))
            +dot(weights_hi,smoothstep(ramps_hi,-ramps_hi,parts.hi+vec4<f32>(inset)));
        flat_fill = layers[first].color;
        if casts {
            var shadows = parts;
            if any(material.shadow.xy != vec2<f32>(0.0)) {
                shadows = compose_fades(offset_point,first,count,omit_lo,omit_hi);
            }
            let wide = vec4<f32>(shadow_softness);
            let shadow_lo = shadows.lo - vec4<f32>(spread);
            let shadow_hi = shadows.hi - vec4<f32>(spread);
            shadowed = dot(weights_lo,select(smoothstep(wide,-wide,shadow_lo),covers_lo*smoothstep(-wide,wide,shadow_lo),inner))
                +dot(weights_hi,select(smoothstep(wide,-wide,shadow_hi),covers_hi*smoothstep(-wide,wide,shadow_hi),inner));
        }
    } else if !MORF_UNIFORM_COLOR && MORF_LAYER_FADES && fading != 0u {
        coverage = 0.0;
        filled = 0.0;
        shadowed = 0.0;
        var painted = vec3<f32>(0.0);
        var painted_alpha = 0.0;
        var outlined = vec3<f32>(0.0);
        var outlined_alpha = 0.0;
        let subsets = u32(material.shadow.w);
        for (var subset = 0u; subset < subsets; subset = subset + 1u) {
            let combination = materials[material_index].fade_combinations[subset];
            let weight = combination.x;
            let omit = u32(combination.y);
            let part = compose(local, input.fill, first, count, omit);
            let part_edge = fwidth(part.distance);
            // The same ramp the whole path takes, from this combination's
            // own derivative.
            let part_ramp = select(
                0.0001,
                max(input.style.y, max(part_edge, 0.0001) * 0.5),
                antialiased,
            );
            let d = part.distance;
            let part_width = max(select(width, part.width, layered), 0.0);
            let part_outset = select(select(0.0, part_width, alignment >= 1.5), part_width * 0.5, alignment == 1.0);
            let part_inset = part_width - part_outset;
            let part_coverage = smoothstep(part_ramp, -part_ramp, d - part_outset) * part.scan;
            let part_filled = smoothstep(part_ramp, -part_ramp, d + part_inset) * part.scan;
            let fill = part.fill;
            coverage = coverage + weight * part_coverage;
            filled = filled + weight * part_filled;
            painted = painted + weight * part_filled * fill.a * fill.rgb;
            painted_alpha = painted_alpha + weight * part_filled * fill.a;
            if layered {
                let band = weight * max(part_coverage - part_filled, 0.0) * part.outline.a;
                outlined = outlined + band * part.outline.rgb;
                outlined_alpha = outlined_alpha + band;
            }
            let part_near = around(local, d, material_index, input.fill, first, count, omit);
            let part_lit = light(
                d, part_near, part_coverage, part_outset, max(part_edge, 0.0001) * 0.5,
                antialiased, material_index,
            );
            lit.inner = lit.inner + weight * part_lit.inner;
            lit.glow = lit.glow + weight * part_lit.glow;
            lit.rim = lit.rim + weight * part_lit.rim;
            if casts {
                let shadow_distance = part_near.x - spread;
                shadowed = shadowed + weight * select(
                    smoothstep(shadow_softness, -shadow_softness, shadow_distance),
                    part_coverage * smoothstep(-shadow_softness, shadow_softness, shadow_distance),
                    inner,
                );
            }
        }
        // The fill as a colour and the alpha that, times `filled`, gives back
        // exactly the paint the combinations laid down.
        if painted_alpha > 0.000001 && filled > 0.000001 {
            flat_fill = vec4<f32>(painted / painted_alpha, painted_alpha / filled);
        }
        let band = coverage - filled;
        if layered && outlined_alpha > 0.000001 && band > 0.000001 {
            stroke = vec4<f32>(outlined / outlined_alpha, outlined_alpha / band);
        }
    }

    var fill_color = gradient_fill(material_index, 0u, local, flat_fill);
    stroke = gradient_fill(material_index, 1u, local, stroke);
    // Normalised across the node's own rectangle, which is what a shader means
    // by `uv` and what makes one read the same at any size.
    let shader_uv = (local - material.shape.xy) / max(material.shape.zw, vec2<f32>(0.000001));
    fill_color = morf_shader_hook(shader_uv, local, coverage, fill_color);
    let fill_alpha = fill_color.a * morf_coverage_hook(fill_color.a, filled);
    var outline_alpha = stroke.a * max(coverage - filled, 0.0);
    if !MORF_ANALYTIC && material.trace.y > 0.0 && outline_alpha > 0.0 {
        outline_alpha = outline_alpha * outline_mask(local, material_index, ramp);
    }
    let shape = vec4<f32>(
        fill_color.rgb * fill_alpha + stroke.rgb * outline_alpha,
        fill_alpha + outline_alpha,
    );

    var result = shape;
    if lit.inner > 0.0 {
        let amount = material.inner_shadow_color.a * lit.inner;
        result = vec4<f32>(mix(result.rgb, material.inner_shadow_color.rgb * result.a, amount), result.a);
    }
    if lit.rim > 0.0 {
        let amount = material.rim_color.a * lit.rim;
        result = vec4<f32>(mix(result.rgb, material.rim_color.rgb * result.a, amount), result.a);
    }
    if casts {
        if inner {
            // Inside the surface, darkened where the offset shape is *not*.
            let amount = material.shadow_color.a * shadowed;
            result = vec4<f32>(
                mix(result.rgb, material.shadow_color.rgb * result.a, amount),
                result.a,
            );
        } else {
            let alpha = material.shadow_color.a * shadowed;
            let layer = vec4<f32>(material.shadow_color.rgb * alpha, alpha);
            result = result + layer * (1.0 - result.a);
        }
    }
    if lit.glow > 0.0 {
        let alpha = material.glow_color.a * lit.glow;
        result = result + vec4<f32>(material.glow_color.rgb * alpha, alpha) * (1.0 - result.a);
    }

    return morf_blend_output(vec4<f32>(
        mix(result.rgb, material.color_overlay.rgb * result.a, material.color_overlay.a),
        result.a,
    ));
}
