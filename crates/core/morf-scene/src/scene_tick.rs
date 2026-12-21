//! The scene's clock: motion scale, what is running, and the tick that
//! advances every animation, group and spring.

use animato::Update;
use std::time::Duration;

use crate::{animation::*, motion::*, motion_values::*, types::*};

impl Scene {
    /// Advances every active behavior without invoking Lua.
    /// Sets how fast motion runs against the clock.
    ///
    /// 1 is real time. 0 is what a reduced-motion preference means: every
    /// behavior, group and spring lands on its target on the next tick, so a
    /// configuration written with motion still ends up in the same place,
    /// only without the travel.
    pub fn set_motion_scale(&mut self, scale: f64) {
        self.motion_scale = if scale.is_finite() {
            scale.max(0.0)
        } else {
            1.0
        };
    }

    /// How fast motion runs against the clock; see [`Self::set_motion_scale`].
    pub fn motion_scale(&self) -> f64 {
        self.motion_scale
    }

    /// Sets how fast motion runs as a program chooses, over the motion
    /// scale a reduced-motion preference sets: 2 runs every behavior, group,
    /// spring and moving field twice as fast, 0 lands them as a scale of 0
    /// does. A value that is negative or not finite is taken as 1.
    pub fn set_motion_speed(&mut self, speed: f64) {
        self.motion_speed = if speed.is_finite() && speed >= 0.0 {
            speed
        } else {
            1.0
        };
    }

    /// The speed [`Self::set_motion_speed`] set.
    pub fn motion_speed(&self) -> f64 {
        self.motion_speed
    }

    /// How fast motion runs in all: the motion scale times the speed.
    pub fn motion_rate(&self) -> f64 {
        self.motion_scale * self.motion_speed
    }

    /// How far a tick of `delta` moves motion at this rate: scaled, and
    /// long enough to finish anything timed when the rate is zero.
    pub fn motion_delta(&self, delta: Duration) -> Duration {
        let rate = self.motion_rate();
        if rate == 0.0 {
            Duration::from_secs(1 << 20)
        } else {
            delta.mul_f64(rate)
        }
    }

    /// Whether an animation's clock starts on the first tick after it was
    /// asked for, rather than being charged that tick's whole delta.
    ///
    /// A loop driven by a display wants this. There a tick's delta is the
    /// time since the previous frame, and an animation asked for between
    /// two frames did not exist for most of it -- for all of it, and then
    /// some, when the turn that asked also built a panel and held the loop.
    /// Charged the delta, a 380 ms morph whose first frame came 100 ms late
    /// is drawn a quarter of the way there on its first frame, and the eye
    /// sees it jump. Started on the tick, its first frame is its start, as
    /// it is when the shell was idle before it. Off by default: a clock
    /// driven by hand (a test, a headless run) means its deltas exactly.
    pub fn set_start_on_tick(&mut self, on: bool) {
        self.start_on_tick = on;
    }

    /// Whether a tick would move anything: an animation or group that is
    /// running rather than paused, or an ending not yet reported. What a loop
    /// asks before it keeps a clock ticking for motion.
    pub fn has_motion(&self) -> bool {
        // An animation on a node nothing shows is not motion (see
        // `scene_shown`): it catches up when the loop next turns.
        let mut shown = crate::FastMap::default();
        !self.events.is_empty()
            || !self.group_events.is_empty()
            || self.animations.iter().any(|(key, animation)| {
                !animation.is_paused() && self.change_shows(key.node, key.property, &mut shown)
            })
            || self.physics.keys().any(|key| {
                !self.paused_physics.contains(key)
                    && self.change_shows(key.node, key.property, &mut shown)
            })
            || self.groups.values().any(|group| !group.paused)
            || self.stretch_moving()
            || !self.moving_fields().is_empty()
    }

    /// The animations that are running rather than paused: node, property,
    /// and whether it loops forever. For diagnostics -- what keeps an idle
    /// shell drawing.
    pub fn running_animations(&self) -> Vec<(NodeHandle, &'static str, bool)> {
        self.animations
            .iter()
            .filter(|(_, animation)| !animation.is_paused())
            .map(|(key, animation)| (NodeHandle(key.node), key.property, !animation.settles()))
            .collect()
    }

    /// Whether an unpaused animation of this element kind advances a property.
    /// Unlike the diagnostic listing, this needs no per-frame allocation.
    pub fn has_running_animation(&self, element: Element, property: &str) -> bool {
        let matches = |key: &PropertyKey| {
            key.property == property
                && self
                    .nodes
                    .get(key.node)
                    .is_some_and(|node| node.element == element)
        };
        self.animations
            .iter()
            .any(|(key, animation)| !animation.is_paused() && matches(key))
            || self
                .physics
                .keys()
                .any(|key| !self.paused_physics.contains(key) && matches(key))
    }

