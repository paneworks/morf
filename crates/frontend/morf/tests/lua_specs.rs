//! Runs every `library/tests/*_spec.lua` spec through `morf::testing::run_lua_spec`.

use std::path::PathBuf;

use morf::testing::{SpecOptions, run_lua_spec};

#[test]
fn all_library_lua_specs_pass() {
    let manifest_dir = PathBuf::from(env!("CARGO_MANIFEST_DIR"));
    let workspace_root = manifest_dir
        .join("../../..")
        .canonicalize()
        .expect("workspace root");
    std::env::set_current_dir(&workspace_root).expect("set cwd to workspace root");
    let tests_dir = workspace_root.join("library/tests");
    let mut specs: Vec<PathBuf> = std::fs::read_dir(&tests_dir)
        .expect("read library/tests")
        .filter_map(Result::ok)
        .map(|entry| entry.path())
        .filter(|path| {
            path.file_name()
                .and_then(|n| n.to_str())
                .is_some_and(|n| n.ends_with("_spec.lua"))
        })
        .collect();
    specs.sort();
    assert!(
        !specs.is_empty(),
        "no *_spec.lua found in {}",
        tests_dir.display()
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
