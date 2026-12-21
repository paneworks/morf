//! The skins page (`examples/apps/skins`) as a windowed application: the
//! shipped skins side by side, restyling live as one, a scheme or a hue is
//! picked, starting in the skin given or the appearance's.
//!
//! Run with:
//!   `cargo run --release -p morf --example skins`
//!   `cargo run --release -p morf --example skins -- pixel`

use std::path::PathBuf;

use morf::App;

fn main() -> Result<(), String> {
    let app = PathBuf::from(env!("CARGO_MANIFEST_DIR"))
        .join("../../../examples/apps/skins/app.lua")
        .canonicalize()
        .map_err(|error| format!("skins: {error}"))?;
    let mut skins = App::new().ui_file(app);
    if let Some(skin) = std::env::args().nth(1) {
        skins = skins.skin(skin);
    }
    skins.run()
}
