//! Subtree paint-cache reuse across unchanged and scroll-shifted frames.

use morf_layout::{Geometry, Layout, Transform2D};
use morf_scene::{Color, FastMap, NodeHandle, Scene};

use super::shift::{
    TrackedTarget, append_remapped_layers, copy_shifted, is_pure_translation,
    layers_self_contained, push_unique_dep, tracked_matches, tracked_state,
};
use super::{PaintContext, paint_node};
use crate::Overlay;
use crate::commands::DrawList;
use crate::sdf::RenderError;

/// Where a node's parent starts, in the list being made and in the last one.
#[derive(Clone, Copy, Debug, Default)]
pub(crate) struct SpanBase {
    commands: usize,
    layers: usize,
    previous: Option<(usize, usize, u64)>,
}

/// Everything a subtree's commands take from above it.
#[derive(Clone, Copy, Debug, PartialEq)]
struct Surroundings {
    transform: Transform2D,
    clip: Option<Geometry>,
    overlay: Color,
    layered: bool,
    in_field: bool,
    color: Option<Color>,
    rtl: bool,
}

impl Surroundings {
    fn of(context: &PaintContext) -> Self {
        Self {
            transform: context.transform,
            clip: context.clip,
            overlay: context.overlay,
            layered: context.layer.is_some(),
            in_field: context.in_field,
            color: context.color,
            rtl: context.rtl,
        }
    }
}

/// One node's commands and layers in the list its span was written for.
#[derive(Clone, Debug)]
struct Span {
    stamped: u64,
    built: u64,
    commands: (usize, usize),
    layers: (usize, usize),
    revision: u64,
    geometry: Option<Geometry>,
    around: Surroundings,
    tracked: Option<Vec<TrackedTarget>>,
    clipped_x: bool,
    clipped_y: bool,
    non_linear_transform: bool,
}

/// Commands `to..to + len` of a list, copied unchanged from `from..from + len`
/// of the list made before it.
#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub struct CopiedRun {
    /// First command in the list made.
    pub to: usize,
    /// First command in the list copied from.
    pub from: usize,
    /// How many.
    pub len: usize,
}

/// Which commands of a list are the last list's, unchanged, for whatever
/// kept work of its own a backend made from that list.
#[derive(Clone, Copy, Debug, Default)]
pub struct Copies<'a> {
    /// The list made, by the frame it was made in.
    pub frame: Option<u64>,
    /// The list copied from, by the frame it was made in.
    pub from: Option<u64>,
    /// In the order of `to`, none overlapping.
    pub runs: &'a [CopiedRun],
}

/// Walks a list's copied runs in command order.
#[derive(Clone, Copy, Debug)]
pub struct RunCursor<'a> {
    runs: &'a [CopiedRun],
    run: usize,
}

impl<'a> RunCursor<'a> {
    pub fn new(runs: &'a [CopiedRun]) -> Self {
        Self { runs, run: 0 }
    }

    /// The command of the last list that command `index` was copied from,
    /// if it was; asked in ascending order.
    pub fn source(&mut self, index: usize) -> Option<usize> {
        while self
            .runs
            .get(self.run)
            .is_some_and(|run| run.to + run.len <= index)
        {
            self.run += 1;
        }
        let run = self.runs.get(self.run).filter(|run| run.to <= index)?;
        Some(run.from + index - run.to)
    }
}

/// Appends one copied item to runs of items, joining it to the last run
/// where it follows on in both lists.
pub fn extend_runs(runs: &mut Vec<CopiedRun>, to: usize, from: usize, len: usize) {
    if len == 0 {
        return;
    }
    if let Some(last) = runs.last_mut()
        && last.to + last.len == to
        && last.from + last.len == from
    {
        last.len += len;
    } else {
        runs.push(CopiedRun { to, from, len });
    }
}

/// What a surface remembers of its last draw list, to copy from it.
#[derive(Debug, Default)]
pub struct PaintCache {
    spans: FastMap<NodeHandle, Span>,
    previous: Option<u64>,
    frame: u64,
    runs: Vec<CopiedRun>,
    from: Option<u64>,
}

impl PaintCache {
    /// The list just made is the one kept for the next frame to copy from.
    pub(crate) fn kept(&mut self) {
        self.previous = Some(self.frame);
    }

    /// Nothing kept can be copied from.
    pub(crate) fn forget(&mut self) {
        self.spans.clear();
        self.previous = None;
        self.runs.clear();
        self.from = None;
    }

