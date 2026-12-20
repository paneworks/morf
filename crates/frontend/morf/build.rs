//! Packs `library/` (widget kit, skins, and bundled skin fonts) into a
//! compressed archive embedded inside the `morf` crate when `embed-library`
//! is enabled.

use std::env;
use std::fs;
use std::io::Write;
use std::path::{Path, PathBuf};

use flate2::Compression;
use flate2::write::GzEncoder;

fn main() {
    let out_dir = PathBuf::from(env::var("OUT_DIR").expect("OUT_DIR missing"));
    let out_file = out_dir.join("library.bin");
    let hash_file = out_dir.join("library.hash");

    if env::var_os("CARGO_FEATURE_EMBED_LIBRARY").is_none() {
        fs::write(&out_file, []).expect("write empty library.bin");
        fs::write(&hash_file, "0").expect("write empty library.hash");
        return;
    }

    let manifest_dir = PathBuf::from(env::var("CARGO_MANIFEST_DIR").expect("CARGO_MANIFEST_DIR"));
    let lib_root = manifest_dir
        .join("../../../library")
        .canonicalize()
        .expect("could not locate workspace library/ directory");

    println!("cargo:rerun-if-changed={}", lib_root.display());

    let mut files = Vec::new();
    collect_files(&lib_root, &lib_root, &mut files);
    files.sort();

    let mut raw = Vec::new();
    for rel in &files {
        let abs = lib_root.join(rel);
        println!("cargo:rerun-if-changed={}", abs.display());
        let rel_str = rel.to_string_lossy().replace('\\', "/");
        let data = fs::read(&abs).unwrap_or_else(|e| panic!("read {}: {e}", abs.display()));
        raw.extend_from_slice(&(rel_str.len() as u32).to_le_bytes());
        raw.extend_from_slice(rel_str.as_bytes());
        raw.extend_from_slice(&(data.len() as u32).to_le_bytes());
        raw.extend_from_slice(&data);
    }

    let hash = fnv1a64(&raw);
    let mut encoder = GzEncoder::new(Vec::new(), Compression::best());
    encoder.write_all(&raw).expect("compress library archive");
    let compressed = encoder.finish().expect("finish gzip");

    fs::write(&out_file, compressed).expect("write library.bin");
    fs::write(&hash_file, format!("{hash:016x}")).expect("write library.hash");
}

fn collect_files(root: &Path, dir: &Path, out: &mut Vec<PathBuf>) {
    let Ok(entries) = fs::read_dir(dir) else {
        return;
    };
    for entry in entries.flatten() {
        let path = entry.path();
        let rel = path.strip_prefix(root).expect("relative path");
        if should_skip(rel) {
            continue;
        }
        if path.is_dir() {
            collect_files(root, &path, out);
        } else if path.is_file() {
            out.push(rel.to_path_buf());
        }
    }
}

fn should_skip(rel: &Path) -> bool {
    let mut comps = rel.components();
    let Some(first) = comps.next() else {
        return true;
    };
    let name = first.as_os_str().to_string_lossy();
    if !matches!(name.as_ref(), "lib" | "skins") {
        return true;
    }
    if name == "lib" && comps.next().is_some_and(|c| c.as_os_str() == "testing") {
        return true;
    }
    false
}

fn fnv1a64(bytes: &[u8]) -> u64 {
    let mut h: u64 = 0xcbf2_9ce4_8422_2325;
    for &b in bytes {
        h ^= u64::from(b);
        h = h.wrapping_mul(0x0100_0000_01b3);
    }
    h
}
