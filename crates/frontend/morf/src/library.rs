//! Unpacks the embedded Morf Lua library (widget kit + shipped skins) and
//! optional embedded application Lua modules into a content-addressed cache
//! directory so compiled Rust binaries can run standalone.

use std::env;
use std::fs;
use std::io::Read;
use std::path::{Path, PathBuf};
use std::sync::Mutex;

use flate2::read::GzDecoder;

static ENV_LOCK: Mutex<()> = Mutex::new(());

const ARCHIVE: &[u8] = include_bytes!(concat!(env!("OUT_DIR"), "/library.bin"));
const ARCHIVE_HASH: &str = include_str!(concat!(env!("OUT_DIR"), "/library.hash"));

/// Ensures the embedded `library/` tree is unpacked on disk and returns its path.
/// Returns `None` if the `embed-library` feature was disabled.
pub(crate) fn ensure_embedded_library() -> Result<Option<PathBuf>, String> {
    if ARCHIVE.is_empty() {
        return Ok(None);
    }
    let dir = cache_root().join(format!("lib-{}", ARCHIVE_HASH.trim()));
    let marker = dir.join(".ready");
    if marker.is_file() {
        return Ok(Some(dir));
    }

    let mut decoder = GzDecoder::new(ARCHIVE);
    let mut raw = Vec::new();
    decoder
        .read_to_end(&mut raw)
        .map_err(|e| format!("failed to decompress embedded morf library: {e}"))?;

    let tmp = dir.with_extension(format!("tmp-{}", std::process::id()));
    let _ = fs::remove_dir_all(&tmp);
    fs::create_dir_all(&tmp).map_err(|e| format!("could not create {}: {e}", tmp.display()))?;

    let mut pos = 0;
    while pos < raw.len() {
        let rel = read_chunk(&raw, &mut pos)?;
        let data = read_chunk(&raw, &mut pos)?;
        let rel_str = std::str::from_utf8(rel).map_err(|e| format!("invalid archive path: {e}"))?;
        let dest = tmp.join(rel_str);
        if let Some(parent) = dest.parent() {
            fs::create_dir_all(parent)
                .map_err(|e| format!("could not create {}: {e}", parent.display()))?;
        }
        fs::write(&dest, data).map_err(|e| format!("could not write {}: {e}", dest.display()))?;
    }
    fs::write(tmp.join(".ready"), b"ok")
        .map_err(|e| format!("could not mark embedded library ready: {e}"))?;

    if fs::rename(&tmp, &dir).is_err() {
        if marker.is_file() {
            let _ = fs::remove_dir_all(&tmp);
        } else {
            let _ = fs::remove_dir_all(&dir);
            fs::rename(&tmp, &dir)
                .map_err(|e| format!("could not install {}: {e}", dir.display()))?;
        }
    }
    Ok(Some(dir))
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

    let dir = cache_root().join(format!("app-{hash:016x}"));
    let main_path = dir.join("app.lua");
    if main_path.is_file() {
        return Ok(main_path);
    }

    fs::create_dir_all(&dir).map_err(|e| format!("could not create {}: {e}", dir.display()))?;
    for (name, body) in modules {
        let rel = format!("{}.lua", name.replace('.', "/"));
        let dest = dir.join(rel);
        if let Some(parent) = dest.parent() {
            fs::create_dir_all(parent)
                .map_err(|e| format!("could not create {}: {e}", parent.display()))?;
        }
        fs::write(&dest, body).map_err(|e| format!("could not write {}: {e}", dest.display()))?;
    }
    fs::write(&main_path, main_source)
        .map_err(|e| format!("could not write {}: {e}", main_path.display()))?;
    Ok(main_path)
}

/// Prepends `path` to an environment path list (`MORF_RUNTIME_PATH` or `MORF_FONT_PATH`).
pub(crate) fn prepend_env_path(var: &str, entry: &Path) {
    let _guard = ENV_LOCK.lock().unwrap_or_else(|e| e.into_inner());
    let mut paths = vec![entry.to_path_buf()];
    if let Some(existing) = env::var_os(var) {
        for p in env::split_paths(&existing) {
            if p != entry {
                paths.push(p);
            }
        }
    }
    if let Ok(joined) = env::join_paths(&paths) {
        // SAFETY: serialized by ENV_LOCK before layout/font readers run.
        unsafe { env::set_var(var, joined) };
    }
}

/// Registers `root/fonts` (when present) and skin font folders under `root/skins/*/fonts`.
pub(crate) fn carry_fonts(root: &Path) {
    let fonts = root.join("fonts");
    if fonts.is_dir() {
        prepend_env_path("MORF_FONT_PATH", &fonts);
    }
    carry_skin_fonts(root);
}

/// Registers skin font folders found under `lib_root/skins/*/fonts`.
pub(crate) fn carry_skin_fonts(lib_root: &Path) {
    let skins = lib_root.join("skins");
    let Ok(entries) = fs::read_dir(&skins) else {
        return;
    };
    for entry in entries.flatten() {
        let fonts = entry.path().join("fonts");
        if fonts.is_dir() {
            prepend_env_path("MORF_FONT_PATH", &fonts);
        }
    }
}

fn cache_root() -> PathBuf {
    if let Some(runtime) = env::var_os("XDG_RUNTIME_DIR") {
        PathBuf::from(runtime).join("morf")
    } else {
        env::temp_dir().join(format!("morf-embed-{}", std::process::id()))
    }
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