    pub fn tick_animations(&mut self, delta: Duration) -> Result<AnimationFrame, SceneError> {
        let snap = self.motion_rate() == 0.0;
        // At a rate of zero a spring is landed by hand below.
        let delta = self.motion_delta(delta);
        // The stretch springs step when the frame's positions are seen, after
        // layout; here their clock only moves, so a second surface reporting
        // on the same tick is recognised as the same moment.
        if !snap {
            self.clock += delta.as_secs_f64();
        }
        let mut frame = AnimationFrame {
            groups: self.tick_groups(delta)?,
            events: std::mem::take(&mut self.events),
            ..AnimationFrame::default()
        };
        let keys: Vec<_> = self.animations.keys().copied().collect();
        let mut finished = Vec::new();
        // What is seen to move: an animation on a node nothing shows still
        // advances here, but it is not motion the loop draws for (see
        // `scene_shown`).
        let mut shown = crate::FastMap::default();
        let mut seen_moving = false;
        for key in keys {
            let Some(animation) = self.animations.get_mut(&key) else {
                continue;
            };
            let paused = animation.is_paused();
            let delayed = animation.is_delayed();
            let fresh = std::mem::take(&mut animation.fresh);
            let step = if fresh && self.start_on_tick {
                0.0
            } else {
                delta.as_secs_f32()
            };
            let complete = !animation.clock.update(step);
            // A settling animation lands exactly on its target; an endless one
            // is stopped at whatever point in the cycle the clock reports.
            let value = if complete && animation.settles() {
                animation.settled().clone()
            } else {
                animation.value()
            };
            if !self.nodes.contains_key(key.node) {
                finished.push(key);
                continue;
            }
            let idle = paused || (delayed && animation.is_delayed());
            if !idle {
                let Some(slot) = self.nodes[key.node].properties.get_mut(key.property) else {
                    finished.push(key);
                    continue;
                };
                let unchanged = !complete && *slot.value.current() == value;
                if !unchanged {
                    slot.value.set_current(value);
                    self.touch_layout(key.node, key.property);
                }
                if self.change_shows(key.node, key.property, &mut shown) {
                    frame.changed += usize::from(!unchanged);
                    seen_moving |= !complete;
                }
            } else if !paused && !complete && self.change_shows(key.node, key.property, &mut shown)
            {
                seen_moving = true;
            }
            if complete {
                finished.push(key);
            }
        }
        for key in finished {
            if self.animations.remove(&key).is_some() {
                self.settle_target(key)?;
            }
            frame.events.push(AnimationEvent {
                node: NodeHandle(key.node),
                property: key.property,
                end: AnimationEnd::Completed,
            });
        }
        let physics_keys: Vec<_> = self.physics.keys().copied().collect();
        let mut physics_finished = Vec::new();
        for key in physics_keys {
            if self.paused_physics.contains(&key) {
                continue;
            }
            let Some(node) = self.nodes.get_mut(key.node) else {
                physics_finished.push(key);
                continue;
            };
            let Some(slot) = node.properties.get_mut(key.property) else {
                physics_finished.push(key);
                continue;
            };
            if snap {
                let target = slot.value.target().clone();
                slot.value.set_static(target);
                self.touch_layout(key.node, key.property);
                frame.changed += 1;
                physics_finished.push(key);
                continue;
            }
            let Some(motion) = self.physics.get_mut(&key) else {
                continue;
            };
            if let PhysicsAnimation::Color { channels } = motion {
                let Value::Color(mut current) = *slot.value.current() else {
                    physics_finished.push(key);
                    continue;
                };
                let settled = advance_physics_color(channels, &mut current, delta);
                slot.value.set_current(Value::Color(current));
                self.touch_layout(key.node, key.property);
                let colour_node = key.node;
                let colour_property = key.property;
                if self.change_shows(colour_node, colour_property, &mut shown) {
                    frame.changed += 1;
                    seen_moving |= !settled;
                }
                if settled {
                    physics_finished.push(key);
                }
                continue;
            }
            let Value::Number(mut current) = *slot.value.current() else {
                physics_finished.push(key);
                continue;
            };
            let before = current;
            let settled = advance_physics(motion, &mut current, delta);
            let moved = current != before;
            if moved {
                slot.value.set_current(Value::Number(current));
                self.touch_layout(key.node, key.property);
            }
            if self.change_shows(key.node, key.property, &mut shown) {
                frame.changed += usize::from(moved);
                seen_moving |= !settled;
            }
            if settled {
                physics_finished.push(key);
            }
        }
        for key in physics_finished {
            self.physics.remove(&key);
            self.paused_physics.remove(&key);
            self.settle_target(key)?;
            frame.events.push(AnimationEvent {
                node: NodeHandle(key.node),
                property: key.property,
                end: AnimationEnd::Completed,
            });
        }
        frame.exited = self.finished_exits();
        for node in self.moving_fields() {
            self.bump_paint(node);
            seen_moving = true;
        }
        // Only what is seen to move asks for the next frame; groups are
        // timelines that start their steps themselves, and stay motion.
        frame.active =
            seen_moving || self.groups.values().any(|group| !group.paused) || self.stretch_moving();
        Ok(frame)
    }
}
