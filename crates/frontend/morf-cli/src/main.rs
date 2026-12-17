//! The `morf` command line: parsing it, and the runners -- `morf` and its
//! parts (shell, lock, greet), `app`, `check`, `render`, `test`, `bundle`,
//! `ipc`, `log`, `kill`. Running a configuration is morf-host's.

use std::process::ExitCode;

#[macro_use]
mod stdout;
mod approve;
mod bundle;
mod commands;
mod config;
mod docs;
mod permission_words;
mod runner_args;
mod runners;
mod skin_check;
mod test_host;
mod test_runner;

use config::*;

fn main() -> ExitCode {
    // First, so a fault anywhere after this line leaves something to read.
    morf_host::process::crash::install();
    // SAFETY: nothing has started a thread yet.
    unsafe { morf_host::process::prepare_environment() };
    // Programs it starts get default signals, whatever morf was started with.
    morf_io::restore_ignored_signals();
    // The direction a layout with none of its own takes: the locale's, or
    // MORF_DIRECTION (ltr, rtl) for a run.
    morf_scene::set_default_rtl(match morf_value::env::var("MORF_DIRECTION").as_deref() {
        Some("rtl") => true,
        Some("ltr") => false,
        _ => morf_scene::locale_rtl_from_env(),
    });
    // The widget archetypes, for every runtime this process makes.
    #[cfg(feature = "kit")]
    morf_lua::register_kit();
    match run() {
        Ok(()) => ExitCode::SUCCESS,
        Err(error) => {
            eprintln!("morf: {error}");
            ExitCode::FAILURE
        }
    }
}

#[cfg(test)]
mod tests;
