//! Dev helper example replacing legacy `morf-cli` for `tools/docs_check.py`:
//! supports `types <dir>`, `check <file>`, and `test <spec...>`.

use std::path::PathBuf;
use std::process::ExitCode;

use morf::testing::{SpecOptions, TestOptions, check_file, run_lua_spec, write_type_defs};

fn main() -> ExitCode {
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
        return Err("usage: morf_dev <types DIR | check FILE | test SPEC...>".to_owned());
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
            let options = SpecOptions::default();
            let mut ok = true;
            for file in files {
                let report = run_lua_spec(&file, &options)?;
                if !report.is_ok() {
                    ok = false;
                    for failure in &report.failures {
                        eprintln!("{failure}");
                    }
                }
            }
            Ok(ok)
        }
        other => Err(format!("unknown subcommand `{other}`")),
    }
}
