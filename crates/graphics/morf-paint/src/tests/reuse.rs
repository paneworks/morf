//! A draw list that copies unchanged subtrees from the last frame against
//! one built afresh, on random scenes under random changes: the two must be
//! the same, command for command and layer for layer, every frame.

use morf_layout::{Geometry, Layout, Size};
use morf_scene::Scene;

use crate::DrawList;
use crate::damage::{DamageTracker, RenderEngine};
use crate::test_support::reuse::{Rng, make, mutate};
use crate::test_support::{NoText, RecordingBackend};

#[test]
fn a_kept_draw_list_matches_one_built_afresh() {
    let size = Size {
        width: 200.0,
        height: 160.0,
    };
    for seed in 1..=150u64 {
        let mut rng = Rng(seed.wrapping_mul(0x9E37_79B9_7F4A_7C15) | 1);
        let mut scene = Scene::new();
        let root = make(&mut scene, &mut rng, 4);
        let mut engine = RenderEngine::new(RecordingBackend::default());
        for step in 0..40 {
            if step > 0 {
                for _ in 0..1 + rng.below(3) {
                    mutate(&mut scene, &mut rng, root);
                }
            }
            if rng.chance(3) {
                engine.forget();
            }
            let Ok(layout) = Layout::compute(&scene, root, size, &mut NoText) else {
                continue;
            };
            let fresh = DrawList::from_scene(&scene, &layout);
            let kept = engine.render(&scene, &layout, 120, |_| {});
            match (fresh, kept) {
                (Ok(fresh), Ok(_)) => assert!(
                    *engine.last_list() == fresh,
                    "seed {seed}, step {step}: the kept list differs from a fresh one"
                ),
                (Err(_), Err(_)) => {}
                (fresh, kept) => panic!(
                    "seed {seed}, step {step}: fresh {:?}, kept {:?}",
                    fresh.err(),
                    kept.err()
                ),
            }
        }
    }
}

fn sorted(mut changed: Vec<(Geometry, usize)>) -> Vec<[u64; 5]> {
    let mut out: Vec<[u64; 5]> = changed
        .drain(..)
        .map(|(bounds, order)| {
            [
                bounds.x.to_bits(),
                bounds.y.to_bits(),
                bounds.width.to_bits(),
                bounds.height.to_bits(),
                order as u64,
            ]
        })
        .collect();
    out.sort_unstable();
    out
}

#[test]
fn copied_runs_hold_what_they_copied_and_damage_as_a_whole_diff() {
    let size = Size {
        width: 200.0,
        height: 160.0,
    };
    let mut compared = 0;
    for seed in 1..=150u64 {
        let mut rng = Rng(seed.wrapping_mul(0x9E37_79B9_7F4A_7C15) | 1);
        let mut scene = Scene::new();
        let root = make(&mut scene, &mut rng, 4);
        let mut engine = RenderEngine::new(RecordingBackend::default());
        let mut tracker = DamageTracker::default();
        for step in 0..40 {
            if step > 0 {
                for _ in 0..1 + rng.below(3) {
                    mutate(&mut scene, &mut rng, root);
                }
            }
            if rng.chance(3) {
                engine.forget();
                tracker.forget();
            }
            let Ok(layout) = Layout::compute(&scene, root, size, &mut NoText) else {
                continue;
            };
            let before = engine.last_list().clone();
            if engine.render(&scene, &layout, 120, |_| {}).is_err() {
                continue;
            }
            let mut list = engine.last_list().clone();
            let runs = engine.copies().runs.to_vec();
            for run in &runs {
                assert!(
                    list.commands[run.to..run.to + run.len]
                        == before.commands[run.from..run.from + run.len],
                    "seed {seed}, step {step}: {run:?} is not what it copied"
                );
            }
            let (fast, full) = tracker.both_changes(&list, &runs);
            if let Some((keys, changed)) = fast {
                compared += 1;
                assert_eq!(keys, full.0, "seed {seed}, step {step}: keys");
                assert_eq!(
                    sorted(changed),
                    sorted(full.1),
                    "seed {seed}, step {step}: damage"
                );
            }
            tracker.diff_copied(&list, &runs, 120);
            tracker.retain(&mut list);
        }
    }
    assert!(
        compared > 1000,
        "only {compared} frames diffed between runs"
    );
}

