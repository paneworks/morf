//! Skin package and widget kit contract verification helpers.

use std::path::{Path, PathBuf};

use morf_host::headless::{Headless, LoadOptions};
use morf_value::IpcValue;

use super::{CheckReport, is_error};
use crate::library::ensure_embedded_library;

pub(super) const EMPTY_CONFIG: &[u8] = br##"
local morf = require("morf")
local ui = require("morf.ui")
morf.surface.layer = "top"
morf.surface.anchors = { top = true, left = true, right = true }
morf.surface.height = 32
return ui.Rect { color = "#000000" }
"##;

pub(super) fn load_check_host(
    lua_dirs: Vec<PathBuf>,
    entry: PathBuf,
    source: Option<Vec<u8>>,
) -> Result<Headless, String> {
    #[cfg(feature = "kit")]
    morf_lua::register_kit();
    morf_host::headless::env::isolate_from_session(true);

    let mut options = LoadOptions::new(entry);
    options.source = source;
    options.size = (1920, 1080);
    let mut roots = lua_dirs;
    if let Ok(Some(lib_dir)) = ensure_embedded_library()
        && !roots.contains(&lib_dir)
    {
        roots.push(lib_dir);
    }
    options.policy.runtime_path = roots;
    Headless::load(&options).map_err(|failure| failure.error)
}

pub(super) fn resolve_skin_target(value: &str) -> Result<(String, Vec<PathBuf>), String> {
    let path = Path::new(value);
    if !value.contains('/') && value != "." && value != ".." {
        return Ok((value.to_owned(), Vec::new()));
    }
    if !path.join("skin.lua").is_file() {
        return Err(format!("skin `{value}`: no skin.lua in that folder"));
    }
    let dir = path
        .canonicalize()
        .map_err(|error| format!("skin `{value}`: {error}"))?;
    let id = dir
        .file_name()
        .and_then(|name| name.to_str())
        .ok_or_else(|| format!("skin `{value}`: the folder has no name"))?
        .to_owned();
    let root = dir
        .parent()
        .filter(|skins| skins.file_name().is_some_and(|name| name == "skins"))
        .and_then(Path::parent)
        .ok_or_else(|| format!("skin `{value}`: a skin folder sits in a `skins/` folder"))?;
    Ok((id, vec![root.to_path_buf()]))
}

/// Runs a check `verb` that `script` installs and that returns the number
/// of problems, the problems, then notes; each line is prefixed with `label`.
fn run_check(
    mut headless: Headless,
    label: &str,
    script: &[u8],
    verb: &str,
    args: &[IpcValue],
) -> CheckReport {
    let mut report = CheckReport::default();
    if let Err(error) = headless.runtime.execute(verb, script) {
        report.errors.push(format!("{label}: {error}"));
        return report;
    }
    let lines = match headless.runtime.call_ipc(verb, args) {
        Ok(values) => values,
        Err(error) => {
            report.errors.push(format!("{label}: {error}"));
            return report;
        }
    };
    let count = match lines.first() {
        Some(IpcValue::Integer(n)) => usize::try_from(*n).unwrap_or(0),
        Some(IpcValue::Number(n)) => *n as usize,
        other => {
            report
                .errors
                .push(format!("{label}: unexpected check result {other:?}"));
            return report;
        }
    };
    let strings: Vec<String> = lines
        .iter()
        .skip(1)
        .map(|value| match value {
            IpcValue::String(text) => text.clone(),
            other => format!("{other:?}"),
        })
        .collect();
    for problem in &strings[..count.min(strings.len())] {
        report.errors.push(format!("{label}: {problem}"));
    }
    for note in strings.iter().skip(count) {
        report.notes.push(format!("{label}: {note}"));
    }
    for entry in headless.logs_at(morf_lua::LogLevel::Warn) {
        if is_error(entry) {
            report.errors.push(entry.message.clone());
        }
    }
    report
}

fn failed(error: String) -> CheckReport {
    CheckReport {
        errors: vec![error],
        ..CheckReport::default()
    }
}

/// Validates a shipped or custom skin package against `lib.kit.check.skin`.
pub fn check_skin(skin_id_or_dir: &str) -> CheckReport {
    let (id, roots) = match resolve_skin_target(skin_id_or_dir) {
        Ok(resolved) => resolved,
        Err(error) => return failed(error),
    };
    let entry = PathBuf::from("morf-check.lua");
    let headless = match load_check_host(roots, entry, Some(EMPTY_CONFIG.to_vec())) {
        Ok(h) => h,
        Err(error) => return failed(error),
    };
    const CHECK: &[u8] = br#"
        local morf = require("morf")
        morf.ipc["morf-skin-check"] = function(id)
          local problems, notes = require("lib.kit.check").skin(id)
          local out = { #problems }
          for _, problem in ipairs(problems) do out[#out + 1] = problem end
          for _, note in ipairs(notes) do out[#out + 1] = note end
          return table.unpack(out)
        end
    "#;
    let label = format!("skin {id}");
    run_check(
        headless,
        &label,
        CHECK,
        "morf-skin-check",
        &[IpcValue::String(id.clone())],
    )
}

/// The configuration a kit is checked in: a shipped kit's
/// `lib/kit/skins/<name>/check.lua`, or a configuration file's path.
fn kit_config(kit: &str) -> Result<PathBuf, String> {
    let path = if kit.contains('/') {
        PathBuf::from(kit)
    } else {
        ensure_embedded_library()?
            .ok_or_else(|| format!("kit {kit}: no library is embedded"))?
            .join("lib/kit/skins")
            .join(kit)
            .join("check.lua")
    };
    if path.is_file() {
        Ok(path)
    } else {
        Err(format!("kit {kit}: no configuration at {}", path.display()))
    }
}

/// Validates a widget kit against `lib.kit.check`: a shipped kit
/// (`"default"` or `"adwaita"`), or the path of a configuration that installs
/// its kit as `require("kit")`. A libadwaita row marked done that the kit
/// lacks is a problem; the notes hold the contract's and libadwaita's coverage.
pub fn check_kit(kit: &str) -> CheckReport {
    let headless =
        match kit_config(kit).and_then(|config| load_check_host(Vec::new(), config, None)) {
            Ok(h) => h,
            Err(error) => return failed(error),
        };
    const CHECK: &[u8] = br#"
        local morf = require("morf")
        morf.ipc["morf-kit-check"] = function()
          local check = require("lib.kit.check")
          local kit = require("kit")
          local adwaita = check.adwaita(kit)
          local problems = check.kit(kit)
          for _, problem in ipairs(check.editor(kit)) do problems[#problems + 1] = problem end
          for _, problem in ipairs(adwaita.problems) do problems[#problems + 1] = "adwaita " .. problem end
          local summary = check.summary(kit)
          local out = { #problems }
          for _, problem in ipairs(problems) do out[#out + 1] = problem end
          out[#out + 1] = ("contract: %d due, %d missing; editor: %d due, %d missing"):format(summary.due,
            summary.missing, summary.editor, summary.editor_missing)
          out[#out + 1] = check.adwaita_lines(adwaita)[1]
          for _, warning in ipairs(check.slots(kit)) do out[#out + 1] = "warning " .. warning end
          return table.unpack(out)
        end
    "#;
    run_check(
        headless,
        &format!("kit {kit}"),
        CHECK,
        "morf-kit-check",
        &[],
    )
}
