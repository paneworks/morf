//! The skin checker's report on a package (`lib.kit.check_report`): the
//! slots each contract section leaves undrawn, missing verbs, contrast
//! failures, drawings still made of rectangles, each control's build cost
//! and timing written inline, as data and as a readable table.

use morf_value::IpcValue;
use serde_json::Value;

use super::skin_check::{EMPTY_CONFIG, load_check_host, resolve_skin_target};

/// One contract section's slots: how many, how many drawn, which are not.
#[derive(Debug, Clone, Default, PartialEq)]
pub struct SectionSlots {
    /// `widgets`, `windows` or `shell`.
    pub name: String,
    /// The slots its archetypes have (the window's own among `windows`).
    pub slots: u64,
    /// How many the skin draws.
    pub drawn: u64,
    /// Those it leaves undrawn, as `Archetype.slot`.
    pub missing: Vec<String>,
}

/// A text colour under its ratio on a plate or ground.
#[derive(Debug, Clone, Default, PartialEq)]
pub struct ContrastFailure {
    /// `light`, `dark` or `high_contrast`.
    pub variant: String,
    /// The text role.
    pub text: String,
    /// The plate or ground it sits on.
    pub ground: String,
    /// Its contrast ratio.
    pub ratio: f64,
    /// `body` (under 4.5:1), `large` (under 3:1, large text too) or
    /// `accepted` (at or above the floor the package's `contrast` gives).
    pub fails: String,
}

/// How many `ui.Rect`s one drawing still builds.
#[derive(Debug, Clone, Default, PartialEq)]
pub struct RectCount {
    /// The file within the package.
    pub file: String,
    /// `S.Name`, or `name()` for a helper.
    pub drawing: String,
    /// Flat fills.
    pub flat: u64,
    /// Those given a radius, a border or a shadow, which a field draws.
    pub shaped: u64,
}

/// What building one control costs, in Lua instructions.
#[derive(Debug, Clone, Default, PartialEq)]
pub struct ControlCost {
    /// The widget.
    pub control: String,
    /// The contract section it is in.
    pub section: String,
    /// Built again, its drawings loaded.
    pub fuel: u64,
    /// Built first, loading its drawings.
    pub first: u64,
    /// Why it did not build, when it did not.
    pub error: Option<String>,
}

/// Timing a drawing file writes inline.
#[derive(Debug, Clone, Default, PartialEq)]
pub struct InlineTiming {
    /// The file within the package.
    pub file: String,
    /// Its line.
    pub line: u64,
    /// `a duration`, `a delay`, `an easing` or `a spring`.
    pub what: String,
    /// The line's text.
    pub text: String,
}

/// The report on one skin package.
#[derive(Debug, Clone, Default, PartialEq)]
pub struct SkinReport {
    /// The package.
    pub id: String,
    /// Why it was refused, when it was.
    pub refused: Option<String>,
    /// Its extends chain, nearest first.
    pub chain: Vec<String>,
    /// Widgets, windows and shell.
    pub sections: Vec<SectionSlots>,
    /// The verbs its motion lacks.
    pub missing_verbs: Vec<String>,
    /// Its text colours under their ratios, per variant.
    pub contrast: Vec<ContrastFailure>,
    /// Its drawings still made of rectangles.
    pub rects: Vec<RectCount>,
    /// Each control's build cost.
    pub costs: Vec<ControlCost>,
    /// The timing its drawing files write inline.
    pub timing: Vec<InlineTiming>,
    /// The report as a readable table, a line each.
    pub table: Vec<String>,
}

fn text(value: &Value, key: &str) -> String {
    value
        .get(key)
        .and_then(Value::as_str)
        .unwrap_or_default()
        .to_owned()
}

fn count(value: &Value, key: &str) -> u64 {
    value
        .get(key)
        .and_then(|v| v.as_u64().or_else(|| v.as_f64().map(|f| f.max(0.0) as u64)))
        .unwrap_or_default()
}