#[test]
fn an_unchanged_frame_copies_every_command() {
    let mut rng = Rng(7);
    let mut scene = Scene::new();
    let root = make(&mut scene, &mut rng, 4);
    let size = Size {
        width: 200.0,
        height: 160.0,
    };
    let layout = Layout::compute(&scene, root, size, &mut NoText).unwrap();
    let mut engine = RenderEngine::new(RecordingBackend::default());
    engine.render(&scene, &layout, 120, |_| {}).unwrap();
    let first = engine.last_list().clone();
    let damage = engine.render(&scene, &layout, 120, |_| {}).unwrap();
    assert!(damage.is_empty());
    assert!(*engine.last_list() == first);
}

#[test]
fn zero_opacity_leaf_opacity_and_unclipped_rotation_avoid_layers() {
    let mut scene = Scene::new();
    let root = scene.create(morf_scene::Element::Item);
    let invisible = scene.create(morf_scene::Element::Rect);
    let leaf = scene.create(morf_scene::Element::Rect);
    let bordered = scene.create(morf_scene::Element::Rect);
    let rotated = scene.create(morf_scene::Element::Rect);
    for node in [root, invisible, leaf, bordered, rotated] {
        scene.assign(node, "width", 40.0).unwrap();
        scene.assign(node, "height", 20.0).unwrap();
    }
    scene.assign(invisible, "opacity", 0.0).unwrap();
    scene.assign(leaf, "color", "#ff0000ff").unwrap();
    scene.assign(leaf, "opacity", 0.5).unwrap();
    scene.assign(bordered, "color", "#ff0000ff").unwrap();
    scene.assign(bordered, "border_width", 2.0).unwrap();
    scene.assign(bordered, "border_color", "#00ff00ff").unwrap();
    scene.assign(bordered, "opacity", 0.5).unwrap();
    scene.assign(rotated, "rotation", 30.0).unwrap();
    for node in [invisible, leaf, bordered, rotated] {
        scene.reparent(node, Some(root)).unwrap();
    }
    let layout = Layout::compute(
        &scene,
        root,
        Size {
            width: 100.0,
            height: 100.0,
        },
        &mut NoText,
    )
    .unwrap();
    let list = DrawList::from_scene(&scene, &layout).unwrap();
    assert!(!list.commands.iter().any(|c| c.node() == invisible));
    assert_eq!(list.layers.len(), 1);
    assert_eq!(list.layers[0].node, bordered);
    let crate::DrawCommand::Quad { color, .. } = list
        .commands
        .iter()
        .find(|c| c.node() == leaf)
        .expect("leaf rect emitted")
    else {
        panic!("expected quad");
    };
    assert!((color.alpha - 0.5).abs() < 1e-6);
}

#[test]
fn resize_preserves_paint_cache_while_damaging_full_surface() {
    let mut scene = Scene::new();
    let root = scene.create(morf_scene::Element::Item);
    let fixed = scene.create(morf_scene::Element::Rect);
    scene.assign(fixed, "width", 30.0).unwrap();
    scene.assign(fixed, "height", 20.0).unwrap();
    scene.assign(fixed, "color", "#ffffff").unwrap();
    scene.reparent(fixed, Some(root)).unwrap();
    let mut engine = RenderEngine::new(RecordingBackend::default());
    let l1 = Layout::compute(
        &scene,
        root,
        Size {
            width: 100.0,
            height: 100.0,
        },
        &mut NoText,
    )
    .unwrap();
    engine.render(&scene, &l1, 120, |_| {}).unwrap();
    engine.resize(200, 150);
    let l2 = Layout::compute(
        &scene,
        root,
        Size {
            width: 200.0,
            height: 150.0,
        },
        &mut NoText,
    )
    .unwrap();
    let damage = engine.render(&scene, &l2, 120, |_| {}).unwrap();
    assert!(!damage.is_empty());
    assert!(!engine.copies().runs.is_empty());
}

