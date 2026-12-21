//! Event coalescing for queued compositor events while preserving barrier order.

use morf_app::Event;

/// Coalesces redundant motion, scroll, configure, scale, and frame events across barriers.
pub(super) fn coalesce_events(events: Vec<Event>) -> Vec<Event> {
    if events.len() <= 1 {
        return events;
    }
    let mut out: Vec<Event> = Vec::with_capacity(events.len());
    for event in events {
        if try_merge_adjacent(&mut out, &event) {
            continue;
        }
        if try_replace_since_barrier(&mut out, &event) {
            continue;
        }
        out.push(event);
    }
    out
}

fn try_merge_adjacent(out: &mut [Event], incoming: &Event) -> bool {
    let Some(last) = out.last_mut() else {
        return false;
    };
    match (last, incoming) {
        (
            Event::PointerMotion { surface, x, y },
            Event::PointerMotion {
                surface: next_surface,
                x: nx,
                y: ny,
            },
        ) if *surface == *next_surface => {
            *x = *nx;
            *y = *ny;
            true
        }
        (
            Event::PointerAxis {
                surface,
                x,
                y,
                horizontal,
                vertical,
                horizontal_steps,
                vertical_steps,
                modifiers,
            },
            Event::PointerAxis {
                surface: next_surface,
                x: nx,
                y: ny,
                horizontal: nh,
                vertical: nv,
                horizontal_steps: nhs,
                vertical_steps: nvs,
                modifiers: next_modifiers,
            },
        ) if *surface == *next_surface && *modifiers == *next_modifiers => {
            *x = *nx;
            *y = *ny;
            *horizontal += *nh;
            *vertical += *nv;
            *horizontal_steps = horizontal_steps.saturating_add(*nhs);
            *vertical_steps = vertical_steps.saturating_add(*nvs);
            true
        }
        (
            Event::TouchMotion {
                surface,
                id,
                x,
                y,
                time_ms,
            },
            Event::TouchMotion {
                surface: next_surface,
                id: next_id,
                x: nx,
                y: ny,
                time_ms: nt,
            },
        ) if *surface == *next_surface && *id == *next_id => {
            *x = *nx;
            *y = *ny;
            *time_ms = *nt;
            true
        }
        (
            Event::DragMotion { surface, x, y },
            Event::DragMotion {
                surface: next_surface,
                x: nx,
                y: ny,
            },
        ) if *surface == *next_surface => {
            *x = *nx;
            *y = *ny;
            true
        }
        _ => false,
    }
}

fn is_barrier(event: &Event) -> bool {
    !matches!(
        event,
        Event::PointerMotion { .. }
            | Event::PointerAxis { .. }
            | Event::TouchMotion { .. }
            | Event::DragMotion { .. }
            | Event::Configure { .. }
            | Event::ToplevelConfigure { .. }
            | Event::PopupConfigure { .. }
            | Event::Scale { .. }
            | Event::AuxScale { .. }
            | Event::Frame { .. }
            | Event::ToplevelFrame { .. }
            | Event::PopupFrame { .. }
    )
}

fn try_replace_since_barrier(out: &mut [Event], incoming: &Event) -> bool {
    let replaceable = matches!(
        incoming,
        Event::Configure { .. }
            | Event::ToplevelConfigure { .. }
            | Event::PopupConfigure { .. }
            | Event::Scale { .. }
            | Event::AuxScale { .. }
            | Event::Frame { .. }
            | Event::ToplevelFrame { .. }
            | Event::PopupFrame { .. }
    );
    if !replaceable {
        return false;
    }
    for slot in out.iter_mut().rev() {
        if is_barrier(slot) {
            return false;
        }
        match (slot, incoming) {
            (
                Event::Configure { id, width, height },
                Event::Configure {
                    id: nid,
                    width: nw,
                    height: nh,
                },
            ) if *id == *nid => {
                *width = *nw;
                *height = *nh;
                return true;
            }
            (
                Event::ToplevelConfigure { id, width, height },
                Event::ToplevelConfigure {
                    id: nid,
                    width: nw,
                    height: nh,
                },
            ) if *id == *nid => {
                *width = *nw;
                *height = *nh;
                return true;
            }
            (
                Event::PopupConfigure {
                    id,
                    x,
                    y,
                    width,
                    height,
                },
                Event::PopupConfigure {
                    id: nid,
                    x: nx,
                    y: ny,
                    width: nw,
                    height: nh,
                },
            ) if *id == *nid => {
                (*x, *y, *width, *height) = (*nx, *ny, *nw, *nh);
                return true;
            }
            (
                Event::Scale { id, scale_120 },
                Event::Scale {
                    id: nid,
                    scale_120: ns,
                },
            ) if *id == *nid => {
                *scale_120 = *ns;
                return true;
            }
            (
                Event::AuxScale { role, scale_120 },
                Event::AuxScale {
                    role: nrole,
                    scale_120: ns,
                },
            ) if *role == *nrole => {
                *scale_120 = *ns;
                return true;
            }
            (
                Event::Frame { id, time_ms },
                Event::Frame {
                    id: nid,
                    time_ms: nt,
                },
            ) if *id == *nid => {
                *time_ms = *nt;
                return true;
            }
            (
                Event::ToplevelFrame { id, time_ms },
                Event::ToplevelFrame {
                    id: nid,
                    time_ms: nt,
                },
            ) if *id == *nid => {
                *time_ms = *nt;
                return true;
            }
            (
                Event::PopupFrame { id, time_ms },
                Event::PopupFrame {
                    id: nid,
                    time_ms: nt,
                },
            ) if *id == *nid => {
                *time_ms = *nt;
                return true;
            }
            _ => {}
        }
    }
    false
}

