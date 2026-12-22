//! The draw command each kind of node paints for itself: text, images,
//! icons and field compositions, read off the scene.

use super::*;

/// The border a bordered `ClipRect` draws over what it holds.
pub(super) fn clip_border_command(
    scene: &Scene,
    node: NodeHandle,
    (bounds, transform, clip): (Geometry, Transform2D, Option<Geometry>),
    radii: [f64; 4],
    color_overlay: Color,
) -> Result<DrawCommand, RenderError> {
    Ok(DrawCommand::Quad {
        node,
        bounds,
        transform,
        clip,
        color: Color::rgba8(0, 0, 0, 0),
        color_overlay: Color::rgba8(0, 0, 0, 0),
        gradient: None,
        radii,
        border_width: scene.number(node, "border_width")?,
        antialiasing: scene.bool_value(node, "antialiasing")?,
        border_pixel_aligned: scene.bool_value(node, "border_pixel_aligned")?,
        border_color: apply_overlay(scene.color_value(node, "border_color")?, color_overlay),
        blur: 0.0,
        shadow_color: Color::rgba8(0, 0, 0, 0),
        shadow_blur: 0.0,
        shadow_spread: 0.0,
        shadow_offset_x: 0.0,
        shadow_offset_y: 0.0,
        shadow_inner: false,
        // The border a ClipRect overlays is not the node's own fill, so it
        // carries no shader: the shader belongs to what is inside.
        shader: None,
    })
}

/// The height of a face's tallest letters over its lowest, in ems.
const FACE_EMS: f64 = 1.2;

/// How far a slanted letter leans out of its own advance, in ems.
const LEAN_EMS: f64 = 0.15;

/// How far a run's glyphs may reach past its box: the pixel their edges fade
/// over and what a field style adds to it, a slant's lean, a run wider or
/// taller than the box it was given, and letters taller than a tight line.
fn text_reach(
    natural: Option<morf_layout::Size>,
    bounds: Geometry,
    size: f64,
    style: &morf_layout::TextStyle,
    field: &DistanceFieldStyle,
) -> [f64; 4] {
    let edge = 1.0
        + f64::from(field.thickness.max(0.0))
        + f64::from(field.softness.max(0.0))
        + f64::from(field.outline_width.max(0.0));
    let lean = if style.font_style == morf_layout::FontStyle::Normal {
        0.0
    } else {
        size * LEAN_EMS
    };
    let natural = natural.unwrap_or(morf_layout::Size {
        width: 0.0,
        height: 0.0,
    });
    let wide = (natural.width - bounds.width).max(0.0) + lean + edge;
    let tall = (natural.height - bounds.height).max(0.0);
    let line = match style.line_height {
        morf_layout::LineHeight::Multiple(times) => times * size,
        morf_layout::LineHeight::Pixels(pixels) => pixels,
    };
    let hang = ((size * FACE_EMS - line) / 2.0).max(0.0) + edge;
    [wide, hang, wide, tall + hang]
}

/// A `Text` node's shaped run, as it stands.
pub(super) fn text_command(
    (scene, layout): (&Scene, &Layout),
    node: NodeHandle,
    bounds: Geometry,
    transform: Transform2D,
    clip: Option<Geometry>,
    inherited: &PaintContext,
    color_overlay: Color,
) -> Result<DrawCommand, RenderError> {
    let size = scene.number(node, "font_size")?;
    let style = morf_layout::TextStyle::from_scene(scene, node)
        .map_err(|error| RenderError::Scene(error.to_string()))?;
    let field_style = DistanceFieldStyle {
        hard: style.hard,
        ..text_field_style(scene, node)?
    };
    Ok(DrawCommand::Text {
        node,
        bounds,
        reach: text_reach(
            layout.implicit_size(node),
            bounds,
            size,
            &style,
            &field_style,
        ),
        transform,
        clip,
        text: scene.string_value(node, "text")?.to_owned(),
        family: scene.string_value(node, "font_family")?.to_owned(),
        font_source: scene.string_value(node, "font_source")?.to_owned(),
        size,
        font_weight: scene.number(node, "font_weight")?,
        color: resolved_color(scene, node, inherited)?,
        color_overlay,
        wrap: scene.bool_value(node, "wrap")?,
        max_lines: scene.number(node, "max_lines")?.max(0.0) as usize,
        elide: render_text_elide(scene.string_value(node, "elide")?)?,
        horizontal_alignment: render_text_alignment(scene.directed_alignment(node)?)?,
        vertical_alignment: vertical_alignment(scene.string_value(node, "vertical_alignment")?)?,
        field_style,
        morph_to: scene.string_value(node, "morph_to")?.to_owned(),
        morph_progress: scene.number(node, "morph_progress")?.clamp(0.0, 1.0) as f32,
        style,
        decoration: morf_scene::TextDecoration::parse(scene.current(node, "decoration")?)
            .map_err(RenderError::Scene)?,
        edit: None,
    })
}

