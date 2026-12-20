//! Runs every `examples/**/tests/*_spec.lua` spec through `morf::testing::run_lua_spec`.

mod support;

use std::path::{Path, PathBuf};

fn collect(dir: &Path, out: &mut Vec<PathBuf>) {
    let Ok(entries) = std::fs::read_dir(dir) else {
        return;
    };
    for path in entries.filter_map(Result::ok).map(|entry| entry.path()) {
        if path.is_dir() {
            collect(&path, out);
        } else if support::is_spec(&path)
            && path
                .parent()
                .and_then(Path::file_name)
                .is_some_and(|name| name == "tests")
        {
            out.push(path);
        }
    }
}

#[test]
fn all_example_lua_specs_pass() {
    let examples = support::workspace_root().join("examples");
    let mut specs = Vec::new();
    collect(&examples, &mut specs);
    support::run_specs(specs, &examples);
}
