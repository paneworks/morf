//! The settings application (`examples/apps/settings`) as a windowed
//! application: a sidebar of sections beside their pages of preference
//! rows, a drawer when narrow, in the skin given or the appearance's.
//!
//! Run with:
//!   `cargo run --release -p morf --example settings`
//!   `cargo run --release -p morf --example settings -- pixel`

use std::path::PathBuf;

use morf::App;

fn main() -> Result<(), String> {
    let app = PathBuf::from(env!("CARGO_MANIFEST_DIR"))
        .join("../../../examples/apps/settings/app.lua")
        .canonicalize()
        .map_err(|error| format!("settings: {error}"))?;
    let mut settings = App::new().ui_file(app);
    if let Some(skin) = std::env::args().nth(1) {
        settings = settings.skin(skin);
    }
    settings.run()
}