/// An `Image` node's picture.
pub(super) fn image_command(
    scene: &Scene,
    node: NodeHandle,
    bounds: Geometry,
    transform: Transform2D,
    clip: Option<Geometry>,
    color_overlay: Color,
) -> Result<DrawCommand, RenderError> {
    Ok(DrawCommand::Texture {
        node,
        bounds,
        transform,
        clip,
        source: scene.string_value(node, "source")?.to_owned(),
        icon_theme: None,
        color_overlay,
        fill_mode: image_fill_mode(scene.string_value(node, "fill_mode")?)?,
        smooth: scene.bool_value(node, "smooth")?,
        distance_field: scene.bool_value(node, "distance_field")?,
        distance_field_spread: scene.number(node, "distance_field_spread")?.max(0.5) as f32,
        distance_field_style: text_field_style(scene, node)?,
        frame: scene.number(node, "frame")?.max(0.0) as u32,
    })
}

/// An `Icon` node's themed picture.
pub(super) fn icon_command(
    scene: &Scene,
    node: NodeHandle,
    bounds: Geometry,
    transform: Transform2D,
    clip: Option<Geometry>,
    color_overlay: Color,
) -> Result<DrawCommand, RenderError> {
    Ok(DrawCommand::Texture {
        node,
        bounds,
        transform,
        clip,
        source: scene.string_value(node, "name")?.to_owned(),
        icon_theme: Some(scene.string_value(node, "theme")?.to_owned()),
        color_overlay,
        fill_mode: image_fill_mode(scene.string_value(node, "fill_mode")?)?,
        smooth: true,
        distance_field: scene.bool_value(node, "distance_field")?,
        distance_field_spread: scene.number(node, "distance_field_spread")?.max(0.5) as f32,
        distance_field_style: text_field_style(scene, node)?,
        frame: 0,
    })
}

/// A `Sdf` node's composition, or nothing when no shape is in it.
pub(super) fn field_command(
    scene: &Scene,
    layout: &Layout,
    node: NodeHandle,
    bounds: Geometry,
    transform: Transform2D,
    clip: Option<Geometry>,
    color_overlay: Color,
) -> Result<Option<DrawCommand>, RenderError> {
    let mut layers = Vec::new();
    let defaults = FieldDefaults::of(scene, node, transform, color_overlay)?;
    field_layers(scene, layout, node, defaults, &mut layers)?;
    // A composition with nothing in it has no zero crossing and would
    // paint the whole rectangle, so it draws nothing at all.
    if layers.is_empty() {
        return Ok(None);
    }
    let edge = EdgeMode::parse(
        scene.string_value(node, "edge")?,
        scene.number(node, "edge_grid")? as f32,
    )
    .unwrap_or_default();
    crate::field::snap_layers(&mut layers, edge, [bounds.x, bounds.y]);
    Ok(Some(DrawCommand::Field {
        node,
        bounds,
        transform,
        clip,
        fill_color: apply_overlay(scene.color_value(node, "fill_color")?, color_overlay),
        stroke_color: apply_overlay(scene.color_value(node, "stroke_color")?, color_overlay),
        stroke_width: scene.number(node, "stroke_width")?.max(0.0),
        stroke_alignment: stroke_alignment(scene.string_value(node, "stroke_alignment")?)?,
        softness: scene.number(node, "softness")?.max(0.0),
        edge,
        gradient: scene_gradient(scene, node)?,
        color_overlay,
        shadow_color: scene.color_value(node, "shadow_color")?,
        shadow_blur: scene.number(node, "shadow_blur")?.max(0.0),
        shadow_spread: scene.number(node, "shadow_spread")?,
        shadow_offset_x: scene.number(node, "shadow_offset_x")?,
        shadow_offset_y: scene.number(node, "shadow_offset_y")?,
        shadow_inner: scene.bool_value(node, "shadow_inner")?,
        // An effect shader belongs to the layer that composites
        // this node, not to the node's own fill: leaving it here
        // too would have the field pass look for a program that
        // was registered against the composite pass.
        shader: shader_binding(scene, node)?.filter(|shader| !shader.samples_behind),
        layers,
        look: crate::paint_fields::field_look(scene, node, color_overlay)?,
    }))
}

/// Folds `opacity` into a single non-overlapping leaf command, returning false if a layer is required.
pub(super) fn try_apply_leaf_opacity(command: &mut DrawCommand, opacity: f32) -> bool {
    match command {
        DrawCommand::Quad {
            color,
            gradient,
            border_width,
            border_color,
            blur,
            shadow_color,
            shader,
            ..
        } => {
            if gradient.is_some() || shader.is_some() || *blur > 0.0 || shadow_color.alpha > 0.0 {
                return false;
            }
            let has_fill = color.alpha > 0.0;
            let has_border = *border_width > 0.0 && border_color.alpha > 0.0;
            if has_fill && has_border {
                return false;
            }
            color.alpha *= opacity;
            border_color.alpha *= opacity;
            true
        }
        DrawCommand::Text {
            color,
            field_style,
            style,
            decoration,
            edit,
            ..
        } => {
            if decoration.is_some()
                || edit.is_some()
                || style.rich.is_some()
                || (field_style.outline_width > 0.0 && field_style.outline_color.alpha > 0.0)
            {
                return false;
            }
            color.alpha *= opacity;
            true
        }
        DrawCommand::Path { paint, .. } => {
            let has_fill = paint.fill_color.alpha > 0.0;
            let has_stroke = paint.stroke_width > 0.0 && paint.stroke_color.alpha > 0.0;
            if has_fill && has_stroke {
                return false;
            }
            paint.fill_color.alpha *= opacity;
            paint.stroke_color.alpha *= opacity;
            true
        }
        _ => false,
    }
}
