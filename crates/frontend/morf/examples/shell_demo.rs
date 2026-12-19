//! Minimal Wayland layer-shell top bar built with `morf::Shell`.
//!
//! Run with: `cargo run -p morf --example shell_demo`

use std::time::{Duration, SystemTime, UNIX_EPOCH};

use morf::Shell;

fn utc_hms() -> String {
    let secs = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .unwrap_or_default()
        .as_secs();
    let h = (secs / 3600) % 24;
    let m = (secs / 60) % 60;
    let s = secs % 60;
    format!("{h:02}:{m:02}:{s:02} UTC")
}

fn main() -> Result<(), Box<dyn std::error::Error>> {
    Shell::new()
        .namespace("morf-demo")
        .instance("bar")
        .skin("adwaita")
        .variant("dark")
        .ui_source(include_str!("shell_demo.lua"))
        .signal("shell.clock", utc_hms())
        .module("shell_sys", |m| {
            m.fn0("hostname", || {
                std::env::var("HOSTNAME").unwrap_or_else(|_| "morf-shell".to_owned())
            });
        })
        .on_start(|handle| {
            std::thread::spawn(move || {
                loop {
                    std::thread::sleep(Duration::from_secs(1));
                    handle.set("shell.clock", utc_hms());
                }
            });
        })
        .run()?;
    Ok(())
}
