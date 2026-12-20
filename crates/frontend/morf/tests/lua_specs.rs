//! Runs every `library/tests/*_spec.lua` spec through `morf::testing::run_lua_spec`.

mod support;

use std::path::PathBuf;

#[test]
fn all_library_lua_specs_pass() {
    let tests_dir = support::workspace_root().join("library/tests");
    let specs: Vec<PathBuf> = std::fs::read_dir(&tests_dir)
        .expect("read library/tests")
        .filter_map(Result::ok)
        .map(|entry| entry.path())
        .filter(|path| support::is_spec(path))
        .collect();
    support::run_specs(specs, &tests_dir);
}
