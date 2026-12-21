//! Dev helper example replacing legacy `morf-cli` for `tools/docs_check.py`:
//! supports `types <dir>`, `check <file>`, `test [--no-dbus] <spec...>` (TAP on
//! stdout, ending in a `# P passed, F failed, S skipped` summary), and
//! `lua <file>` (prints the string the file returns, run with the kit).

use std::io::{self, Write};
use std::path::PathBuf;
use std::process::ExitCode;
use std::time::Instant;

use morf::testing::{
    SpecOptions, SpecReport, TestOptions, check_file, run_kit_lua_file, run_lua_spec,
    write_type_defs,
};

fn main() -> ExitCode {
    // Programs a spec starts get default signals, whatever the runner was started with.
    morf_io::restore_ignored_signals();
    let args: Vec<String> = std::env::args().skip(1).collect();
    match run(&args) {
        Ok(true) => ExitCode::SUCCESS,
        Ok(false) => ExitCode::FAILURE,
        Err(error) => {
            eprintln!("morf_dev: {error}");
            ExitCode::FAILURE
        }
    }
}

fn run(args: &[String]) -> Result<bool, String> {
    let Some(cmd) = args.first().map(String::as_str) else {
        return Err(
            "usage: morf_dev <types DIR | check FILE | test SPEC... | lua FILE>".to_owned(),
        );
    };
    match cmd {
        "types" => {
            let dir = args.get(1).ok_or("types wants an output directory")?;
            write_type_defs(dir)?;
            Ok(true)
        }
        "check" => {
            let file = args
                .iter()
                .skip(1)
                .find(|a| !a.starts_with('-'))
                .ok_or("check wants a Lua file")?;
            let report = check_file(file, TestOptions::default());
            for err in &report.errors {
                eprintln!("error: {err}");
            }
            for warn in &report.warnings {
                eprintln!("warn: {warn}");
            }
            Ok(report.is_ok())
        }
        "test" => {
            let files: Vec<PathBuf> = args
                .iter()
                .skip(1)
                .filter(|a| !a.starts_with('-'))
                .map(PathBuf::from)
                .collect();
            let options = SpecOptions {
                no_dbus: args.iter().any(|a| a == "--no-dbus"),
                ..SpecOptions::default()
            };
            run_tap(&files, &options, &mut io::stdout().lock()).map_err(|error| error.to_string())
        }
        "lua" => {
            let file = args.get(1).ok_or("lua wants a Lua file")?;
            println!("{}", run_kit_lua_file(file)?);
            Ok(true)
        }
        other => Err(format!("unknown subcommand `{other}`")),
    }
}

/// Runs every spec file and writes TAP to `out`: a `# path` line before
/// each file's cases, a file that did not load as one failed case, then the
/// plan and a `# P passed, F failed, S skipped in T s` summary. True when
/// nothing failed.
fn run_tap(files: &[PathBuf], options: &SpecOptions, out: &mut impl Write) -> io::Result<bool> {
    let started = Instant::now();
    writeln!(out, "TAP version 13")?;
    let (mut count, mut passed, mut failed, mut skipped) = (0, 0, 0, 0);
    for file in files {
        writeln!(out, "# {}", file.display())?;
        let report = run_lua_spec(file, options).unwrap_or_else(|error| SpecReport {
            failed: 1,
            failures: vec![format!("{} did not run: {error}", file.display())],
            ..SpecReport::default()
        });
        for case in &report.cases {
            count += 1;
            match &case.skip {
                Some(why) => writeln!(out, "ok {count} - {} # SKIP {why}", case.name)?,
                None if case.passed => writeln!(out, "ok {count} - {}", case.name)?,
                None => writeln!(out, "not ok {count} - {}", case.name)?,
            }
            for line in case.diagnostics.iter().flat_map(|d| d.lines()) {
                writeln!(out, "#   {line}")?;
            }
        }
        let listed = report
            .cases
            .iter()
            .filter(|case| case.skip.is_none() && !case.passed)
            .count();
        for failure in report.failures.iter().skip(listed) {
            count += 1;
            let mut lines = failure.lines();
            writeln!(out, "not ok {count} - {}", lines.next().unwrap_or_default())?;
            for line in lines {
                writeln!(out, "#   {line}")?;
            }
        }
        passed += report.passed;
        failed += report.failed;
        skipped += report.skipped;
        out.flush()?;
    }
    writeln!(out, "1..{count}")?;
    writeln!(
        out,
        "# {passed} passed, {failed} failed, {skipped} skipped in {:.2} s",
        started.elapsed().as_secs_f64()
    )?;
    Ok(failed == 0)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_prints_every_case_and_a_summary() {
        let dir = std::env::temp_dir().join(format!("morf-dev-tap-{}", std::process::id()));
        std::fs::create_dir_all(&dir).expect("scratch folder");
        let broken = dir.join("broken_spec.lua");
        let cases = dir.join("cases_spec.lua");
        std::fs::write(&broken, "error(\"broken on purpose\")\n").expect("broken spec");
        std::fs::write(
            &cases,
            r#"local test = morf.test
test.it("adds up", function() test.eq(1 + 1, 2) end)
test.it("does not", function() test.eq(1 + 1, 3) end)
test.skip("waits", "not yet")
"#,
        )
        .expect("cases spec");

        let mut out = Vec::new();
        let ok = run_tap(&[broken, cases], &SpecOptions::default(), &mut out).expect("tap");
        let _ = std::fs::remove_dir_all(&dir);
        let tap = String::from_utf8_lossy(&out);
        let lines: Vec<&str> = tap.lines().collect();

        assert!(!ok, "a failure fails the run:\n{tap}");
        assert_eq!(lines.first(), Some(&"TAP version 13"), "{tap}");
        assert!(
            lines
                .iter()
                .any(|line| line.starts_with("not ok 1 - ") && line.contains("did not load")),
            "a spec that does not load is a failed case:\n{tap}"
        );
        for expected in [
            "ok 2 - adds up",
            "not ok 3 - does not",
            "ok 4 - waits # SKIP not yet",
            "1..4",
        ] {
            assert!(lines.contains(&expected), "missing {expected:?}:\n{tap}");
        }
        let summary = lines.last().copied().unwrap_or_default();
        assert!(
            summary.starts_with("# 1 passed, 2 failed, 1 skipped in "),
            "summary {summary:?}:\n{tap}"
        );
    }
}