#[cfg(test)]
mod tests {
    use super::coalesce_events;
    use morf_app::{Event, KeyModifiers, WindowId};

    #[test]
    fn coalesces_pointer_motion_until_barrier() {
        let s = WindowId::Toplevel(1);
        let events = vec![
            Event::PointerMotion {
                surface: s,
                x: 1.0,
                y: 2.0,
            },
            Event::PointerMotion {
                surface: s,
                x: 10.0,
                y: 20.0,
            },
            Event::PointerButton {
                surface: s,
                button: 0x110,
                pressed: true,
                x: 10.0,
                y: 20.0,
                modifiers: KeyModifiers::default(),
            },
            Event::PointerMotion {
                surface: s,
                x: 30.0,
                y: 40.0,
            },
            Event::PointerMotion {
                surface: s,
                x: 50.0,
                y: 60.0,
            },
        ];
        let out = coalesce_events(events);
        assert_eq!(out.len(), 3);
        assert_eq!(
            out[0],
            Event::PointerMotion {
                surface: s,
                x: 10.0,
                y: 20.0,
            }
        );
        assert!(matches!(out[1], Event::PointerButton { pressed: true, .. }));
        assert_eq!(
            out[2],
            Event::PointerMotion {
                surface: s,
                x: 50.0,
                y: 60.0,
            }
        );
    }

    #[test]
    fn sums_pointer_axis_with_matching_modifiers() {
        let s = WindowId::Toplevel(1);
        let plain = KeyModifiers::default();
        let ctrl = KeyModifiers {
            ctrl: true,
            ..KeyModifiers::default()
        };
        let events = vec![
            Event::PointerAxis {
                surface: s,
                x: 1.0,
                y: 2.0,
                horizontal: 1.5,
                vertical: -10.0,
                horizontal_steps: 1,
                vertical_steps: -1,
                modifiers: plain,
            },
            Event::PointerAxis {
                surface: s,
                x: 5.0,
                y: 6.0,
                horizontal: 2.5,
                vertical: -15.0,
                horizontal_steps: 2,
                vertical_steps: -2,
                modifiers: plain,
            },
            Event::PointerAxis {
                surface: s,
                x: 5.0,
                y: 6.0,
                horizontal: 0.0,
                vertical: 5.0,
                horizontal_steps: 0,
                vertical_steps: 1,
                modifiers: ctrl,
            },
        ];
        let out = coalesce_events(events);
        assert_eq!(out.len(), 2);
        assert_eq!(
            out[0],
            Event::PointerAxis {
                surface: s,
                x: 5.0,
                y: 6.0,
                horizontal: 4.0,
                vertical: -25.0,
                horizontal_steps: 3,
                vertical_steps: -3,
                modifiers: plain,
            }
        );
    }

    #[test]
    fn coalesces_configure_and_frame_across_motion_but_not_barriers() {
        let s = WindowId::Toplevel(1);
        let events = vec![
            Event::ToplevelConfigure {
                id: 1,
                width: 800,
                height: 600,
            },
            Event::PointerMotion {
                surface: s,
                x: 1.0,
                y: 1.0,
            },
            Event::ToplevelConfigure {
                id: 1,
                width: 900,
                height: 700,
            },
            Event::ToplevelFrame { id: 1, time_ms: 16 },
            Event::ToplevelFrame { id: 1, time_ms: 32 },
            Event::ToplevelClose { id: 1 },
            Event::ToplevelFrame { id: 1, time_ms: 48 },
        ];
        let out = coalesce_events(events);
        assert_eq!(
            out,
            vec![
                Event::ToplevelConfigure {
                    id: 1,
                    width: 900,
                    height: 700,
                },
                Event::PointerMotion {
                    surface: s,
                    x: 1.0,
                    y: 1.0,
                },
                Event::ToplevelFrame { id: 1, time_ms: 32 },
                Event::ToplevelClose { id: 1 },
                Event::ToplevelFrame { id: 1, time_ms: 48 },
            ]
        );
    }
}
