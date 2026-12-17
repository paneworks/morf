//! `morf check --skin`: a skin package held to what a shipped one passes
//! (`lib.kit.check`'s `skin`): its manifest and chain, the widget contract
//! in each variant, its colours' contrast and its motion verbs.

use std::path::Path;

use morf_host::headless::Headless;

/// The package id `--skin` names: an id as given, or a skin folder's
/// (`<root>/skins/<id>`), whose root then goes first on the module path.
/// Called before anything starts a thread.
pub(crate) fn target(value: &str) -> Result<String, String> {
    let path = Path::new(value);
    if !value.contains('/') && value != "." && value != ".." {
        return Ok(value.to_owned());
    }
    if !path.join("skin.lua").is_file() {
        return Err(format!("`--skin {value}`: no skin.lua in that folder"));
    }
    let dir = path
        .canonicalize()
        .map_err(|error| format!("`--skin {value}`: {error}"))?;
    let id = dir
        .file_name()
        .and_then(|name| name.to_str())
        .ok_or_else(|| format!("`--skin {value}`: the folder has no name"))?
        .to_owned();
    let root = dir
        .parent()
        .filter(|skins| skins.file_name().is_some_and(|name| name == "skins"))
        .and_then(Path::parent)
        .ok_or_else(|| format!("`--skin {value}`: a skin folder sits in a `skins/` folder"))?;
    let mut roots = vec![root.to_path_buf()];
    if let Some(rest) = std::env::var_os("MORF_RUNTIME_PATH") {
        roots.extend(std::env::split_paths(&rest));
    }
    let joined =
        std::env::join_paths(roots).map_err(|error| format!("`--skin {value}`: {error}"))?;
    // SAFETY: the runners have not started a thread yet.
    unsafe { std::env::set_var("MORF_RUNTIME_PATH", joined) };
    Ok(id)
}

/// Prints what the package's check found; returns how many problems.
pub(crate) fn check(headless: &mut Headless, id: &str) -> usize {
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
        outln!("  error: skin: {error}");
        return 1;
    }
    let argument = morf_value::IpcValue::String(id.to_owned());
    let lines = match headless.runtime.call_ipc("morf-skin-check", &[argument]) {
        Ok(values) => values,
        Err(error) => {
            outln!("  error: skin: {error}");
            return 1;
        }
    };
    let count = match lines.first() {
        Some(morf_value::IpcValue::Integer(n)) => usize::try_from(*n).unwrap_or(0),
        Some(morf_value::IpcValue::Number(n)) => *n as usize,
        other => {
            outln!("  error: skin: the check answered {other:?}");
            return 1;
        }
    };
    let text = |value: &morf_value::IpcValue| match value {
        morf_value::IpcValue::String(text) => text.clone(),
        other => format!("{other:?}"),
    };
    let lines: Vec<String> = lines.iter().skip(1).map(text).collect();
    outln!(
        "  skin    {id}: {}",
        if count == 0 { "passes" } else { "fails" }
    );
    for problem in &lines[..count.min(lines.len())] {
        outln!("  error: skin: {problem}");
    }
    for note in lines.iter().skip(count) {
        outln!("  skin    {note}");
    }
    count
}
