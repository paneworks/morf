//! ChillPill (`examples/shells/chillpill`), the pill bar for Hyprland, as a
//! desktop shell: the pill, its panels, notifications and OSD on every output.
//!
//! Run with:
//!   `cargo run --release -p morf --example chillpill`
//! Call one of its IPC verbs on the running shell (to bind to keys):
//!   `cargo run --release -p morf --example chillpill -- launcher`

use std::path::PathBuf;

use morf::{IpcClient, Shell, Value};

const NAMESPACE: &str = "chillpill";

fn main() -> Result<(), String> {
    let mut args = std::env::args().skip(1);
    if let Some(verb) = args.next() {
        let reply =
            IpcClient::for_namespace(NAMESPACE).call(&verb, args.map(Value::String).collect())?;
        for value in reply {
            println!("{}", value.to_json());
        }
        return Ok(());
    }
    let init = PathBuf::from(env!("CARGO_MANIFEST_DIR"))
        .join("../../../examples/shells/chillpill/shell/init.lua")
        .canonicalize()
        .map_err(|error| format!("chillpill: {error}"))?;
    Shell::new().namespace(NAMESPACE).ui_file(init).run()
}
