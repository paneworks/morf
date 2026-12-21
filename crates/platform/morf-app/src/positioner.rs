//! Where a popup goes relative to its parent, and how the compositor may
//! move it to keep it on screen.

use crate::InputRect;

/// Geometry for a popup anchored to a layer surface.
#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub struct PopupConfig {
    /// Parent-surface rectangle used as the popup anchor.
    pub anchor: InputRect,
    /// Requested popup width in logical pixels.
    pub width: u32,
    /// Requested popup height in logical pixels.
    pub height: u32,
    /// Edge or corner of the anchor rectangle used for placement.
    pub anchor_edge: PopupAnchor,
    /// Popup edge or corner pulled toward the anchor.
    pub gravity: PopupGravity,
    /// Horizontal positioner offset in logical pixels.
    pub offset_x: i32,
    /// Vertical positioner offset in logical pixels.
    pub offset_y: i32,
    /// Compositor adjustments allowed when the popup would be constrained.
    pub constraints: PopupConstraints,
    /// Requests an explicit popup grab from the latest input serial.
    pub grab_focus: bool,
}

impl Default for PopupConfig {
    fn default() -> Self {
        Self {
            anchor: InputRect {
                x: 0,
                y: 0,
                width: 1,
                height: 1,
            },
            width: 1,
            height: 1,
            anchor_edge: PopupAnchor::default(),
            gravity: PopupGravity::default(),
            offset_x: 0,
            offset_y: 0,
            constraints: PopupConstraints::default(),
            grab_focus: false,
        }
    }
}

#[derive(Clone, Copy, Debug, Default, Eq, PartialEq)]
pub enum PopupAnchor {
    None,
    Top,
    Bottom,
    Left,
    Right,
    TopLeft,
    TopRight,
    #[default]
    BottomLeft,
    BottomRight,
}

#[derive(Clone, Copy, Debug, Default, Eq, PartialEq)]
pub enum PopupGravity {
    None,
    Top,
    Bottom,
    Left,
    Right,
    TopLeft,
    TopRight,
    BottomLeft,
    #[default]
    BottomRight,
}

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub struct PopupConstraints {
    pub slide_x: bool,
    pub slide_y: bool,
    pub flip_x: bool,
    pub flip_y: bool,
    pub resize_x: bool,
    pub resize_y: bool,
}

impl Default for PopupConstraints {
    fn default() -> Self {
        Self {
            slide_x: true,
            slide_y: true,
            flip_x: true,
            flip_y: true,
            resize_x: false,
            resize_y: false,
        }
    }
}

/// Where an anchor edge or a gravity points along each axis: -1 left or
/// up, 0 the middle, 1 right or down.
fn anchor_axes(anchor: PopupAnchor) -> (i32, i32) {
    match anchor {
        PopupAnchor::None => (0, 0),
        PopupAnchor::Top => (0, -1),
        PopupAnchor::Bottom => (0, 1),
        PopupAnchor::Left => (-1, 0),
        PopupAnchor::Right => (1, 0),
        PopupAnchor::TopLeft => (-1, -1),
        PopupAnchor::TopRight => (1, -1),
        PopupAnchor::BottomLeft => (-1, 1),
        PopupAnchor::BottomRight => (1, 1),
    }
}

fn gravity_axes(gravity: PopupGravity) -> (i32, i32) {
    match gravity {
        PopupGravity::None => (0, 0),
        PopupGravity::Top => (0, -1),
        PopupGravity::Bottom => (0, 1),
        PopupGravity::Left => (-1, 0),
        PopupGravity::Right => (1, 0),
        PopupGravity::TopLeft => (-1, -1),
        PopupGravity::TopRight => (1, -1),
        PopupGravity::BottomLeft => (-1, 1),
        PopupGravity::BottomRight => (1, 1),
    }
}

/// One axis of a placement: where the popup starts given the anchor's
/// start and length, which side of it the anchor point is on, which way
/// the popup grows from it, the offset and the popup's length.
fn start(anchor: (i32, i32), side: i32, grows: i32, offset: i32, length: i32) -> i32 {
    let point = anchor.0 + anchor.1 * (side + 1) / 2;
    point + offset - length * (1 - grows) / 2
}

/// One axis placed inside `bounds` (start, length) as a compositor would:
/// as asked; flipped to the anchor's other side when it does not fit and
/// may; slid along to fit when it still does not and may.
fn fit_axis(
    anchor: (i32, i32),
    (side, grows): (i32, i32),
    offset: i32,
    length: i32,
    bounds: (i32, i32),
    (flip, slide): (bool, bool),
) -> i32 {
    let fits = |at: i32| at >= bounds.0 && at + length <= bounds.0 + bounds.1;
    let asked = start(anchor, side, grows, offset, length);
    if fits(asked) {
        return asked;
    }
    let flipped = start(anchor, -side, -grows, -offset, length);
    let at = if flip && fits(flipped) {
        flipped
    } else {
        asked
    };
    if fits(at) || !slide {
        return at;
    }
    at.min(bounds.0 + bounds.1 - length).max(bounds.0)
}

impl PopupConfig {
    /// Where a compositor puts this popup when `bounds` is all it may cover
    /// (both from the parent's top left): its top left, from the parent's.
    pub fn place(&self, bounds: InputRect) -> (i32, i32) {
        let (side_x, side_y) = anchor_axes(self.anchor_edge);
        let (grows_x, grows_y) = gravity_axes(self.gravity);
        let c = self.constraints;
        let x = fit_axis(
            (self.anchor.x, self.anchor.width),
            (side_x, grows_x),
            self.offset_x,
            self.width as i32,
            (bounds.x, bounds.width),
            (c.flip_x, c.slide_x),
        );
        let y = fit_axis(
            (self.anchor.y, self.anchor.height),
            (side_y, grows_y),
            self.offset_y,
            self.height as i32,
            (bounds.y, bounds.height),
            (c.flip_y, c.slide_y),
        );
        (x, y)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn menu(anchor_y: i32) -> PopupConfig {
        PopupConfig {
            anchor: InputRect {
                x: 100,
                y: anchor_y,
                width: 80,
                height: 30,
            },
            width: 200,
            height: 150,
            anchor_edge: PopupAnchor::Bottom,
            gravity: PopupGravity::Bottom,
            offset_y: 4,
            ..PopupConfig::default()
        }
    }

    const SCREEN: InputRect = InputRect {
        x: 0,
        y: 0,
        width: 800,
        height: 600,
    };

    #[test]
    fn a_popup_with_room_hangs_where_it_was_asked() {
        assert_eq!(menu(100).place(SCREEN), (40, 134));
    }

    #[test]
    fn a_popup_without_room_below_flips_above_its_anchor() {
        assert_eq!(menu(500).place(SCREEN), (40, 346));
    }

    #[test]
    fn a_popup_that_cannot_flip_slides_back_on_screen() {
        let mut config = menu(500);
        config.constraints.flip_y = false;
        assert_eq!(config.place(SCREEN).1, 450);
        config.anchor.x = -60;
        assert_eq!(config.place(SCREEN).0, 0);
    }

    #[test]
    fn a_popup_allowed_neither_stays_off_screen() {
        let mut config = menu(500);
        config.constraints = PopupConstraints {
            flip_y: false,
            slide_y: false,
            ..PopupConstraints::default()
        };
        assert_eq!(config.place(SCREEN).1, 534);
    }
}
