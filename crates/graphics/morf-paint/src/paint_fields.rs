use morf_layout::{Layout, Transform2D};
use morf_scene::{Color, Element, NodeHandle, Scene};
use morf_value::region::{BlendProfile, Operation, Shape};

use crate::{commands::*, effects::*, sdf::*};

mod looks;
mod outline_source;
mod placement;

pub(crate) use looks::field_look;
use looks::{layer_corners, layer_look, layer_seam};
use outline_source::{glyph_run, weighted};
use placement::{IDENTITY_LINEAR, Placement, TrackedLayer, layer_matrix, tracked_placement};

/// What a field hands down to every layer that does not speak for itself.
///
/// The container owns the compound: one blend, one fill, one position along the
/// morph. A layer opts out by naming its own.
#[derive(Clone, Copy)]
pub(crate) struct FieldDefaults {
    pub(crate) blend: f32,
    pub(crate) color: Color,
    pub(crate) morph: f32,
    /// The tint inherited from an ancestor.
    ///
    /// The field's own fill has always had this composited in; its layers did
    /// not, so tinting a subtree changed a field that fell back to the field
    /// colour and left alone every layer that named its own — half a field
    /// taking the tint and half of it ignoring it.
    pub(crate) overlay: Color,
    /// The shape of every smooth seam in the field.
    pub(crate) profile: BlendProfile,
    /// Steps in every `Stairs` seam in the field.
    pub(crate) blend_steps: f32,
    /// Where the field itself is drawn: its node and every ancestor
    /// transform. A layer that tracks another node is placed relative to it.
    pub(crate) transform: Transform2D,
    /// The opacity of every node between the field and here: a layer's own
    /// is multiplied by it. One at the field itself, whose own opacity fades
    /// the whole composition as a group instead.
    pub(crate) opacity: f32,
}

impl FieldDefaults {
    /// What the field `node`, drawn through `transform` and tinted by
    /// `overlay`, hands its layers.
    pub(crate) fn of(
        scene: &Scene,
        node: NodeHandle,
        transform: Transform2D,
        overlay: Color,
    ) -> Result<Self, RenderError> {
        Ok(Self {
            blend: scene.number(node, "blend")?.max(0.0) as f32,
            color: apply_overlay(scene.color_value(node, "fill_color")?, overlay),
            morph: scene.number(node, "morph_progress")?.clamp(0.0, 1.0) as f32,
            overlay,
            profile: BlendProfile::parse(scene.string_value(node, "blend_profile")?)
                .unwrap_or_default(),
            blend_steps: scene.number(node, "blend_steps")?.clamp(1.0, 64.0) as f32,
            transform,
            opacity: 1.0,
        })
    }
}

/// Reads everything beneath a field that has a shape, in composition order.
///
/// This is what makes fields the foundation rather than a separate kind of
/// drawing: an ordinary `Rect` under an `Sdf` becomes a rounded-box layer, and
/// the walk descends through the positioners, so a `Row` of rects laid out by
/// the normal layout engine arrives here as a row of fields to fuse. Anything
/// without a field of its own — text, images, a mouse area — is left alone and
/// paints over the composition as usual.
///
/// A nested `Sdf` is not descended into. It is its own composition with its own
/// fill, and folding its layers into the parent would silently discard that.
pub(crate) fn field_layers(
    scene: &Scene,
    layout: &Layout,
    node: NodeHandle,
    defaults: FieldDefaults,
    layers: &mut Vec<SdfLayer>,
) -> Result<(), RenderError> {
    field_layers_of(scene, layout, node, defaults, &mut |_, layer| {
        layers.push(layer)
    })
}

/// [`field_layers`], each layer handed to `sink` with the node it is read
/// from.
pub(crate) fn field_layers_of(
    scene: &Scene,
    layout: &Layout,
    node: NodeHandle,
    defaults: FieldDefaults,
    sink: &mut dyn FnMut(NodeHandle, SdfLayer),
) -> Result<(), RenderError> {
    for &child in scene.children(node)? {
        // A mask is the field's mask, not one of its shapes.
        if !scene.bool_value(child, "visible")? || scene.is_mask(child) {
            continue;
        }
        let element = scene.element(child)?;
        if element == Element::Sdf {
            continue;
        }
        // A node's opacity fades the layers under it as it fades anything
        // else it holds.
        let defaults = FieldDefaults {
            opacity: defaults.opacity * scene.number(child, "opacity")?.clamp(0.0, 1.0) as f32,
            ..defaults
        };
        match element {
            Element::SdfShape => {
                if let Some(layer) = shape_layer(scene, layout, child, defaults)? {
                    sink(child, layer);
                }
            }
            Element::Rect | Element::ClipRect => {
                if let Some(layer) = rect_layer(scene, layout, child, defaults)? {
                    sink(child, layer);
                }
                // A rect may still position children, and those children are
                // part of the same composition.
                field_layers_of(scene, layout, child, defaults, sink)?;
            }
            _ => field_layers_of(scene, layout, child, defaults, sink)?,
        }
    }
    Ok(())
}