#[test]
fn rounded_clip_elides_when_contained_and_preserves_when_corner_overflows() {
    let viewport = Size {
        width: 100.0,
        height: 60.0,
    };

    // Childless rounded clip emits no offscreen layer.
    let mut scene = Scene::new();
    let card = scene.create(morf_scene::Element::Rect);
    scene.assign(card, "width", 100.0).unwrap();
    scene.assign(card, "height", 60.0).unwrap();
    scene.assign(card, "radius", 12.0).unwrap();
    scene.assign(card, "clip", true).unwrap();
    scene.assign(card, "color", "#223344ff").unwrap();
    let layout = Layout::compute(&scene, card, viewport, &mut NoText).unwrap();
    assert!(
        DrawList::from_scene(&scene, &layout)
            .unwrap()
            .layers
            .is_empty()
    );

    // Contained child and identical-radii border overlay both allow elision.
    let inner = scene.create(morf_scene::Element::Rect);
    scene.assign(inner, "x", 12.0).unwrap();
    scene.assign(inner, "y", 12.0).unwrap();
    scene.assign(inner, "width", 76.0).unwrap();
    scene.assign(inner, "height", 36.0).unwrap();
    scene.assign(inner, "color", "#ffffff").unwrap();
    scene.reparent(inner, Some(card)).unwrap();
    let overlay = scene.create(morf_scene::Element::Rect);
    scene.assign(overlay, "width", 100.0).unwrap();
    scene.assign(overlay, "height", 60.0).unwrap();
    scene.assign(overlay, "radius", 12.0).unwrap();
    scene.assign(overlay, "color", "#00000000").unwrap();
    scene.assign(overlay, "border_width", 1.0).unwrap();
    scene.assign(overlay, "border_color", "#ffffff80").unwrap();
    scene.reparent(overlay, Some(card)).unwrap();
    let layout = Layout::compute(&scene, card, viewport, &mut NoText).unwrap();
    assert!(
        DrawList::from_scene(&scene, &layout)
            .unwrap()
            .layers
            .is_empty()
    );

    // A child overlapping a rounded corner preserves the offscreen mask layer.
    let corner_child = scene.create(morf_scene::Element::Rect);
    scene.assign(corner_child, "x", 0.0).unwrap();
    scene.assign(corner_child, "y", 0.0).unwrap();
    scene.assign(corner_child, "width", 24.0).unwrap();
    scene.assign(corner_child, "height", 24.0).unwrap();
    scene.assign(corner_child, "color", "#ff0000ff").unwrap();
    scene.reparent(corner_child, Some(card)).unwrap();
    let layout = Layout::compute(&scene, card, viewport, &mut NoText).unwrap();
    let list = DrawList::from_scene(&scene, &layout).unwrap();
    assert_eq!(list.layers.len(), 1);
    assert_eq!(list.layers[0].node, card);
    assert_eq!(list.layers[0].mask.unwrap().radii, [12.0; 4]);
}

#[test]
fn layer_bounds_clamp_to_enclosing_clip() {
    let mut scene = Scene::new();
    let root = scene.create(morf_scene::Element::Item);
    let viewport = scene.create(morf_scene::Element::Item);
    let panel = scene.create(morf_scene::Element::Rect);
    let child = scene.create(morf_scene::Element::Rect);
    scene.assign(viewport, "width", 100.0).unwrap();
    scene.assign(viewport, "height", 50.0).unwrap();
    scene.assign(viewport, "clip", true).unwrap();
    scene.assign(panel, "y", 30.0).unwrap();
    scene.assign(panel, "width", 100.0).unwrap();
    scene.assign(panel, "height", 60.0).unwrap();
    scene.assign(panel, "opacity", 0.5).unwrap();
    scene.assign(panel, "blur", 10.0).unwrap();
    scene.assign(panel, "color", "#334455ff").unwrap();
    scene.assign(child, "width", 100.0).unwrap();
    scene.assign(child, "height", 60.0).unwrap();
    scene.assign(child, "color", "#ffffff").unwrap();
    scene.reparent(viewport, Some(root)).unwrap();
    scene.reparent(panel, Some(viewport)).unwrap();
    scene.reparent(child, Some(panel)).unwrap();
    let layout = Layout::compute(
        &scene,
        root,
        Size {
            width: 200.0,
            height: 200.0,
        },
        &mut NoText,
    )
    .unwrap();
    let list = DrawList::from_scene(&scene, &layout).unwrap();
    assert_eq!(list.layers.len(), 1);
    let bounds = list.layers[0].bounds;
    assert!(bounds.x >= 0.0);
    assert!(bounds.y >= 0.0);
    assert!(bounds.x + bounds.width <= 100.0);
    assert!(bounds.y + bounds.height <= 50.0);
}

