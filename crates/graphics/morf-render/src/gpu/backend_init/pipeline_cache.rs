//! Disk-backed persistence for `wgpu::PipelineCache`.

use std::fs;
use std::path::{Path, PathBuf};
use std::sync::Mutex;
use std::sync::atomic::{AtomicU64, Ordering};

const MAX_CACHE_BYTES: u64 = 64 * 1024 * 1024;
static TMP_COUNTER: AtomicU64 = AtomicU64::new(0);

/// Wraps a `wgpu::PipelineCache` with atomic disk load and save.
pub(crate) struct DiskPipelineCache {
    cache: wgpu::PipelineCache,
    path: Option<PathBuf>,
    saved_hash: Mutex<Option<(usize, u64)>>,
}

impl DiskPipelineCache {
    /// Creates a pipeline cache seeded from disk when available and enabled.
    pub(crate) fn open(device: &wgpu::Device, info: &wgpu::AdapterInfo) -> Option<Self> {
        if !device.features().contains(wgpu::Features::PIPELINE_CACHE) {
            return None;
        }
        let path = cache_file_path(info);
        let initial = path.as_deref().and_then(read_cache_file);
        let initial_stamp = initial
            .as_deref()
            .map(|bytes| (bytes.len(), fnv1a_64(bytes)));
        let cache = unsafe {
            device.create_pipeline_cache(&wgpu::PipelineCacheDescriptor {
                label: Some("morf pipeline cache"),
                data: initial.as_deref(),
                fallback: true,
            })
        };
        Some(Self {
            cache,
            path,
            saved_hash: Mutex::new(initial_stamp),
        })
    }

    pub(crate) fn as_wgpu(&self) -> &wgpu::PipelineCache {
        &self.cache
    }

    /// Writes updated driver cache bytes to disk via temp file and atomic rename.
    pub(crate) fn flush(&self) {
        let Some(path) = self.path.as_deref() else {
            return;
        };
        let Some(bytes) = self.cache.get_data() else {
            return;
        };
        if bytes.is_empty() {
            return;
        }
        let stamp = (bytes.len(), fnv1a_64(&bytes));
        let mut guard = self
            .saved_hash
            .lock()
            .unwrap_or_else(std::sync::PoisonError::into_inner);
        if *guard == Some(stamp) {
            return;
        }
        if write_atomic(path, &bytes).is_ok() {
            *guard = Some(stamp);
        }
    }
}

impl Drop for DiskPipelineCache {
    fn drop(&mut self) {
        self.flush();
    }
}

fn cache_disabled() -> bool {
    std::env::var_os("MORF_NO_PIPELINE_CACHE")
        .is_some_and(|value| !value.is_empty() && value != "0")
}

fn cache_root() -> Option<PathBuf> {
    if cache_disabled() {
        return None;
    }
    if let Some(dir) = std::env::var_os("XDG_CACHE_HOME").filter(|v| !v.is_empty()) {
        return Some(PathBuf::from(dir).join("morf").join("pipeline_cache"));
    }
    let home = std::env::var_os("HOME").filter(|v| !v.is_empty())?;
    Some(
        PathBuf::from(home)
            .join(".cache")
            .join("morf")
            .join("pipeline_cache"),
    )
}

pub(crate) fn cache_file_path(info: &wgpu::AdapterInfo) -> Option<PathBuf> {
    let dir = cache_root()?;
    let driver_hash = driver_fingerprint(info);
    Some(dir.join(format!(
        "{:04x}-{:04x}-{driver_hash:016x}.bin",
        info.vendor, info.device
    )))
}

fn driver_fingerprint(info: &wgpu::AdapterInfo) -> u64 {
    driver_fingerprint_parts(&info.driver, &info.driver_info, &info.name, info.backend)
}

fn driver_fingerprint_parts(
    driver: &str,
    driver_info: &str,
    name: &str,
    backend: wgpu::Backend,
) -> u64 {
    let mut hash = 0xcbf2_9ce4_8422_2325u64;
    for part in [
        driver.as_bytes(),
        driver_info.as_bytes(),
        name.as_bytes(),
        &[backend as u8],
    ] {
        hash = fnv1a_step(hash, part);
        hash = fnv1a_step(hash, &[0xff]);
    }
    hash
}

fn fnv1a_64(bytes: &[u8]) -> u64 {
    fnv1a_step(0xcbf2_9ce4_8422_2325u64, bytes)
}

fn fnv1a_step(mut hash: u64, bytes: &[u8]) -> u64 {
    for &byte in bytes {
        hash ^= u64::from(byte);
        hash = hash.wrapping_mul(0x0000_0100_0000_01b3);
    }
    hash
}

fn read_cache_file(path: &Path) -> Option<Vec<u8>> {
    let meta = fs::metadata(path).ok()?;
    if !meta.is_file() || meta.len() == 0 || meta.len() > MAX_CACHE_BYTES {
        return None;
    }
    fs::read(path).ok()
}

fn write_atomic(path: &Path, bytes: &[u8]) -> std::io::Result<()> {
    let parent = path.parent().ok_or_else(|| {
        std::io::Error::new(std::io::ErrorKind::InvalidInput, "cache path has no parent")
    })?;
    fs::create_dir_all(parent)?;
    let name = path
        .file_name()
        .and_then(|n| n.to_str())
        .unwrap_or("cache.bin");
    let seq = TMP_COUNTER.fetch_add(1, Ordering::Relaxed);
    let tmp = parent.join(format!(".{name}.{}.{seq}.tmp", std::process::id()));
    if let Err(error) = fs::write(&tmp, bytes) {
        let _ = fs::remove_file(&tmp);
        return Err(error);
    }
    if let Err(error) = fs::rename(&tmp, path) {
        let _ = fs::remove_file(&tmp);
        return Err(error);
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn write_atomic_creates_and_replaces_file() {
        let dir = std::env::temp_dir().join(format!(
            "morf-pipeline-cache-test-{}-{}",
            std::process::id(),
            TMP_COUNTER.fetch_add(1, Ordering::Relaxed)
        ));
        let path = dir.join("nested").join("cache.bin");
        write_atomic(&path, b"first").expect("initial atomic write");
        assert_eq!(read_cache_file(&path).as_deref(), Some(&b"first"[..]));
        write_atomic(&path, b"second-data").expect("replacement atomic write");
        assert_eq!(read_cache_file(&path).as_deref(), Some(&b"second-data"[..]));
        let _ = fs::remove_dir_all(&dir);
    }

    #[test]
    fn driver_fingerprint_distinguishes_drivers() {
        let a = driver_fingerprint_parts("NVIDIA", "550.0", "GPU", wgpu::Backend::Vulkan);
        let b = driver_fingerprint_parts("NVIDIA", "555.0", "GPU", wgpu::Backend::Vulkan);
        assert_ne!(a, b);
    }
}