fn rows<'a>(value: &'a Value, key: &str) -> impl Iterator<Item = &'a Value> {
    value
        .get(key)
        .and_then(Value::as_array)
        .into_iter()
        .flatten()
}

fn strings(value: &Value, key: &str) -> Vec<String> {
    rows(value, key)
        .filter_map(Value::as_str)
        .map(str::to_owned)
        .collect()
}

impl SkinReport {
    /// Reads the report `lib.kit.check_report.json` wrote, and its table.
    pub fn from_json(json: &str, table: Vec<String>) -> Result<Self, String> {
        let value: Value = serde_json::from_str(json)
            .map_err(|error| format!("the report does not read: {error}"))?;
        let sections = rows(&value, "sections")
            .map(|s| SectionSlots {
                name: text(s, "name"),
                slots: count(s, "slots"),
                drawn: count(s, "drawn"),
                missing: strings(s, "missing"),
            })
            .collect();
        let contrast = rows(&value, "contrast")
            .map(|c| ContrastFailure {
                variant: text(c, "variant"),
                text: text(c, "text"),
                ground: text(c, "ground"),
                ratio: c.get("ratio").and_then(Value::as_f64).unwrap_or_default(),
                fails: text(c, "fails"),
            })
            .collect();
        let rects = rows(&value, "rects")
            .map(|r| RectCount {
                file: text(r, "file"),
                drawing: text(r, "drawing"),
                flat: count(r, "flat"),
                shaped: count(r, "shaped"),
            })
            .collect();
        let costs = rows(&value, "costs")
            .map(|c| ControlCost {
                control: text(c, "control"),
                section: text(c, "section"),
                fuel: count(c, "fuel"),
                first: count(c, "first"),
                error: c.get("error").and_then(Value::as_str).map(str::to_owned),
            })
            .collect();
        let timing = rows(&value, "timing")
            .map(|t| InlineTiming {
                file: text(t, "file"),
                line: count(t, "line"),
                what: text(t, "what"),
                text: text(t, "text"),
            })
            .collect();
        Ok(Self {
            id: text(&value, "id"),
            refused: value
                .get("refused")
                .and_then(Value::as_str)
                .map(str::to_owned),
            chain: strings(&value, "chain"),
            sections,
            missing_verbs: strings(&value, "verbs"),
            contrast,
            rects,
            costs,
            timing,
            table,
        })
    }

    /// The section named `name`.
    pub fn section(&self, name: &str) -> Option<&SectionSlots> {
        self.sections.iter().find(|section| section.name == name)
    }
}

/// Reports on a shipped or custom skin package (`lib.kit.check_report`),
/// made as the check's configuration loads, on loading's budget.
pub fn skin_report(skin_id_or_dir: &str) -> Result<SkinReport, String> {
    let (id, roots) = resolve_skin_target(skin_id_or_dir)?;
    let entry = std::path::PathBuf::from("morf-check.lua");
    let mut headless = load_check_host(roots, entry, Some(EMPTY_CONFIG.to_vec()))?;
    let script = format!(
        r#"
        local morf = require("morf")
        local report = require("lib.kit.check_report")
        local made = report.report({id:?})
        local json, lines = report.json(made), report.lines(made)
        morf.ipc["morf-skin-report"] = function() return json, table.unpack(lines) end
    "#
    );
    headless
        .runtime
        .execute("morf-skin-report", script.as_bytes())
        .map_err(|error| format!("skin {id}: {error}"))?;
    let values = headless
        .runtime
        .call_ipc("morf-skin-report", &[])
        .map_err(|error| format!("skin {id}: {error}"))?;
    let mut lines = values.into_iter().map(|value| match value {
        IpcValue::String(text) => text,
        other => format!("{other:?}"),
    });
    let json = lines.next().unwrap_or_default();
    SkinReport::from_json(&json, lines.collect())
}
