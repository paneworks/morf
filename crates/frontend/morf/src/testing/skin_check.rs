//! Skin package and widget kit contract verification helpers.

use std::path::{Path, PathBuf};

use morf_host::headless::{Headless, LoadOptions};
use morf_value::IpcValue;

use super::{CheckReport, is_error};
use crate::library::ensure_embedded_library;

const EMPTY_CONFIG: &[u8] = br##"
local morf = require("morf")
local ui = require("morf.ui")
morf.surface.layer = "top"
morf.surface.anchors = { top = true, left = true, right = true }
morf.surface.height = 32
return ui.Rect { color = "#000000" }
"##;

fn load_check_host(lua_dirs: Vec<PathBuf>, source: Vec<u8>) -> Result<Headless, String> {
    #[cfg(feature = "kit")]
    morf_lua::register_kit();
    morf_host::headless::env::isolate_from_session(true);

    let mut options = LoadOptions::new(PathBuf::from("morf-check.lua"));
    options.source = Some(source);
    options.size = (1920, 1080);
    let mut roots = lua_dirs;
    if let Ok(Some(lib_dir)) = ensure_embedded_library()
        && !roots.contains(&lib_dir)
    {
        roots.push(lib_dir);
    }
    options.runtime_path = roots;
    Headless::load(&options).map_err(|failure| failure.error)
}

fn resolve_skin_target(value: &str) -> Result<(String, Vec<PathBuf>), String> {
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

/// Validates a shipped or custom skin package against `lib.kit.check.skin`.
pub fn check_skin(skin_id_or_dir: &str) -> CheckReport {
    let (id, roots) = match resolve_skin_target(skin_id_or_dir) {
        Ok(resolved) => resolved,
        Err(error) => {
            return CheckReport {
                errors: vec![error],
                ..CheckReport::default()
            };
        }
    };
    let mut headless = match load_check_host(roots, EMPTY_CONFIG.to_vec()) {
        Ok(h) => h,
        Err(error) => {
            return CheckReport {
                errors: vec![error],
                ..CheckReport::default()
            };
        }
    };
    let mut report = CheckReport::default();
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
    if let Err(error) = headless.runtime.execute("morf-skin-check", CHECK) {
        report.errors.push(format!("skin {id}: {error}"));
        return report;
    }
    let lines = match headless
        .runtime
        .call_ipc("morf-skin-check", &[IpcValue::String(id.clone())])
    {
        Ok(values) => values,
        Err(error) => {
            report.errors.push(format!("skin {id}: {error}"));
            return report;
        }
    };
    let count = match lines.first() {
        Some(IpcValue::Integer(n)) => usize::try_from(*n).unwrap_or(0),
        Some(IpcValue::Number(n)) => *n as usize,
        other => {
            report
                .errors
                .push(format!("skin {id}: unexpected check result {other:?}"));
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
        report.errors.push(format!("skin {id}: {problem}"));
    }
    for note in strings.iter().skip(count) {
        report.notes.push(format!("skin {id}: {note}"));
    }
    for entry in headless.logs_at(morf_lua::LogLevel::Warn) {
        if is_error(entry) {
            report.errors.push(entry.message.clone());
        }
    }
    report
}

/// Validates a widget kit (`"default"` or `"adwaita"`) against `lib.kit.check`.
pub fn check_kit(kit_name: &str) -> CheckReport {
    let source = format!(
        r##"
        local morf = require("morf")
        local ui = require("morf.ui")
        local kit = require("lib.kit.skins.{kit_name}").make()
        morf.surface.layer = "top"
        morf.surface.anchors = {{ top = true, left = true, right = true }}
        morf.surface.height = 32
        morf.ipc["morf-kit-check"] = function()
          local check = require("lib.kit.check")
          local problems = check.kit(kit)
          for _, p in ipairs(check.editor(kit)) do
            problems[#problems + 1] = p
          end
          return table.unpack(problems)
        end
        return ui.Rect {{ color = "#000000" }}
        "##
    );
    let mut headless = match load_check_host(Vec::new(), source.into_bytes()) {
        Ok(h) => h,
        Err(error) => {
            return CheckReport {
                errors: vec![error],
                ..CheckReport::default()
            };
        }
    };
    let mut report = CheckReport::default();
    match headless.runtime.call_ipc("morf-kit-check", &[]) {
        Ok(values) => {
            for value in values {
                if let IpcValue::String(problem) = value {
                    report.errors.push(format!("kit {kit_name}: {problem}"));
                }
            }
        }
        Err(error) => report.errors.push(format!("kit {kit_name}: {error}")),
    }
    for entry in headless.logs_at(morf_lua::LogLevel::Warn) {
        if is_error(entry) {
            report.errors.push(entry.message.clone());
        }
    }
    report
}
