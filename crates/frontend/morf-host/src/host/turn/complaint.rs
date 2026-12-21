//! What the host says when a frame's layout fails, and keeps for whoever
//! asks (a test harness's problems).

use std::time::{Duration, Instant};

/// Whether an error is the layout's, from a scene that is mid-change, and
/// not the compositor's or the GPU's. A layout error is a frame's, not the
/// output's: the next paint starts from the scene as it is then.
pub(super) fn is_layout_error(error: &str) -> bool {
    error.contains("scene layout error") || error.contains("stale scene node handle")
}

/// What the layout last could not do, kept until it is taken, and when it
/// was last said.
#[derive(Default)]
pub(super) struct LayoutComplaint {
    said: Option<Instant>,
    pub(super) unread: Option<String>,
}

/// Says what the layout could not do, at most once a second, so a scene
/// that stays broken does not flood the log.
pub(super) fn complain_layout(name: &str, error: &str, complaint: &mut LayoutComplaint) {
    complaint.unread = Some(error.to_owned());
    if complaint
        .said
        .is_some_and(|at| at.elapsed() < Duration::from_secs(1))
    {
        return;
    }
    complaint.said = Some(Instant::now());
    eprintln!("morf: output {name}: frame skipped: {error}");
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_skipped_frame_keeps_its_layout_error_until_it_is_taken() {
        let mut complaint = LayoutComplaint::default();
        let first = "scene layout error: Text: one";
        let second = "stale scene node handle: child 3";
        assert!(is_layout_error(first) && is_layout_error(second));
        complain_layout("test", first, &mut complaint);
        complain_layout("test", second, &mut complaint);
        assert_eq!(complaint.unread.take().as_deref(), Some(second));
        assert_eq!(complaint.unread, None);
    }
}
