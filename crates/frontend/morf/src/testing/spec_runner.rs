//! Lua spec runner executing `*_spec.lua` files against the headless test host.

use std::cell::RefCell;
use std::path::{Path, PathBuf};
use std::rc::Rc;

use morf_host::headless::env::{empty_home, isolate_home, scratch_dir};
use morf_host::process::supervisor::LoadPolicy;
use morf_lua::{Limits, Runtime};
use morf_value::{IpcTable, IpcValue};

use super::test_host::{TestHost, install};
use crate::library::{ensure_embedded_library, font_dirs};

const PRELUDE: &str = include_str!("test_prelude.lua");

/// Options controlling how a Lua spec file is executed.
#[derive(Clone, Debug)]
pub struct SpecOptions {
    /// Virtual output size `(width, height)` in logical pixels.
    pub size: (u32, u32),
    /// Scale factor for virtual outputs and snapshots.
    pub scale: u32,
    /// Load policy for plugins and external roots.
    pub policy: LoadPolicy,
    /// Optional substring filter over test case names.
    pub filter: Option<String>,
    /// Optional override directory for snapshot outputs.
    pub snapshots: Option<PathBuf>,
    /// Extra Lua module directories prepended to the spec and subject search paths.
    pub lua_dirs: Vec<PathBuf>,
    /// Disable session D-Bus connections before loading specs.
    pub no_dbus: bool,
    /// Point the XDG folders at a scratch folder, emptied for each spec file
    /// and removed after it.
    pub isolate: bool,
}

impl Default for SpecOptions {
    fn default() -> Self {
        Self {
            size: (1920, 1080),
            scale: 1,
            policy: LoadPolicy::default(),
            filter: None,
            snapshots: None,
            lua_dirs: Vec::new(),
            no_dbus: true,
            isolate: true,
        }
    }
}

/// Summary returned by [`run_lua_spec`].
#[derive(Clone, Debug, Default)]
pub struct SpecReport {
    /// Number of passing test cases.
    pub passed: usize,
    /// Number of failing test cases.
    pub failed: usize,
    /// Number of skipped test cases.
    pub skipped: usize,
    /// Failure diagnostics collected across cases.
    pub failures: Vec<String>,
    /// Every case the filter kept, in the order the spec defines them.
    pub cases: Vec<SpecCase>,
}

/// One test case's outcome.
#[derive(Clone, Debug, Default)]
pub struct SpecCase {
    /// The case's name.
    pub name: String,
    /// Whether it passed; a skipped case did not run.
    pub passed: bool,
    /// Why it was skipped, when it was.
    pub skip: Option<String>,
    /// Its failure message and logs, then the notes it left (`test.note`).
    pub diagnostics: Vec<String>,
}

impl SpecReport {
    /// Returns `true` when zero test cases failed.
    pub fn is_ok(&self) -> bool {
        self.failed == 0
    }
}

fn spec_limits() -> Limits {
    Limits {
        fuel: 100_000_000,
        effect_fuel: 100_000_000,
        frame_fuel: 100_000_000,
        ..Limits::default()
    }
}

struct Case {
    index: i64,
    name: String,
    skip: Option<String>,
}

fn field<'a>(value: &'a IpcValue, name: &str) -> Option<&'a IpcValue> {
    match value {
        IpcValue::Table(table) => match &**table {
            IpcTable::Map(fields) => fields.get(name),
            IpcTable::List(_) => None,
        },
        _ => None,
    }
}

fn text(value: Option<&IpcValue>) -> String {
    match value {
        Some(IpcValue::String(text)) => text.clone(),
        _ => String::new(),
    }
}

fn cases(runtime: &mut Runtime) -> Result<Vec<Case>, String> {
    let listed = runtime
        .call_ipc("__morf_test.list", &[])
        .map_err(|error| error.to_string())?;
    let Some(IpcValue::Table(table)) = listed.first() else {
        return Ok(Vec::new());
    };
    let IpcTable::List(items) = &**table else {
        return Ok(Vec::new());
    };
    Ok(items
        .iter()
        .enumerate()
        .map(|(index, item)| {
            let skip = text(field(item, "skip"));
            Case {
                index: index as i64 + 1,
                name: text(field(item, "name")),
                skip: (!skip.is_empty()).then_some(skip),
            }
        })
        .collect())
}

