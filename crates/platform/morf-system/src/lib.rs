//! Native system services for morf.

/// AppStream metainfo: an application's about fields.
pub mod appstream;
/// XDG desktop entries: parsing, discovery, lookup, launching.
pub mod desktop_entries;
mod greetd;
mod greetd_conversation;
/// Hierarchical menu models (a tray's, an application's).
pub mod menu;
mod pam;
mod pam_conversation;
pub mod prefers;
mod status_notifier;
mod udev;
mod xkb;

pub use greetd::{AuthMessageType, GreetdClient, GreetdError, GreetdResponse};
pub use greetd_conversation::{GreetdConversation, GreetdEvent};
pub use pam::{PAM_CANCELLED, PamAuthenticator, PamError, PamSession, PamTask, Secret};
pub use pam_conversation::{PamEvent, PamPrompt};
pub use status_notifier::{StatusNotifierAddress, StatusNotifierError, StatusNotifierHost};
pub use udev::{UdevError, UdevEvent, UdevMonitor};
pub use xkb::xkb_include_paths;
pub use zeroize::Zeroizing;
