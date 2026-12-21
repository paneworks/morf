//! The editor (`examples/apps/editor`) as a windowed application: a dock of
//! a file tree, node graph and whiteboard canvases, a map and a log, under a
//! toolbar of canvas tools, in the skin given or the appearance's.
//!
//! Run with:
//!   `cargo run --release -p morf --example editor`
//!   `cargo run --release -p morf --example editor -- pixel`

use std::path::PathBuf;

use morf::App;

fn main() -> Result<(), String> {
    let app = PathBuf::from(env!("CARGO_MANIFEST_DIR"))
        .join("../../../examples/apps/editor/app.lua")
        .canonicalize()
        .map_err(|error| format!("editor: {error}"))?;
    let mut editor = App::new().ui_file(app);
    if let Some(skin) = std::env::args().nth(1) {
        editor = editor.skin(skin);
    }
    editor.run()
}
