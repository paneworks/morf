//! The fonts every text system draws from: the system's, those on
//! `MORF_FONT_PATH`, and those a program adds.

use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicUsize, Ordering};
use std::sync::{Mutex, OnceLock, PoisonError};

use cosmic_text::FontSystem;
use cosmic_text::fontdb::Database;

use crate::configure_generic_families;

/// Font files and folders a program added, in the order given.
static ADDED: Mutex<Vec<PathBuf>> = Mutex::new(Vec::new());
/// How many of `ADDED` the shared database was built with.
static BUILT_WITH: AtomicUsize = AtomicUsize::new(0);

/// Adds font files or folders to the ones every text system draws from.
///
/// A path added after the shared database was built is loaded into each
/// text system made from then on.
pub fn add_font_paths(paths: impl IntoIterator<Item = PathBuf>) {
    let mut added = ADDED.lock().unwrap_or_else(PoisonError::into_inner);
    for path in paths {
        if !added.contains(&path) {
            added.push(path);
        }
    }
}

fn load(database: &mut Database, path: &Path) {
    if path.is_dir() {
        database.load_fonts_dir(path);
    } else {
        let _ = database.load_font_file(path);
    }
}

pub(crate) fn system_database() -> &'static (String, Database) {
    static SCANNED: OnceLock<(String, Database)> = OnceLock::new();
    SCANNED.get_or_init(|| {
        let mut fonts = FontSystem::new();
        let added = ADDED.lock().unwrap_or_else(PoisonError::into_inner);
        for path in morf_value::env::paths("MORF_FONT_PATH")
            .iter()
            .chain(added.iter())
        {
            load(fonts.db_mut(), path);
        }
        BUILT_WITH.store(added.len(), Ordering::Release);
        drop(added);
        configure_generic_families(&mut fonts);
        fonts.into_locale_and_db()
    })
}

pub(crate) fn system_fonts() -> FontSystem {
    let (locale, database) = system_database();
    let mut database = database.clone();
    let added = ADDED.lock().unwrap_or_else(PoisonError::into_inner);
    let built = BUILT_WITH.load(Ordering::Acquire).min(added.len());
    for path in &added[built..] {
        load(&mut database, path);
    }
    FontSystem::new_with_locale_and_db(locale.clone(), database)
}
