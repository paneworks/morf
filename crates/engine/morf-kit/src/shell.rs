//! `Shell`: an application window's arrangement -- header bar, sidebar,
//! content, inspector, bottom bar -- and how it adapts as the window
//! narrows.
//!
//! Settings: `breakpoints` (where the layout changes: widths, each a
//! `min-width`, or conditions in Adw's syntax, lib.kit's breakpoint.rs;
//! `{ 600, 900 }` by default; the last that matches applies), `layouts` (their names, one more than the
//! breakpoints: `{ "narrow", "medium", "wide" }`), `collapse_below` (the
//! width under which the sidebar becomes a drawer; the first breakpoint),
//! `inspector_below` (under which the inspector hides; the last),
//! `regions` (the names F6 walks: `{ "sidebar", "content" }`), `width`
//! (the window's, as it is laid out), `sidebar` (whether there is one),
//! `split` (`"drawer"`: collapsed, the sidebar is a drawer;
//! `"navigation"`: it and the content are two pages), `sidebar_width`,
//! `sidebar_width_fraction` with `min_sidebar_width` and
//! `max_sidebar_width`, `pin_sidebar` (it keeps its place across a
//! collapse), `show_sidebar`, `show_content`.
//!
//! State: `width`, `layout`, `collapsed` (the sidebar is a drawer),
//! `sidebar_open` (shown: beside the content, or as an open drawer),
//! `inspector_shown`, `region` (the one F6 last moved to), `bottom_bar`
//! (narrow: the bottom bar stands in for the sidebar), `sidebar_width`,
//! `show_content` (collapsed into pages, the content is the one shown).
//!
//! Events: the base's, `"resize"` (width, height), `"toggle_sidebar"`, `"dismiss"`
//! (an open drawer shuts), `"show_content"` (bool), `"key"` (F9 and Ctrl+B toggle the sidebar; F6
//! and Shift+F6 cycle the regions; Escape shuts an open drawer).
//! Signals: `breakpoint` (layout), `collapsed` (bool), `sidebar_toggled`
//! (open), `show_content` (bool), `region` (name).

use morf_value::{IpcTable, IpcValue};

use crate::bars::Bars;
use crate::breakpoint::{Condition, Feature, Unit, applying, conditions};
use crate::control::ControlState;
use crate::value::{expect_boolean, expect_number, text};
use crate::{Archetype, Effects};

pub(crate) struct Shell {
    pub(crate) base: ControlState,
    breakpoints: Vec<Condition>,
    layouts: Vec<String>,
    collapse_below: Option<f64>,
    inspector_below: Option<f64>,
    regions: Vec<String>,
    region: usize,
    width: f64,
    height: f64,
    has_sidebar: bool,
    /// Wide: whether the sidebar is shown beside the content. Collapsed:
    /// whether the drawer is open.
    shown_wide: bool,
    drawer_open: bool,
    pages: bool,
    sidebar_fixed: f64,
    fraction: Option<f64>,
    min_sidebar: f64,
    max_sidebar: f64,
    pin: bool,
    show_content: bool,
    /// Collapsed or not as set, whatever the width says.
    forced: Option<bool>,
    bars: Bars,
}

impl Shell {
    pub(crate) fn new() -> Self {
        Self {
            base: ControlState::default(),
            breakpoints: vec![
                Condition::Length(Feature::MinWidth, 600.0, Unit::Px),
                Condition::Length(Feature::MinWidth, 900.0, Unit::Px),
            ],
            layouts: vec!["narrow".into(), "medium".into(), "wide".into()],
            collapse_below: None,
            inspector_below: None,
            regions: vec!["sidebar".into(), "content".into()],
            region: 1,
            width: 1200.0,
            height: 800.0,
            has_sidebar: true,
            shown_wide: true,
            drawer_open: false,
            pages: false,
            sidebar_fixed: 280.0,
            fraction: None,
            min_sidebar: 180.0,
            max_sidebar: 280.0,
            pin: false,
            show_content: false,
            forced: None,
            bars: Bars::default(),
        }
    }

    fn sidebar_width(&self) -> f64 {
        match self.fraction {
            Some(f) => {
                (self.width * f).clamp(self.min_sidebar, self.max_sidebar.max(self.min_sidebar))
            }
            None => self.sidebar_fixed,
        }
    }

    /// Collapsed into pages with the content shown: what going back leaves.
    fn on_content_page(&self) -> bool {
        self.pages && self.collapsed() && self.show_content
    }

    fn applies(&self, condition: Option<&Condition>) -> Option<bool> {
        condition.map(|c| c.matches(self.width, self.height, 1.0))
    }

    fn layout(&self) -> String {
        let index = applying(&self.breakpoints, self.width, self.height, 1.0).map_or(0, |i| i + 1);
        self.layouts
            .get(index)
            .cloned()
            .unwrap_or_else(|| format!("layout{index}"))
    }

