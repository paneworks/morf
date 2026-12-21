//! Unpacks the embedded Morf Lua library (widget kit + shipped skins) and
//! optional embedded application Lua modules into a content-addressed cache
//! directory so compiled Rust binaries can run standalone.

use std::env;
use std::fs::{self, File};
use std::io::{self, Read};
use std::os::unix::fs::MetadataExt;
use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicU64, Ordering};
use std::sync::{Mutex, PoisonError};

use flate2::read::GzDecoder;
use morf_host::process::socket_path::{private_dir, uid};

const ARCHIVE: &[u8] = include_bytes!(concat!(env!("OUT_DIR"), "/library.bin"));
const ARCHIVE_HASH: &str = include_str!(concat!(env!("OUT_DIR"), "/library.hash"));

/// The marker an entry is complete with, written last.
const READY: &str = ".ready";

/// The cache entries this process uses, each with its marker held under a
/// shared lock, so no other process's sweep removes them.
static HELD: Mutex<Vec<(PathBuf, File)>> = Mutex::new(Vec::new());

/// The number of the next fill in this process, part of its folder name.
static FILLS: AtomicU64 = AtomicU64::new(0);

/// Ensures the embedded `library/` tree is unpacked on disk and returns its path.
/// Returns `None` if the `embed-library` feature was disabled.
pub(crate) fn ensure_embedded_library() -> Result<Option<PathBuf>, String> {
    if ARCHIVE.is_empty() {
        return Ok(None);
    }
    install(&cache_root()?, "lib", ARCHIVE_HASH.trim(), |folder| {
        let mut decoder = GzDecoder::new(ARCHIVE);
        let mut raw = Vec::new();
        decoder
            .read_to_end(&mut raw)
            .map_err(|e| format!("failed to decompress embedded morf library: {e}"))?;
        let mut pos = 0;
        while pos < raw.len() {
            let rel = read_chunk(&raw, &mut pos)?;
            let data = read_chunk(&raw, &mut pos)?;
            let rel = std::str::from_utf8(rel).map_err(|e| format!("invalid archive path: {e}"))?;
            write_file(&folder.join(rel), data)?;
        }
        Ok(())
    })
    .map(Some)
}

/// Writes an embedded main UI script and any embedded Lua modules into a
/// content-addressed cache directory, returning the main script's path.
pub(crate) fn stage_embedded_ui(
    main_source: &[u8],
    modules: &[(String, Vec<u8>)],
) -> Result<PathBuf, String> {
    let mut hash: u64 = 0xcbf2_9ce4_8422_2325;
    hash_bytes(&mut hash, main_source);
    for (name, body) in modules {
        hash_bytes(&mut hash, name.as_bytes());
        hash_bytes(&mut hash, &[0]);
        hash_bytes(&mut hash, body);
    }
    let dir = install(&cache_root()?, "app", &format!("{hash:016x}"), |folder| {
        for (name, body) in modules {
            write_file(
                &folder.join(format!("{}.lua", name.replace('.', "/"))),
                body,
            )?;
        }
        write_file(&folder.join("app.lua"), main_source)
    })?;
    Ok(dir.join("app.lua"))
}

/// The font folders a module root carries: `root/fonts` and each
/// `root/skins/*/fonts`.
pub(crate) fn font_dirs(root: &Path) -> Vec<PathBuf> {
    let mut dirs = vec![root.join("fonts")];
    if let Ok(entries) = fs::read_dir(root.join("skins")) {
        dirs.extend(entries.flatten().map(|entry| entry.path().join("fonts")));
    }
    dirs.retain(|dir| dir.is_dir());
    dirs
}

/// The cache entry `<kind>-<hash>` under `root`, filled by `fill` in a
/// folder of its own and moved into place when it is not there yet. The
/// entry is held for the rest of the process, and every other entry of
/// `kind` that no process holds is removed.
fn install(
    root: &Path,
    kind: &str,
    hash: &str,
    fill: impl FnOnce(&Path) -> Result<(), String>,
) -> Result<PathBuf, String> {
    let dir = root.join(format!("{kind}-{hash}"));
    if !hold(&dir)? {
        let fill_id = FILLS.fetch_add(1, Ordering::Relaxed);
        let tmp = root.join(format!(
            "{kind}-{hash}.tmp-{}-{fill_id}",
            std::process::id()
        ));
        let _ = fs::remove_dir_all(&tmp);
        fs::create_dir(&tmp).map_err(|e| format!("could not create {}: {e}", tmp.display()))?;
        fill(&tmp)?;
        fs::write(tmp.join(READY), b"ok")
            .map_err(|e| format!("could not mark {} ready: {e}", tmp.display()))?;
        if fs::rename(&tmp, &dir).is_err() {
            if dir.join(READY).is_file() {
                let _ = fs::remove_dir_all(&tmp);
            } else {
                let _ = fs::remove_dir_all(&dir);
                fs::rename(&tmp, &dir)
                    .map_err(|e| format!("could not install {}: {e}", dir.display()))?;
            }
        }
        if !hold(&dir)? {
            return Err(format!("{} went away as it was installed", dir.display()));
        }
    }
    sweep(root, kind, &dir);
    Ok(dir)
}

