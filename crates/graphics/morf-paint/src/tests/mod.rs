use std::convert::Infallible;

use morf_layout::{Geometry, Layout, Size, TextAlignment, TextElide, TextMeasurer, Transform2D};
use morf_scene::{Color, Element, NodeHandle, Scene, Value};

use crate::commands::*;
use crate::damage::*;
use crate::effects::*;
use crate::field::*;

#[test]
fn scene_srgb_colors_are_linearized_for_gpu_output() {
    let color = Color::rgba8(0x46, 0x48, 0x58, 0x80);
    let converted = color_array(color);

    assert!((converted[0] - 0.061_246_07).abs() < 1e-7);
    assert!((converted[1] - 0.064_803_27).abs() < 1e-7);
    assert!((converted[2] - 0.097_587_35).abs() < 1e-7);
    assert_eq!(converted[3], color.alpha);
    assert_eq!(srgb_channel_to_linear(0.0), 0.0);
    assert_eq!(srgb_channel_to_linear(1.0), 1.0);
}

#[test]
fn an_hdr_brightness_multiplies_the_light_and_nothing_else() {
    let grey = Color::rgba8(0x80, 0x80, 0x80, 0x40);
    let twice = color_array(brighter(grey, 2.0));
    let once = color_array(grey);
    assert!((twice[0] - 2.0 * once[0]).abs() < 1e-5);
    assert_eq!(twice[3], once[3]);
    let white = color_array(brighter(Color::rgba8(255, 255, 255, 255), 3.0));
    assert!((white[1] - 3.0).abs() < 1e-4);
    assert_eq!(brighter(grey, 0.5), grey);
    assert_eq!(brighter(grey, f64::NAN), grey);
}

/// A 64-square surface with a 32-square bordered ClipRect inside an ancestor
/// moved down by `translate_y = 32` (and scaled by `scale`), holding a green
/// bar that runs past its right edge: the layer a bordered clip composites
/// its contents through must follow the ancestor. Returns the bar.
pub(crate) fn translated_bordered_clip(radius: f64, scale: f64) -> (Scene, Layout, NodeHandle) {
    let mut scene = Scene::new();
    let root = scene.create(Element::Item);
    let moved = scene.create(Element::Item);
    let clip = scene.create(Element::ClipRect);
    let bar = scene.create(Element::Rect);
    for (node, width, height) in [(moved, 32.0, 32.0), (clip, 32.0, 32.0), (bar, 64.0, 10.0)] {
        scene.assign(node, "width", width).unwrap();
        scene.assign(node, "height", height).unwrap();
    }
    scene.assign(moved, "translate_y", 32.0).unwrap();
    scene.assign(moved, "scale", scale).unwrap();
    scene.assign(clip, "color", "#0000ffff").unwrap();
    scene.assign(clip, "radius", radius).unwrap();
    scene.assign(clip, "border_width", 2.0).unwrap();
    scene.assign(clip, "border_color", "#ffffffff").unwrap();
    scene.assign(bar, "x", 4.0).unwrap();
    scene.assign(bar, "y", 4.0).unwrap();
    scene.assign(bar, "color", "#00ff00ff").unwrap();
    scene.reparent(moved, Some(root)).unwrap();
    scene.reparent(clip, Some(moved)).unwrap();
    scene.reparent(bar, Some(clip)).unwrap();
    let layout = Layout::compute(
        &scene,
        root,
        Size {
            width: 64.0,
            height: 64.0,
        },
        &mut NoText,
    )
    .unwrap();
    (scene, layout, bar)
}

pub(crate) struct NoText;

impl TextMeasurer for NoText {
    fn measure(
        &mut self,
        _node: NodeHandle,
        _text: &str,
        _family: &str,
        _size: f64,
        _options: morf_layout::TextOptions,
    ) -> Size {
        Size::default()
    }
}

#[derive(Default)]
pub(crate) struct RecordingBackend {
    frames: usize,
    damage: Vec<DamageRect>,
    size: (u32, u32),
}

impl RenderBackend for RecordingBackend {
    type Error = Infallible;

    fn render(
        &mut self,
        _list: &DrawList,
        damage: &[DamageRect],
        _scale_120: u32,
    ) -> Result<(), Self::Error> {
        self.frames += 1;
        self.damage = damage.to_vec();
        Ok(())
    }

    fn resize(&mut self, width: u32, height: u32) {
        self.size = (width, height);
    }
}

mod backdrop;
mod cull;
mod damage;
mod damage_order;
mod drawers;
mod field_look;
mod field_packing;
mod fields;
mod fitted_outlines;
mod hard_looks;
mod hit_twins;
mod masks;
mod outline_boxes;
mod overlays;
mod paths;
mod reuse;
mod text_input;
mod text_reach;
mod transform_text;
mod tree;