    fn collapsed(&self) -> bool {
        if let Some(on) = self.forced {
            return self.has_sidebar && on;
        }
        let narrow = match self.collapse_below {
            Some(below) => self.width < below,
            None => self.applies(self.breakpoints.first()) == Some(false),
        };
        self.has_sidebar && narrow
    }

    fn sidebar_open(&self) -> bool {
        self.has_sidebar
            && if self.collapsed() {
                if self.pages {
                    !self.show_content
                } else {
                    self.drawer_open
                }
            } else {
                self.shown_wide
            }
    }

    fn inspector_shown(&self) -> bool {
        match self.inspector_below {
            Some(below) => self.width >= below,
            None => self.applies(self.breakpoints.last()).unwrap_or(true),
        }
    }

    fn fields(&self) -> Vec<(String, IpcValue)> {
        let mut fields = vec![
            ("width".into(), self.width.into()),
            ("layout".into(), self.layout().into()),
            ("collapsed".into(), self.collapsed().into()),
            ("sidebar_open".into(), self.sidebar_open().into()),
            ("inspector_shown".into(), self.inspector_shown().into()),
            (
                "bottom_bar".into(),
                (self.collapsed() && !self.pages).into(),
            ),
            ("sidebar_width".into(), self.sidebar_width().into()),
            ("show_content".into(), self.show_content.into()),
            (
                "region".into(),
                self.regions
                    .get(self.region)
                    .cloned()
                    .unwrap_or_default()
                    .into(),
            ),
        ];
        fields.extend(self.bars.fields());
        fields
    }

    /// Runs `change` and says what it moved: every field that differs, and
    /// the signals for a new layout, collapse and sidebar.
    fn changing(&mut self, change: impl FnOnce(&mut Self)) -> Effects {
        let (layout, collapsed, open, content) = (
            self.layout(),
            self.collapsed(),
            self.sidebar_open(),
            self.show_content,
        );
        let before = self.fields();
        change(self);
        let mut effects = Effects::default();
        for (field, value) in self.fields() {
            if before.iter().find(|(f, _)| *f == field).map(|(_, v)| v) != Some(&value) {
                effects.set(&field, value);
            }
        }
        if self.layout() != layout {
            effects.raise("breakpoint", vec![self.layout().into()]);
        }
        if self.collapsed() != collapsed {
            // Collapsing shuts the drawer; widening shows the sidebar again.
            effects.raise("collapsed", vec![self.collapsed().into()]);
        }
        if self.sidebar_open() != open {
            effects.raise("sidebar_toggled", vec![self.sidebar_open().into()]);
        }
        if self.show_content != content {
            effects.raise("show_content", vec![self.show_content.into()]);
        }
        effects
    }

    fn toggle(&mut self) -> Effects {
        self.changing(|s| {
            if s.collapsed() && s.pages {
                s.show_content = !s.show_content;
            } else if s.collapsed() {
                s.drawer_open = !s.drawer_open;
            } else {
                s.shown_wide = !s.shown_wide;
            }
        })
    }

    fn cycle(&mut self, back: bool) -> Effects {
        let mut effects = Effects::default();
        if self.regions.is_empty() {
            return effects;
        }
        let n = self.regions.len();
        // A hidden sidebar is not a region to move to.
        for _ in 0..n {
            self.region = if back {
                (self.region + n - 1) % n
            } else {
                (self.region + 1) % n
            };
            if self.regions[self.region] != "sidebar" || self.sidebar_open() {
                break;
            }
        }
        let name = self.regions[self.region].clone();
        effects.set("region", name.clone());
        effects.raise("region", vec![name.into()]);
        effects
    }
}

fn words(value: &IpcValue) -> Vec<String> {
    match value {
        IpcValue::Table(t) => match t.as_ref() {
            IpcTable::List(items) => items
                .iter()
                .filter_map(|v| text(Some(v)).map(str::to_owned))
                .collect(),
            _ => Vec::new(),
        },
        _ => Vec::new(),
    }
}