/// Holds `dir`'s marker under a shared lock; false when `dir` is not ready.
fn hold(dir: &Path) -> Result<bool, String> {
    let mut held = HELD.lock().unwrap_or_else(PoisonError::into_inner);
    if held.iter().any(|(path, _)| path == dir) {
        return Ok(true);
    }
    let marker = dir.join(READY);
    let file = match File::open(&marker) {
        Ok(file) => file,
        Err(error) if error.kind() == io::ErrorKind::NotFound => return Ok(false),
        Err(error) => return Err(format!("could not open {}: {error}", marker.display())),
    };
    file.lock_shared()
        .map_err(|e| format!("could not lock {}: {e}", marker.display()))?;
    // A sweep may have removed the entry between the open and the lock.
    let same = match (fs::metadata(&marker), file.metadata()) {
        (Ok(now), Ok(opened)) => now.ino() == opened.ino() && now.dev() == opened.dev(),
        _ => false,
    };
    if same {
        held.push((dir.to_path_buf(), file));
    }
    Ok(same)
}

/// Removes the entries of `kind` other than `keep` that no process holds,
/// and those that never became ready.
fn sweep(root: &Path, kind: &str, keep: &Path) {
    let Ok(entries) = fs::read_dir(root) else {
        return;
    };
    let prefix = format!("{kind}-");
    for entry in entries.flatten() {
        let path = entry.path();
        let name = entry.file_name();
        let name = name.to_string_lossy();
        if path == keep || !name.starts_with(&prefix) || name.contains(".tmp-") {
            continue;
        }
        let unused = match File::open(path.join(READY)) {
            Ok(marker) => marker.try_lock().is_ok(),
            Err(error) => error.kind() == io::ErrorKind::NotFound,
        };
        if unused {
            let _ = fs::remove_dir_all(&path);
        }
    }
}

/// A folder only this user may enter, whose owner is checked: under
/// `$XDG_RUNTIME_DIR`, else in the temporary folder, named by the user.
fn cache_root() -> Result<PathBuf, String> {
    let root = match env::var_os("XDG_RUNTIME_DIR").filter(|dir| !dir.is_empty()) {
        Some(runtime) => PathBuf::from(runtime).join("morf-embed"),
        None => env::temp_dir().join(format!("morf-embed-{}", uid())),
    };
    private_dir(&root).map_err(|e| format!("could not use {}: {e}", root.display()))?;
    Ok(root)
}

fn write_file(dest: &Path, data: &[u8]) -> Result<(), String> {
    if let Some(parent) = dest.parent() {
        fs::create_dir_all(parent)
            .map_err(|e| format!("could not create {}: {e}", parent.display()))?;
    }
    fs::write(dest, data).map_err(|e| format!("could not write {}: {e}", dest.display()))
}

fn read_chunk<'a>(raw: &'a [u8], pos: &mut usize) -> Result<&'a [u8], String> {
    if *pos + 4 > raw.len() {
        return Err("truncated embedded library archive".to_owned());
    }
    let len = u32::from_le_bytes(raw[*pos..*pos + 4].try_into().unwrap()) as usize;
    *pos += 4;
    if *pos + len > raw.len() {
        return Err("truncated embedded library entry".to_owned());
    }
    let slice = &raw[*pos..*pos + len];
    *pos += len;
    Ok(slice)
}

fn hash_bytes(hash: &mut u64, bytes: &[u8]) {
    for &b in bytes {
        *hash ^= u64::from(b);
        *hash = hash.wrapping_mul(0x0100_0000_01b3);
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn entry(root: &Path, hash: &str) -> Result<PathBuf, String> {
        install(root, "app", hash, |folder| {
            write_file(&folder.join("app.lua"), hash.as_bytes())
        })
    }

    #[test]
    fn a_new_entry_removes_the_unheld_ones_of_its_kind_only() {
        let root = env::temp_dir().join(format!("morf-cache-test-{}", std::process::id()));
        let _ = fs::remove_dir_all(&root);
        private_dir(&root).unwrap();
        let held = entry(&root, "held").unwrap();
        let stale = root.join("app-stale");
        write_file(&stale.join(READY), b"ok").unwrap();
        let unfinished = root.join("app-unfinished");
        write_file(&unfinished.join("app.lua"), b"").unwrap();
        let library = root.join("lib-other");
        write_file(&library.join(READY), b"ok").unwrap();

        let fresh = entry(&root, "fresh").unwrap();

        assert_eq!(fs::read(fresh.join("app.lua")).unwrap(), b"fresh");
        assert!(
            held.join(READY).is_file(),
            "an entry this process holds stays"
        );
        assert!(!stale.exists() && !unfinished.exists());
        assert!(library.exists(), "another kind is left alone");
        let _ = fs::remove_dir_all(&root);
    }

    #[test]
    fn threads_filling_the_same_entry_do_not_collide() {
        let root = env::temp_dir().join(format!("morf-cache-race-{}", std::process::id()));
        let _ = fs::remove_dir_all(&root);
        private_dir(&root).unwrap();
        let fills: Vec<_> = (0..8)
            .map(|_| {
                let root = root.clone();
                std::thread::spawn(move || {
                    install(&root, "app", "same", |folder| {
                        for i in 0..64 {
                            write_file(&folder.join(format!("m{i}.lua")), b"x")?;
                        }
                        Ok(())
                    })
                })
            })
            .collect();
        for fill in fills {
            let dir = fill.join().unwrap().unwrap();
            assert!(dir.join("m63.lua").is_file());
        }
        let _ = fs::remove_dir_all(&root);
    }

    #[test]
    fn the_cache_folder_is_private_to_this_user() {
        let root = cache_root().unwrap();
        let metadata = fs::symlink_metadata(&root).unwrap();
        assert!(metadata.is_dir());
        assert_eq!(metadata.uid(), uid());
        assert_eq!(metadata.mode() & 0o077, 0);
    }
}