/// Runs a single Lua `*_spec.lua` file using the `morf.test` harness.
pub fn run_lua_spec(path: impl AsRef<Path>, options: &SpecOptions) -> Result<SpecReport, String> {
    #[cfg(feature = "kit")]
    morf_lua::register_kit();

    if options.no_dbus {
        morf_host::headless::env::isolate_from_session(true);
    }
    let scratch = options.isolate.then(scratch_dir);
    if let Some(scratch) = &scratch {
        empty_home(scratch);
        isolate_home(scratch)?;
    }
    let report = run_spec(path.as_ref(), options);
    if let Some(scratch) = scratch {
        let _ = std::fs::remove_dir_all(scratch);
    }
    report
}

fn run_spec(path: &Path, options: &SpecOptions) -> Result<SpecReport, String> {
    let source = std::fs::read(path)
        .map_err(|error| format!("could not read {}: {error}", path.display()))?;
    let spec_dir = path
        .parent()
        .filter(|parent| !parent.as_os_str().is_empty())
        .unwrap_or_else(|| Path::new("."))
        .to_path_buf();

    let mut effective_options = options.clone();
    if let Ok(Some(lib_dir)) = ensure_embedded_library()
        && !effective_options.lua_dirs.contains(&lib_dir)
    {
        effective_options.lua_dirs.push(lib_dir);
    }
    let fonts = effective_options
        .lua_dirs
        .iter()
        .flat_map(|dir| font_dirs(dir));
    let fonts: Vec<PathBuf> = fonts.collect();
    for dir in fonts {
        if !effective_options.policy.fonts.contains(&dir) {
            effective_options.policy.fonts.push(dir);
        }
    }

    let host = Rc::new(RefCell::new(TestHost::new(
        spec_dir.clone(),
        effective_options.clone(),
    )));
    let mut runtime = Runtime::new(spec_limits());
    let mut roots = vec![spec_dir.clone()];
    roots.extend(morf_lua::project_library(path));
    for dir in &effective_options.lua_dirs {
        if !roots.contains(dir) {
            roots.push(dir.clone());
        }
    }
    runtime.set_module_roots(roots);
    runtime.set_shell_root(spec_dir);
    install(&mut runtime, &host);
    runtime
        .execute("=morf.test", PRELUDE.as_bytes())
        .map_err(|error| format!("the test prelude: {error}"))?;

    let mut report = SpecReport::default();
    if let Err(error) = runtime.execute(&path.to_string_lossy(), &source) {
        report.failed += 1;
        report
            .failures
            .push(format!("{} did not load: {error}", path.display()));
        return Ok(report);
    }

    for case in cases(&mut runtime)? {
        if options
            .filter
            .as_ref()
            .is_some_and(|filter| !case.name.contains(filter.as_str()))
        {
            continue;
        }
        if case.skip.is_some() {
            report.skipped += 1;
            report.cases.push(SpecCase {
                name: case.name,
                skip: case.skip,
                ..SpecCase::default()
            });
            continue;
        }
        host.borrow_mut().start_test();
        let outcome = runtime.call_ipc("__morf_test.run", &[IpcValue::Integer(case.index)]);
        let (passed, message) = match &outcome {
            Ok(values) => match values.first() {
                Some(result) => (
                    matches!(field(result, "ok"), Some(IpcValue::Boolean(true))),
                    text(field(result, "message")),
                ),
                None => (false, "the test returned nothing".to_owned()),
            },
            Err(error) => (false, error.to_string()),
        };
        let failed_effects = host.borrow().effect_errors();
        let (passed, message) = if passed && failed_effects > 0 {
            (
                false,
                format!("the configuration's effects raised {failed_effects} error(s)"),
            )
        } else {
            (passed, message)
        };
        let mut diagnostics = Vec::new();
        if passed {
            report.passed += 1;
        } else {
            report.failed += 1;
            let mut detail = format!("{} :: {}: {message}", path.display(), case.name);
            let problems = host.borrow().recent_problems(8);
            diagnostics.push(message);
            diagnostics.extend(problems.iter().cloned());
            if !problems.is_empty() {
                detail.push_str("\n  logs:\n    ");
                detail.push_str(&problems.join("\n    "));
            }
            report.failures.push(detail);
        }
        diagnostics.append(&mut host.borrow_mut().notes);
        report.cases.push(SpecCase {
            name: case.name,
            passed,
            skip: None,
            diagnostics,
        });
    }

    host.borrow_mut().subject = None;
    Ok(report)
}