impl Archetype for Shell {
    fn name(&self) -> &'static str {
        "Shell"
    }

    fn base(&self) -> Option<&crate::ControlState> {
        Some(&self.base)
    }

    fn state(&self) -> Vec<(String, IpcValue)> {
        let mut fields = self.base.fields();
        fields.extend(self.fields());
        fields
    }

    fn handle(&mut self, event: &str, arguments: &[IpcValue]) -> Result<Effects, String> {
        match event {
            "resize" => {
                let width = expect_number(arguments.first(), "width")?.max(0.0);
                let height = crate::value::number(arguments.get(1));
                Ok(self.changing(|s| {
                    let was = s.collapsed();
                    s.width = width;
                    s.height = height.unwrap_or(s.height).max(0.0);
                    if s.collapsed() != was {
                        match (s.pin, s.collapsed()) {
                            (true, true) => s.drawer_open = s.shown_wide,
                            (true, false) => s.shown_wide = s.drawer_open,
                            _ => s.drawer_open = false,
                        }
                    }
                }))
            }
            "toggle_sidebar" => Ok(self.toggle()),
            "dismiss" => Ok(self.changing(|s| s.drawer_open = false)),
            "show_content" => {
                let on = expect_boolean(arguments.first(), "show_content")?;
                Ok(self.changing(|s| s.show_content = on))
            }
            "key" if self.base.enabled => {
                let name = text(arguments.first()).unwrap_or("");
                let modifiers = text(arguments.get(1)).unwrap_or("");
                let ctrl = modifiers.contains("ctrl");
                let shift = modifiers.contains("shift");
                let alt = modifiers.contains("alt");
                let back_key = if self.base.mirrored { "Right" } else { "Left" };
                let mut effects = match name {
                    "F9" => self.toggle(),
                    "b" | "B" if ctrl => self.toggle(),
                    "F6" => self.cycle(shift),
                    "Escape" if self.collapsed() && self.drawer_open && !self.pages => {
                        self.changing(|s| s.drawer_open = false)
                    }
                    "Escape" | "XF86Back" if self.on_content_page() => {
                        self.changing(|s| s.show_content = false)
                    }
                    n if self.on_content_page() && alt && n == back_key => {
                        self.changing(|s| s.show_content = false)
                    }
                    _ => return Ok(Effects::default()),
                };
                effects.handled = true;
                Ok(effects)
            }
            "clicked" | "key" => Ok(Effects::default()),
            _ => Ok(self.base.handle(event, arguments).unwrap_or_default()),
        }
    }

    fn configure(&mut self, field: &str, value: &IpcValue) -> Result<Effects, String> {
        if let Some(result) = self.base.configure(field, value) {
            return result;
        }
        if Bars::knows(field) {
            let mut bars = self.bars.clone();
            bars.configure(field, value)?;
            return Ok(self.changing(|s| s.bars = bars));
        }
        let number = || expect_number(Some(value), field);
        Ok(match field {
            "breakpoints" => {
                let mut list = conditions(value)?;
                if list
                    .iter()
                    .all(|c| matches!(c, Condition::Length(Feature::MinWidth, _, Unit::Px)))
                {
                    let width = |c: &Condition| match c {
                        Condition::Length(_, w, _) => *w,
                        _ => 0.0,
                    };
                    list.sort_by(|a, b| width(a).total_cmp(&width(b)));
                }
                self.changing(|s| s.breakpoints = list)
            }
            "layouts" => {
                let list = words(value);
                self.changing(|s| s.layouts = list)
            }
            "collapse_below" => {
                let n = number()?;
                self.changing(|s| s.collapse_below = Some(n))
            }
            "inspector_below" => {
                let n = number()?;
                self.changing(|s| s.inspector_below = Some(n))
            }
            "regions" => {
                let list = words(value);
                self.regions = list;
                self.region = self.region.min(self.regions.len().saturating_sub(1));
                Effects::default()
            }
            "width" => {
                let n = number()?.max(0.0);
                self.changing(|s| s.width = n)
            }
            "sidebar" => {
                let on = expect_boolean(Some(value), field)?;
                self.changing(|s| s.has_sidebar = on)
            }
            "split" => {
                let pages = text(Some(value)) == Some("navigation");
                self.changing(|s| s.pages = pages)
            }
            "sidebar_width" => {
                let n = number()?.max(0.0);
                self.changing(|s| s.sidebar_fixed = n)
            }
            "sidebar_width_fraction" => {
                let n = number()?.clamp(0.0, 1.0);
                self.changing(|s| s.fraction = Some(n))
            }
            "min_sidebar_width" => {
                let n = number()?.max(0.0);
                self.changing(|s| s.min_sidebar = n)
            }
            "max_sidebar_width" => {
                let n = number()?.max(0.0);
                self.changing(|s| s.max_sidebar = n)
            }
            "pin_sidebar" => {
                let on = expect_boolean(Some(value), field)?;
                self.changing(|s| s.pin = on)
            }
            "collapsed" => {
                let forced = match value {
                    IpcValue::Nil => None,
                    _ => Some(expect_boolean(Some(value), field)?),
                };
                self.changing(|s| s.forced = forced)
            }
            "show_sidebar" => {
                let on = expect_boolean(Some(value), field)?;
                self.changing(|s| {
                    if s.collapsed() {
                        s.drawer_open = on
                    } else {
                        s.shown_wide = on
                    }
                })
            }
            "show_content" => {
                let on = expect_boolean(Some(value), field)?;
                self.changing(|s| s.show_content = on)
            }
            _ => return Err(format!("Shell has no setting `{field}`")),
        })
    }
}

#[cfg(test)]
#[path = "shell_tests.rs"]
mod tests;
