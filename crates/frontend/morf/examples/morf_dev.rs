//! Dev helper example replacing legacy `morf-cli` for `tools/docs_check.py`:
//! supports `types <dir>`, `check <file>`, `test [--no-dbus] <spec...>` (TAP on
//! stdout), and `lua <file>` (prints the string the file returns, run with
//! the kit).

use std::path::PathBuf;
use std::process::ExitCode;

use morf::testing::{
    SpecOptions, TestOptions, check_file, run_kit_lua_file, run_lua_spec, write_type_defs,
};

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
            let mut ok = true;
            let mut count = 0;
            for file in files {
                let report = run_lua_spec(&file, &options)?;
                for case in &report.cases {
                    count += 1;
                    match &case.skip {
                        Some(why) => println!("ok {count} - {} # SKIP {why}", case.name),
                        None if case.passed => println!("ok {count} - {}", case.name),
                        None => println!("not ok {count} - {}", case.name),
                    }
                    for line in case.diagnostics.iter().flat_map(|d| d.lines()) {
                        println!("#   {line}");
                    }
                }
                if !report.is_ok() {
                    ok = false;
                    for failure in &report.failures {
                        eprintln!("{failure}");
                    }
                }
            }
            println!("1..{count}");
            Ok(ok)
        }
        "lua" => {
            let file = args.get(1).ok_or("lua wants a Lua file")?;
            println!("{}", run_kit_lua_file(file)?);
            Ok(true)
        }
        other => Err(format!("unknown subcommand `{other}`")),
    }
}
