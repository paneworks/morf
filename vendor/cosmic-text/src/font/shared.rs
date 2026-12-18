use alloc::sync::Arc;
use std::path::PathBuf;
use std::sync::{OnceLock, RwLock};

use crate::{Font, HashMap};

#[derive(Clone, Eq, Hash, PartialEq)]
pub(crate) enum SharedFaceKey {
    File(fontdb::ID, fontdb::Weight, u32, PathBuf),
    Binary(fontdb::ID, fontdb::Weight, u32, usize),
}

type CacheMap = HashMap<SharedFaceKey, Option<Arc<Font>>>;

fn cache() -> &'static RwLock<CacheMap> {
    static CACHE: OnceLock<RwLock<CacheMap>> = OnceLock::new();
    CACHE.get_or_init(|| RwLock::new(HashMap::default()))
}

pub(crate) fn face_key(
    db: &fontdb::Database,
    id: fontdb::ID,
    weight: fontdb::Weight,
) -> Option<SharedFaceKey> {
    let info = db.face(id)?;
    match &info.source {
        fontdb::Source::File(path) | fontdb::Source::SharedFile(path, _) => {
            Some(SharedFaceKey::File(id, weight, info.index, path.clone()))
        }
        fontdb::Source::Binary(data) => {
            let ptr = Arc::as_ptr(data) as *const () as usize;
            Some(SharedFaceKey::Binary(id, weight, info.index, ptr))
        }
    }
}

pub(crate) fn get(key: &SharedFaceKey) -> Option<Option<Arc<Font>>> {
    cache().read().ok()?.get(key).cloned()
}

pub(crate) fn insert(key: SharedFaceKey, font: Option<Arc<Font>>) {
    if let Ok(mut map) = cache().write() {
        map.entry(key).or_insert(font);
    }
}