    /// What the list made last copied from the one before it.
    pub(crate) fn copies(&self) -> Copies<'_> {
        Copies {
            frame: Some(self.frame),
            from: self.from,
            runs: if self.from.is_some() { &self.runs } else { &[] },
        }
    }
}

/// One rebuild's view of the cache and the list it may copy from.
pub(crate) struct Reuse<'a> {
    cache: &'a mut PaintCache,
    previous: &'a DrawList,
    revision: u64,
    tracked: Vec<TrackedTarget>,
    clipped_x: bool,
    clipped_y: bool,
    non_linear_transform: bool,
}

impl Reuse<'_> {
    pub(crate) fn note_transform(&mut self, transform: Transform2D) {
        if !is_pure_translation(transform) {
            self.non_linear_transform = true;
        }
    }

    pub(crate) fn note_clip_against(&mut self, raw: Geometry, enclosing: Geometry) {
        if raw.x <= enclosing.x || raw.x + raw.width >= enclosing.x + enclosing.width {
            self.clipped_x = true;
        }
        if raw.y <= enclosing.y || raw.y + raw.height >= enclosing.y + enclosing.height {
            self.clipped_y = true;
        }
    }

    pub(crate) fn note_culled(&mut self) {
        self.clipped_x = true;
        self.clipped_y = true;
    }
}

