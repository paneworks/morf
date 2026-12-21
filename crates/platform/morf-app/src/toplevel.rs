//! What a compositor says a toplevel is and lets it do -- the states of
//! `xdg_toplevel.configure` and `xdg_toplevel.wm_capabilities` -- and the
//! frame a toplevel draws round itself: its shadow, kept out of the window's
//! geometry and, but for a grip next to the window, out of its input.

use crate::InputRect;

/// A toplevel's states, as the compositor last configured it.
#[derive(Clone, Copy, Debug, Default, Eq, PartialEq)]
pub struct ToplevelState {
    pub maximized: bool,
    pub fullscreen: bool,
    /// Holds the keyboard: drawn as the active window.
    pub activated: bool,
    /// Laid against a neighbour or the output's edge on that side.
    pub tiled_left: bool,
    pub tiled_right: bool,
    pub tiled_top: bool,
    pub tiled_bottom: bool,
    /// Shown nowhere: its frames may stop.
    pub suspended: bool,
}

impl ToplevelState {
    /// Whether the edge (`left`, `top`, `right`, `bottom`) is free: the
    /// window neither fills the output nor is laid against something there.
    pub fn edge_free(&self, edge: usize) -> bool {
        let tiled = [
            self.tiled_left,
            self.tiled_top,
            self.tiled_right,
            self.tiled_bottom,
        ];
        !self.maximized && !self.fullscreen && !tiled[edge.min(3)]
    }
}

/// What the compositor's window management offers a toplevel: all of it
/// until the compositor says otherwise.
#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub struct WmCapabilities {
    pub window_menu: bool,
    pub maximize: bool,
    pub fullscreen: bool,
    pub minimize: bool,
}

impl Default for WmCapabilities {
    fn default() -> Self {
        Self {
            window_menu: true,
            maximize: true,
            fullscreen: true,
            minimize: true,
        }
    }
}

/// The frame a toplevel draws round its window, in logical pixels: shadow
/// on each side, shown on the edges that are free, and `grip` px of it next
/// to the window that still take the pointer, to resize from.
#[derive(Clone, Copy, Debug, Default, Eq, PartialEq)]
pub struct FrameMargins {
    pub left: u32,
    pub top: u32,
    pub right: u32,
    pub bottom: u32,
    pub grip: u32,
}

impl FrameMargins {
    /// The margins drawn in `state`, left, top, right, bottom: none on an
    /// edge that is not free.
    pub fn shown(&self, state: &ToplevelState) -> [u32; 4] {
        let sides = [self.left, self.top, self.right, self.bottom];
        std::array::from_fn(|edge| {
            if state.edge_free(edge) {
                sides[edge]
            } else {
                0
            }
        })
    }

    /// The surface's size round a window of `size`, in `state`.
    pub fn surface_size(&self, size: (u32, u32), state: &ToplevelState) -> (u32, u32) {
        let [left, top, right, bottom] = self.shown(state);
        (size.0 + left + right, size.1 + top + bottom)
    }

    /// The window's own box on its surface, in `state`.
    pub fn geometry(&self, size: (u32, u32), state: &ToplevelState) -> InputRect {
        let [left, top, _, _] = self.shown(state);
        InputRect {
            x: left as i32,
            y: top as i32,
            width: size.0 as i32,
            height: size.1 as i32,
        }
    }

    /// Where the surface takes the pointer: the window and the grip round
    /// it; `None` (everywhere) with no margin shown.
    pub fn input(&self, size: (u32, u32), state: &ToplevelState) -> Option<InputRect> {
        let shown = self.shown(state);
        if shown == [0; 4] {
            return None;
        }
        let grip = shown.map(|margin| margin.min(self.grip) as i32);
        let window = self.geometry(size, state);
        Some(InputRect {
            x: window.x - grip[0],
            y: window.y - grip[1],
            width: window.width + grip[0] + grip[2],
            height: window.height + grip[1] + grip[3],
        })
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    const FRAME: FrameMargins = FrameMargins {
        left: 20,
        top: 10,
        right: 20,
        bottom: 30,
        grip: 6,
    };

    #[test]
    fn a_floating_window_wears_its_whole_frame_and_takes_the_pointer_only_near_it() {
        let floating = ToplevelState::default();
        assert_eq!(FRAME.surface_size((400, 300), &floating), (440, 340));
        assert_eq!(
            FRAME.input((400, 300), &floating),
            Some(InputRect {
                x: 14,
                y: 4,
                width: 412,
                height: 312
            })
        );
    }

    #[test]
    fn a_maximized_window_has_no_frame_and_a_tiled_edge_loses_its_side() {
        let maximized = ToplevelState {
            maximized: true,
            ..ToplevelState::default()
        };
        assert_eq!(FRAME.surface_size((400, 300), &maximized), (400, 300));
        assert_eq!(FRAME.input((400, 300), &maximized), None);
        let left = ToplevelState {
            tiled_left: true,
            tiled_top: true,
            tiled_bottom: true,
            ..ToplevelState::default()
        };
        assert_eq!(FRAME.shown(&left), [0, 0, 20, 0]);
        assert_eq!(
            FRAME.geometry((400, 300), &left),
            InputRect {
                x: 0,
                y: 0,
                width: 400,
                height: 300
            }
        );
    }
}
