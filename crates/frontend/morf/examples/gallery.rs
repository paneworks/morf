//! The Adwaita gallery (`examples/apps/adwaita`) as a windowed application:
//! the kit's libadwaita widgets page for page, with a switch in the page
//! header that restyles the window in another skin live.
//!
//! Run with:
//!   `cargo run --release -p morf --example gallery`
//!   `cargo run --release -p morf --example gallery -- adwaita`

use std::path::PathBuf;

use morf::App;

fn main() -> Result<(), String> {
    let app = PathBuf::from(env!("CARGO_MANIFEST_DIR"))
        .join("../../../examples/apps/adwaita/app.lua")
        .canonicalize()
        .map_err(|error| format!("gallery: {error}"))?;
    let mut gallery = App::new().ui_file(app);
    if let Some(skin) = std::env::args().nth(1) {
        gallery = gallery.skin(skin);
    }
    gallery.run()
}
