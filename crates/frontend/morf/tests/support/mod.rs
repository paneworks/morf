//! Shared runner for the `*_spec.lua` suites.

use std::path::{Path, PathBuf};

use morf::testing::{SpecOptions, run_lua_spec};

/// Moves the working directory to the workspace root and returns it.
pub fn workspace_root() -> PathBuf {
    let root = PathBuf::from(env!("CARGO_MANIFEST_DIR"))
        .join("../../..")
        .canonicalize()
        .expect("workspace root");
    std::env::set_current_dir(&root).expect("set cwd to workspace root");
    root
}

/// Whether `path` names a `*_spec.lua` file.
pub fn is_spec(path: &Path) -> bool {
    path.file_name()
        .and_then(|n| n.to_str())
        .is_some_and(|n| n.ends_with("_spec.lua"))
}

/// Runs each spec whose path contains `MORF_SPEC_FILTER` (all when unset)
/// and fails with every failure listed.
pub fn run_specs(mut specs: Vec<PathBuf>, from: &Path) {
    specs.sort();
    assert!(
        !specs.is_empty(),
        "no *_spec.lua found in {}",
        from.display()
    );

    let filter = std::env::var("MORF_SPEC_FILTER").ok();
    let options = SpecOptions {
        no_dbus: true,
        ..SpecOptions::default()
    };

    let mut total_passed = 0;
    let mut all_failures = Vec::new();
    for spec in specs {
        if let Some(ref f) = filter
            && !spec.to_string_lossy().contains(f.as_str())
        {
            continue;
        }
        match run_lua_spec(&spec, &options) {
            Ok(report) => {
                total_passed += report.passed;
                if !report.is_ok() {
                    all_failures.extend(report.failures);
                }
            }
            Err(error) => {
                all_failures.push(format!("{}: {error}", spec.display()));
            }
        }
    }

    assert!(
        all_failures.is_empty(),
        "Lua spec failures ({} passed, {} failed):\n{}",
        total_passed,
        all_failures.len(),
        all_failures.join("\n")
    );
}
