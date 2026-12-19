//! Sandboxed execution of morf configuration code.

// Each `api/` area keeps its main table in a file named for it
// (`api/color/color.rs`), as PLAN.md lays the binding out.
#![allow(clippy::module_inception)]

mod api;
mod runtime;
mod value;
mod vm;

pub use self::runtime::keys;
pub use self::vm::arguments;
pub use self::vm::config::cover::{CoverLayout, CoverPose};
pub use self::vm::config::reload_band::{BandLayout, ReloadFailure};
pub use self::vm::profile;
pub use self::vm::state_cell::{StateRef, StateRefMut};

pub use self::api::input::focus::FocusReason;
pub use self::api::io::broadcast::set_shell_socket;
#[cfg(feature = "kit")]
pub use self::api::kit::register as register_kit;
pub use self::runtime::events::*;
pub use self::runtime::host_types::*;
pub use self::runtime::layout::SettledLayout;
pub use self::runtime::resources::ResourceCounts;
pub use self::runtime::session_lock::SessionLockState;
pub use self::runtime::text_inputs::KeyModifiers;
pub use self::runtime::wake::{ClockPrecision, DeadlineCause};
pub use self::vm::config::PermissionMode;
pub use self::vm::extensions::{
    DynamicExtension, Extension, ExtensionGuard, NodesRemoved, Poller, PollerGuard,
    register_dynamic_extension, register_extension, register_poller,
};
pub use self::vm::harness::HostFunction;
pub use self::vm::loader::{project_library, runtimepath_roots};
pub use self::vm::permissions::{
    APPROVALS_FILE, Approval, Approvals, Declaration, GATED_GROUPS, Grant, ModuleDeclaration,
    ModuleKind, ModuleTree, Origin, PERMISSION_GROUPS, SERVICE_CATALOG, ServiceEntry,
    canonical as canonical_path, engine_library, fingerprint as module_fingerprint, manifest_path,
    unknown_service,
};
pub use self::vm::types::*;
pub use self::vm::types_gen::generate_types;
pub use morf_runtime::shared::{get as get_shared, set as set_shared};
pub use morf_value::IpcValue;

#[cfg(test)]
mod internal_tests;