/// Whether a node's own paint is absorbed by an enclosing field.
///
/// A rect that became a layer must not also be drawn as a rect, or the
/// composition is painted twice — once fused and once with every seam back.
pub(crate) fn absorbed_by_field(element: Element) -> bool {
    matches!(
        element,
        Element::Rect | Element::ClipRect | Element::SdfShape
    )
}

/// Reads one `SdfShape` into a layer.
fn shape_layer(
    scene: &Scene,
    layout: &Layout,
    node: NodeHandle,
    defaults: FieldDefaults,
) -> Result<Option<SdfLayer>, RenderError> {
    let own_rotation = scene.number(node, "rotation")? as f32;
    let own_matrix = layer_matrix(scene, node)?;
    let own_radii = rect_radii(scene, node)?.map(|radius| radius as f32);
    // A tracking layer is wherever its node is drawn; any other is where its
    // own layout put it.
    let placement = match scene.track(node) {
        Some(target) => tracked_placement(
            scene,
            layout,
            target,
            defaults.transform,
            TrackedLayer {
                rotation: own_rotation,
                matrix: own_matrix,
                radii: own_radii,
            },
        )?,
        None => layout.geometry(node).map(|bounds| Placement {
            bounds,
            rotation: own_rotation,
            matrix: own_matrix,
            radii: own_radii,
        }),
    };
    let Some(Placement {
        bounds,
        rotation,
        matrix,
        radii,
    }) = placement
    else {
        return Ok(None);
    };
    // A named letter decides the family: it is one particular outline, not a
    // shape with parameters, so there is nothing for `shape` to say about it.
    let glyph = scene.string_value(node, "glyph")?.chars().next();
    let glyph_morph_to = scene.string_value(node, "glyph_morph_to")?.chars().next();
    // And a named drawing does the same. Read as a borrow first and only
    // allocated when there is one, so a plain shape pays nothing per frame.
    let svg_source = match scene.string_value(node, "source")? {
        "" => None,
        source => Some(source),
    };
    let run = glyph_run(scene, node)?;
    let name = scene.string_value(node, "shape")?;
    let named = shape_named(scene, name)?;
    // Naming a letter is enough to mean the layer *is* that letter, unless the
    // shape was named too — which is how a shape morphs into a letter rather
    // than out of one.
    let shape = if (glyph.is_some() || svg_source.is_some() || run.is_some()) && name == "circle" {
        Shape::Polygon
    } else {
        named
    };
    let target = scene.string_value(node, "morph_to")?;
    let morph_to = if target.is_empty() {
        shape
    } else {
        shape_named(scene, target)?
    };
    let custom = if shape.is_custom() || morph_to.is_custom() {
        custom_params(scene, node, name)?
    } else {
        [0.0; 4]
    };
    let operation = scene.string_value(node, "operation")?;
    let operation = Operation::parse(operation)
        .ok_or_else(|| RenderError::Scene(format!("unknown SdfShape operation `{operation}`")))?;
    let (profile, blend_steps) = layer_seam(scene, node, defaults)?;
    let look = layer_look(scene, node, defaults)?;
    let mut bounds = bounds;
    bounds.x += f64::from(look.jitter[0]);
    bounds.y += f64::from(look.jitter[1]);
    Ok(Some(SdfLayer {
        glyph,
        glyph_morph_to,
        svg_source: svg_source.map(Into::into),
        svg_source_morph_to: match scene.string_value(node, "source_morph_to")? {
            "" => None,
            source => Some(source.into()),
        },
        // Only a letter has a face. Asking for the string when there is no
        // glyph would allocate on every plain shape in every field, every
        // frame, to describe something that is never read.
        font_family: match glyph {
            Some(_) => Some(weighted(
                scene.string_value(node, "font_family")?,
                scene.number(node, "font_weight")?,
            )),
            None => None,
        },
        font_family_morph_to: match glyph {
            Some(_) => match scene.string_value(node, "font_family_morph_to")? {
                "" => None,
                named => Some(weighted(named, scene.number(node, "font_weight")?)),
            },
            None => None,
        },
        run,
        fit_canvas: scene.string_value(node, "fit")? == "canvas",
        bounds,
        color: layer_color(scene, node, defaults)?,
        shape,
        morph_to,
        morph: {
            let own = scene.number(node, "morph_progress")?;
            if own < 0.0 {
                defaults.morph
            } else {
                own as f32
            }
        }
        .clamp(0.0, 1.0),
        operation,
        blend: layer_blend(scene, node, defaults.blend)?,
        opacity: defaults.opacity,
        rotation,
        matrix,
        blend_group: scene.number(node, "blend_group")?.clamp(0.0, 65_535.0) as u32,
        profile,
        blend_steps,
        corners: layer_corners(scene, node)?,
        modifiers: look.modifiers,
        scanlines: look.scanlines,
        stroke_color: look.stroke_color,
        stroke_width: look.stroke_width,
        radii,
        points: scene.number(node, "points")?.clamp(3.0, 64.0) as f32,
        inner_radius: scene.number(node, "inner_radius")?.clamp(0.01, 1.0) as f32,
        thickness: scene.number(node, "thickness")?.max(0.0) as f32,
        angle: scene.number(node, "angle")?.clamp(0.0, 360.0) as f32,
        custom,
    }))
}

