//! Fitted outlines: kept per size and cut, packed as the shader reads them,
//! and measured on the CPU as the shader measures them.

use std::sync::Arc;

use morf_value::region::{Corner, Corners, Shape};

use super::outline_boxes::glyph_layer_for;
use crate::commands::{GlyphRun, SdfLayer};
use crate::field::fitted::{fitted_outline, fitted_params};
use crate::field::{composable, composed_distance, fitted_twin, is_fitted};

const DRAWING: &str = "<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 16 16'>\
    <path fill-rule='evenodd' d='M1 1H15V15H1ZM4 4V12H12V4Z'/>\
    <path d='M6 10L8 6L10 10Z'/></svg>";

fn drawing(radius: f32) -> SdfLayer {
    let mut layer = glyph_layer_for('a');
    layer.glyph = None;
    layer.svg_source = Some(DRAWING.into());
    layer.fit_canvas = true;
    layer.corners = Corners::all(Corner::Chamfer);
    layer.radii = [radius; 4];
    layer
}

fn run(text: &str) -> SdfLayer {
    let mut layer = glyph_layer_for('a');
    layer.glyph = None;
    layer.run = Some(Box::new(GlyphRun {
        text: text.into(),
        family: "sans-serif".into(),
        axes: Vec::new(),
    }));
    layer
}

/// `sd_fitted` read straight off the packing, skips and all.
fn read_packed(outlines: &[[f32; 2]], first: usize, loops: usize, point: (f32, f32)) -> f32 {
    let entry = |index: usize, part: usize| outlines[first + index * 4 + part];
    let away = |low: [f32; 2], high: [f32; 2]| {
        let x = (low[0] - point.0).max(point.0 - high[0]).max(0.0);
        let y = (low[1] - point.1).max(point.1 - high[1]).max(0.0);
        x.hypot(y)
    };
    let walk = |index: usize| {
        let (head, role) = (entry(index, 0), entry(index, 1));
        let points: Vec<(f32, f32)> = (0..head[1] as usize)
            .map(|step| {
                let point = outlines[first + head[0] as usize + step];
                (point[0], point[1])
            })
            .collect();
        assert!(
            role[0] as usize > head[0] as usize,
            "boxes follow the points"
        );
        let mut single = morf_vector::fit::Fitted::default();
        single.loops.push(morf_vector::fit::FittedLoop {
            points,
            holes: Some(0),
            low: (0.0, 0.0),
            high: (0.0, 0.0),
        });
        single.distance(point)
    };
    let mut result = 1.0e9_f32;
    let mut index = 0;
    while index < loops {
        let holes = (entry(index, 1)[1] - 1.0).max(0.0) as usize;
        let reach = away(entry(index, 2), entry(index, 3));
        if reach > 0.0 && reach >= result {
            index += 1 + holes;
            continue;
        }
        let body = walk(index);
        let mut hollow = 1.0e9_f32;
        for hole in index + 1..=(index + holes).min(loops - 1) {
            let reach = away(entry(hole, 2), entry(hole, 3));
            if reach > 0.0 && body >= -reach {
                continue;
            }
            hollow = hollow.min(walk(hole));
        }
        result = result.min(body.max(-hollow));
        index += 1 + holes;
    }
    result
}

#[test]
fn a_packed_outline_reads_back_as_its_twin_measures_it() {
    let mut text = morf_text::TextSystem::new();
    let mut drawings = morf_vector::svg::SvgOutlines::new();
    for layer in [drawing(0.0), drawing(2.0), run("8@g"), run("il")] {
        let mut outlines = vec![[0.0; 2]; 3];
        let (params, loops) = fitted_params(&layer, 1.5, &mut outlines, &mut text, &mut drawings);
        let twin = fitted_twin(&layer).expect("fitted");
        assert!(loops >= 2.0, "{layer:?} has {loops} loops");
        let mut inside = 0;
        for step_y in 0..60 {
            for step_x in 0..60 {
                let point = (-100.0 + step_x as f32 * 3.4, -100.0 + step_y as f32 * 3.4);
                let packed = read_packed(&outlines, params[0] as usize, loops as usize, point);
                let measured = twin.fitted.distance(point);
                assert!(
                    (packed - measured).abs() < 1e-4,
                    "{point:?}: {packed} against {measured}"
                );
                inside += usize::from(measured < 0.0);
            }
        }
        assert!(inside > 100, "only {inside} points inside");
    }
}

#[test]
fn an_outline_is_fitted_once_per_size_and_cut() {
    let mut text = morf_text::TextSystem::new();
    let mut drawings = morf_vector::svg::SvgOutlines::new();
    let layer = drawing(2.0);
    let once = fitted_outline(&layer, 1.0, &mut text, &mut drawings).expect("fitted");
    let again = fitted_outline(&layer, 1.0, &mut text, &mut drawings).expect("fitted");
    assert!(Arc::ptr_eq(&once, &again));
    let twice = fitted_outline(&layer, 2.0, &mut text, &mut drawings).expect("fitted");
    assert!(!Arc::ptr_eq(&once, &twice));
    assert_eq!(twice.scale, 2.0);
    assert!(Arc::ptr_eq(&fitted_twin(&layer).expect("kept"), &twice));
    let points = |outline: &crate::field::FittedOutline| -> usize {
        outline
            .fitted
            .loops
            .iter()
            .map(|each| each.points.len())
            .sum()
    };
    let round = fitted_outline(&drawing(0.0), 2.0, &mut text, &mut drawings).expect("fitted");
    assert!(points(&twice) > points(&round), "a chamfer adds points");
}

#[test]
fn a_fitted_layer_has_a_twin_once_it_is_fitted() {
    let mut text = morf_text::TextSystem::new();
    let mut drawings = morf_vector::svg::SvgOutlines::new();
    let mut layer = drawing(1.0);
    layer.bounds.width = 80.0;
    layer.bounds.height = 80.0;
    let layers = vec![layer.clone()];
    assert!(is_fitted(&layer));
    assert!(!composable(&layers), "nothing fitted yet");
    fitted_params(&layer, 1.0, &mut Vec::new(), &mut text, &mut drawings);
    assert!(composable(&layers));
    assert!(composed_distance(&layers, [10.0, 40.0]) < 0.0, "the frame");
    assert!(composed_distance(&layers, [25.0, 40.0]) > 0.0, "the hole");
    assert!(
        composed_distance(&layers, [40.0, 45.0]) < 0.0,
        "the triangle"
    );
    let mut walked = layer.clone();
    walked.svg_source_morph_to = Some(DRAWING.into());
    assert!(!is_fitted(&walked));
    assert!(!composable(&[walked]));
    let mut letter = glyph_layer_for('a');
    letter.shape = Shape::Polygon;
    assert!(!is_fitted(&letter));
}
