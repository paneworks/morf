//! Lua run in a headless host with the kit, for the tools that read it.

use std::path::{Path, PathBuf};

use morf_value::IpcValue;

use super::skin_check::{EMPTY_CONFIG, load_check_host};

const VERB: &str = "morf-dev-run";

/// Runs Lua `source` (`name` in its errors) as a function body in a
/// headless host with the kit and the library, and returns the string it
/// returns.
pub fn run_kit_lua(name: &str, source: &str) -> Result<String, String> {
    let entry = PathBuf::from("morf-check.lua");
    let mut headless = load_check_host(Vec::new(), entry, Some(EMPTY_CONFIG.to_vec()))?;
    let chunk = format!("require(\"morf\").ipc[\"{VERB}\"] = function()\n{source}\nend");
    headless
        .runtime
        .execute(name, chunk.as_bytes())
        .map_err(|error| format!("{name}: {error}"))?;
    let values = headless
        .runtime
        .call_ipc(VERB, &[])
        .map_err(|error| format!("{name}: {error}"))?;
    match values.into_iter().next() {
        Some(IpcValue::String(text)) => Ok(text),
        other => Err(format!("{name}: returned {other:?}, not a string")),
    }
}

/// Runs the Lua file at `path` as `run_kit_lua` does.
pub fn run_kit_lua_file(path: impl AsRef<Path>) -> Result<String, String> {
    let path = path.as_ref();
    let source = std::fs::read_to_string(path)
        .map_err(|error| format!("could not read {}: {error}", path.display()))?;
    run_kit_lua(&path.display().to_string(), &source)
}