/// A built-in family by name, or a registered shape.
fn shape_named(scene: &Scene, name: &str) -> Result<Shape, RenderError> {
    Shape::parse(name)
        .or_else(|| scene.custom_shape(name).map(|(id, _)| Shape::Custom(id)))
        .ok_or_else(|| RenderError::Scene(format!("unknown SdfShape shape `{name}`")))
}

/// A registered shape's parameters on `node`: by the names its `shape`
/// declared, or by position when only `morph_to` is registered.
fn custom_params(scene: &Scene, node: NodeHandle, shape: &str) -> Result<[f32; 4], RenderError> {
    let mut params = [0.0; 4];
    match scene.custom_shape(shape) {
        Some((_, names)) => {
            for (slot, name) in params.iter_mut().zip(names) {
                *slot = scene.number(node, name)? as f32;
            }
        }
        None => {
            for (slot, name) in params
                .iter_mut()
                .zip(["param_1", "param_2", "param_3", "param_4"])
            {
                *slot = scene.number(node, name)? as f32;
            }
        }
    }
    Ok(params)
}

/// Reads an ordinary rect into a rounded-box layer.
///
/// A field box carries one corner radius where a rect carries four, so the
/// largest of them is used: a rect that is round on one corner reads as round
/// rather than square once it is part of a fused surface.
fn rect_layer(
    scene: &Scene,
    layout: &Layout,
    node: NodeHandle,
    defaults: FieldDefaults,
) -> Result<Option<SdfLayer>, RenderError> {
    let Some(bounds) = layout.geometry(node) else {
        return Ok(None);
    };
    if bounds.width <= 0.0 || bounds.height <= 0.0 {
        return Ok(None);
    }
    let blend = layer_blend(scene, node, defaults.blend)?;
    Ok(Some(SdfLayer {
        glyph: None,
        glyph_morph_to: None,
        font_family: None,
        svg_source: None,
        svg_source_morph_to: None,
        font_family_morph_to: None,
        run: None,
        fit_canvas: false,
        bounds,
        // A rect brings its own colour into the composition, so a fused row of
        // differently coloured rects keeps every one of them and blends across
        // the seams rather than flattening to a single fill.
        color: scene
            .color_value(node, "color")
            .map_or(defaults.color, |color| {
                apply_overlay(color, defaults.overlay)
            }),
        shape: Shape::Box,
        morph_to: Shape::Box,
        morph: 0.0,
        // A rect joins what is already there, smoothly when the field asks for
        // it. Nothing about the rect had to be written differently to take
        // part; it is the container that decides.
        operation: if blend > 0.0 {
            Operation::SmoothUnion
        } else {
            Operation::Union
        },
        blend,
        opacity: defaults.opacity,
        rotation: scene.number(node, "rotation")? as f32,
        matrix: IDENTITY_LINEAR,
        blend_group: 0,
        profile: defaults.profile,
        blend_steps: defaults.blend_steps,
        corners: layer_corners(scene, node)?,
        modifiers: Default::default(),
        scanlines: [0.0; 2],
        stroke_color: Color::rgba8(0, 0, 0, 0),
        stroke_width: -1.0,
        // All four, so a rect rounded on one edge keeps that shape once it is
        // part of a fused surface instead of collapsing to a single radius.
        radii: rect_radii(scene, node)?.map(|radius| radius as f32),
        points: 5.0,
        inner_radius: 0.5,
        thickness: 0.0,
        angle: 90.0,
        custom: [0.0; 4],
    }))
}

/// A layer's own fill, falling back to the field's when it names none.
///
/// Transparent is the sentinel rather than a missing property, so a layer that
/// wants the field's colour simply says nothing.
fn layer_color(
    scene: &Scene,
    node: NodeHandle,
    defaults: FieldDefaults,
) -> Result<Color, RenderError> {
    let own = scene.color_value(node, "fill_color")?;
    // The default already carries the overlay; a layer's own colour has to have
    // it applied here, so both answers are tinted the same way.
    Ok(if own.alpha > 0.0 {
        apply_overlay(own, defaults.overlay)
    } else {
        defaults.color
    })
}

/// A layer's own seam radius, falling back to the field's.
fn layer_blend(scene: &Scene, node: NodeHandle, default_blend: f32) -> Result<f32, RenderError> {
    let own = scene.number(node, "blend").unwrap_or(0.0).max(0.0) as f32;
    Ok(if own > 0.0 { own } else { default_blend })
}