impl DrawList {
    /// Refills this list from the scene, copying unchanged and shift-reusable subtrees from `previous`.
    pub(crate) fn rebuild_from(
        &mut self,
        scene: &Scene,
        layout: &Layout,
        overlays: &[Overlay<'_>],
        previous: &DrawList,
        cache: &mut PaintCache,
    ) -> Result<(), RenderError> {
        cache.frame += 1;
        cache.runs.clear();
        cache.from = cache.previous;
        if cache.spans.len() > 2 * scene.node_count() + 1024 {
            cache.spans.retain(|node, _| scene.contains(*node));
        }
        let base = SpanBase {
            commands: 0,
            layers: 0,
            previous: cache.previous.map(|frame| (0, 0, frame)),
        };
        let mut reuse = Reuse {
            cache,
            previous,
            revision: scene.paint_revision(),
            tracked: Vec::new(),
            clipped_x: false,
            clipped_y: false,
            non_linear_transform: false,
        };
        let built = self.rebuild_with(scene, layout, overlays, base, Some(&mut reuse));
        if built.is_err() {
            reuse.cache.forget();
        }
        built
    }
}

/// Paints `node`, or copies its cached span when unchanged or shifted by `(dx, dy)`.
pub(crate) fn append_node(
    scene: &Scene,
    layout: &Layout,
    node: NodeHandle,
    inherited: PaintContext,
    list: &mut DrawList,
    reuse: Option<&mut Reuse<'_>>,
) -> Result<(), RenderError> {
    let Some(reuse) = reuse else {
        return paint_node(scene, layout, node, inherited, list, None);
    };
    let base = inherited.span;
    let start = (list.commands.len(), list.layers.len());
    let around = Surroundings::of(&inherited);
    let frame = reuse.cache.frame;
    let geometry = layout.geometry(node);

    let mut previous_base = None;
    let mut hit_update: Option<(u64, bool, bool)> = None;
    let outer_tracked_len = reuse.tracked.len();
    if let (Some((base_cmds, base_layers, built)), Some(span)) =
        (base.previous, reuse.cache.spans.get(&node))
        && span.stamped == built
    {
        let at = (base_cmds + span.commands.0, base_layers + span.layers.0);
        previous_base = Some((at.0, at.1, span.built));
        let clean = span.around == around && scene.paint_stamp(node)? <= span.revision;
        if clean
            && span.geometry == geometry
            && span
                .tracked
                .as_deref()
                .is_none_or(|deps| tracked_matches(scene, layout, deps))
            && copy_exact(
                reuse.previous,
                &mut reuse.cache.runs,
                list,
                at,
                span,
                inherited.layer,
            )
        {
            if let Some(deps) = &span.tracked {
                for &dep in deps {
                    push_unique_dep(&mut reuse.tracked, outer_tracked_len, dep);
                }
            }
            reuse.clipped_x |= span.clipped_x;
            reuse.clipped_y |= span.clipped_y;
            reuse.non_linear_transform |= span.non_linear_transform;
            hit_update = Some((span.built, span.clipped_x, span.clipped_y));
        } else if clean
            && span.tracked.is_none()
            && !span.non_linear_transform
            && let (Some(prev), Some(curr)) = (span.geometry, geometry)
            && prev.width == curr.width
            && prev.height == curr.height
            && is_pure_translation(around.transform)
        {
            let dx = curr.x - prev.x;
            let dy = curr.y - prev.y;
            if dx.is_finite()
                && dy.is_finite()
                && (dx == 0.0 || !span.clipped_x)
                && (dy == 0.0 || !span.clipped_y)
                && let Some((tx, ty)) = copy_shifted(
                    reuse.previous,
                    list,
                    at,
                    (span.commands.1, span.layers.1),
                    inherited.layer,
                    around.clip,
                    dx,
                    dy,
                )
            {
                let cx = span.clipped_x || tx;
                let cy = span.clipped_y || ty;
                reuse.clipped_x |= cx;
                reuse.clipped_y |= cy;
                hit_update = Some((frame, cx, cy));
            }
        }
    }
    if let Some((built, clipped_x, clipped_y)) = hit_update {
        if let Some(span) = reuse.cache.spans.get_mut(&node) {
            span.stamped = frame;
            span.built = built;
            span.commands = (start.0 - base.commands, span.commands.1);
            span.layers = (start.1 - base.layers, span.layers.1);
            span.geometry = geometry;
            span.clipped_x = clipped_x;
            span.clipped_y = clipped_y;
        }
        return Ok(());
    }

    let rtl = match scene.string_value(node, "layout_direction") {
        Ok("rtl") => true,
        Ok("ltr") => false,
        _ => inherited.rtl,
    };
    let own = PaintContext {
        span: SpanBase {
            commands: start.0,
            layers: start.1,
            previous: previous_base,
        },
        rtl,
        ..inherited
    };
    let outer_clipped_x = std::mem::take(&mut reuse.clipped_x);
    let outer_clipped_y = std::mem::take(&mut reuse.clipped_y);
    let outer_non_linear = std::mem::take(&mut reuse.non_linear_transform);
    paint_node(scene, layout, node, own, list, Some(&mut *reuse))?;
    if let Some(target) = scene.track(node) {
        let dep = tracked_state(scene, layout, target);
        push_unique_dep(&mut reuse.tracked, outer_tracked_len, dep);
    }
    let tracked = if reuse.tracked.len() > outer_tracked_len {
        let mut unique = Vec::with_capacity(reuse.tracked.len() - outer_tracked_len);
        for &dep in &reuse.tracked[outer_tracked_len..] {
            if !unique
                .iter()
                .any(|existing: &TrackedTarget| existing.target == dep.target)
            {
                unique.push(dep);
            }
        }
        reuse.tracked.truncate(outer_tracked_len);
        reuse.tracked.extend_from_slice(&unique);
        Some(unique)
    } else {
        None
    };
    let clipped_x = reuse.clipped_x;
    let clipped_y = reuse.clipped_y;
    let non_linear_transform = reuse.non_linear_transform;
    reuse.clipped_x = outer_clipped_x || clipped_x;
    reuse.clipped_y = outer_clipped_y || clipped_y;
    reuse.non_linear_transform = outer_non_linear || non_linear_transform;
    reuse.cache.spans.insert(
        node,
        Span {
            stamped: frame,
            built: frame,
            commands: (start.0 - base.commands, list.commands.len() - start.0),
            layers: (start.1 - base.layers, list.layers.len() - start.1),
            revision: reuse.revision,
            geometry,
            around,
            tracked,
            clipped_x,
            clipped_y,
            non_linear_transform,
        },
    );
    Ok(())
}

fn copy_exact(
    previous: &DrawList,
    runs: &mut Vec<CopiedRun>,
    list: &mut DrawList,
    (commands, layers): (usize, usize),
    span: &Span,
    layer: Option<usize>,
) -> bool {
    let command_range = commands..commands + span.commands.1;
    let layer_range = layers..layers + span.layers.1;
    let (Some(source_commands), Some(source_layers)) = (
        previous.commands.get(command_range.clone()),
        previous.layers.get(layer_range.clone()),
    ) else {
        return false;
    };
    if !layers_self_contained(source_layers, &command_range, &layer_range) {
        return false;
    }
    let (to_command, to_layer) = (list.commands.len(), list.layers.len());
    list.commands.extend_from_slice(source_commands);
    append_remapped_layers(
        source_layers,
        &layer_range,
        (commands, to_command),
        (layers, to_layer),
        layer,
        &mut list.layers,
        None,
    );
    extend_runs(runs, to_command, commands, span.commands.1);
    true
}