#[test]
fn tracked_sdf_caches_when_target_is_still_and_invalidates_when_target_moves() {
    let mut scene = Scene::new();
    let root = scene.create(morf_scene::Element::Item);
    let field = scene.create(morf_scene::Element::Sdf);
    let shape = scene.create(morf_scene::Element::SdfShape);
    let wrapper = scene.create(morf_scene::Element::Item);
    let target = scene.create(morf_scene::Element::Rect);
    let sibling = scene.create(morf_scene::Element::Rect);
    for (node, w, h) in [
        (field, 200.0, 100.0),
        (wrapper, 200.0, 100.0),
        (target, 40.0, 20.0),
        (sibling, 20.0, 20.0),
    ] {
        scene.assign(node, "width", w).unwrap();
        scene.assign(node, "height", h).unwrap();
    }
    scene.assign(target, "x", 10.0).unwrap();
    scene.assign(target, "y", 10.0).unwrap();
    scene.assign(sibling, "x", 120.0).unwrap();
    scene.assign(sibling, "color", "#112233ff").unwrap();
    scene.reparent(field, Some(root)).unwrap();
    scene.reparent(shape, Some(field)).unwrap();
    scene.reparent(wrapper, Some(root)).unwrap();
    scene.reparent(target, Some(wrapper)).unwrap();
    scene.reparent(sibling, Some(root)).unwrap();
    scene.set_track(shape, Some(target)).unwrap();

    let size = Size {
        width: 200.0,
        height: 100.0,
    };
    let mut engine = RenderEngine::new(RecordingBackend::default());
    let layout = Layout::compute(&scene, root, size, &mut NoText).unwrap();
    engine.render(&scene, &layout, 120, |_| {}).unwrap();

    // Unrelated sibling repaint still reuses the tracked Sdf command.
    scene.assign(sibling, "color", "#445566ff").unwrap();
    engine.render(&scene, &layout, 120, |_| {}).unwrap();
    let field_index = engine
        .last_list()
        .commands
        .iter()
        .position(|cmd| cmd.node() == field)
        .unwrap();
    assert!(
        engine
            .copies()
            .runs
            .iter()
            .any(|run| run.to <= field_index && field_index < run.to + run.len)
    );
    assert_eq!(
        *engine.last_list(),
        DrawList::from_scene(&scene, &layout).unwrap()
    );

    // Moving an ancestor of the tracked target invalidates the tracked Sdf.
    scene.assign(wrapper, "translate_x", 25.0).unwrap();
    engine.render(&scene, &layout, 120, |_| {}).unwrap();
    assert_eq!(
        *engine.last_list(),
        DrawList::from_scene(&scene, &layout).unwrap()
    );

    // Moving target layout geometry invalidates the tracked Sdf.
    scene.assign(target, "y", 35.0).unwrap();
    let layout2 = Layout::compute(&scene, root, size, &mut NoText).unwrap();
    engine.render(&scene, &layout2, 120, |_| {}).unwrap();
    assert_eq!(
        *engine.last_list(),
        DrawList::from_scene(&scene, &layout2).unwrap()
    );
}

#[test]
fn flickable_scroll_shift_reuse_matches_fresh_draw_list() {
    let mut scene = Scene::new();
    let flick = scene.create(morf_scene::Element::Flickable);
    let col = scene.create(morf_scene::Element::Column);
    scene.assign(flick, "width", 200.0).unwrap();
    scene.assign(flick, "height", 120.0).unwrap();
    scene.assign(flick, "clip", true).unwrap();
    scene.assign(col, "gap", 4.0).unwrap();
    scene.reparent(col, Some(flick)).unwrap();
    for i in 0..10 {
        let card = scene.create(morf_scene::Element::Rect);
        scene.assign(card, "width", 180.0).unwrap();
        scene.assign(card, "height", 28.0).unwrap();
        scene.assign(card, "clip", i % 2 == 0).unwrap();
        scene.assign(card, "color", "#334455ff").unwrap();
        let label = scene.create(morf_scene::Element::Rect);
        scene.assign(label, "x", 8.0).unwrap();
        scene.assign(label, "y", 6.0).unwrap();
        scene.assign(label, "width", 120.0).unwrap();
        scene.assign(label, "height", 14.0).unwrap();
        scene.assign(label, "color", "#ffffff").unwrap();
        scene.reparent(label, Some(card)).unwrap();
        scene.reparent(card, Some(col)).unwrap();
    }
    let size = Size {
        width: 200.0,
        height: 120.0,
    };
    let mut engine = RenderEngine::new(RecordingBackend::default());
    for scroll in [0.0, 12.0, 28.0, 64.0, 110.0, 180.0, 40.0, 0.0] {
        scene.assign(flick, "content_y", scroll).unwrap();
        let layout = Layout::compute(&scene, flick, size, &mut NoText).unwrap();
        let fresh = DrawList::from_scene(&scene, &layout).unwrap();
        engine.render(&scene, &layout, 120, |_| {}).unwrap();
        assert_eq!(*engine.last_list(), fresh, "scroll={scroll}");
    }
}
