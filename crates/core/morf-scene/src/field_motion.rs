//! Field layers whose shape moves with the clock: noise drifting and jitter
//! shaking, repainted on every tick while they show.

use crate::types::*;

impl Scene {
    /// Seconds of motion ticked so far, scaled by the motion scale and still
    /// while it is zero: what moving field layers are read at.
    pub fn clock(&self) -> f64 {
        self.clock
    }

    /// The layers that move with the clock and show: drifting noise or
    /// jitter, while motion runs.
    pub(crate) fn moving_fields(&self) -> Vec<NodeId> {
        if self.motion_rate() == 0.0 || self.field_motion.is_empty() {
            return Vec::new();
        }
        let mut shown = crate::FastMap::default();
        self.field_motion
            .iter()
            .copied()
            .filter(|&node| {
                let number = |name| self.number(NodeHandle(node), name).unwrap_or(0.0);
                let moves = (number("noise_amplitude") != 0.0 && number("noise_speed") != 0.0)
                    || (number("jitter_amplitude") != 0.0 && number("jitter_rate") > 0.0);
                moves && self.change_shows(node, "noise_amplitude", &mut shown)
            })
            .collect()
    }
}
