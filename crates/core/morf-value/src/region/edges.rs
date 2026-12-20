//! How a field's edge meets the pixels it lands on.

/// How a field's edge meets the pixels.
#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub enum EdgeMode {
    /// About a pixel of antialiasing either side of the edge.
    #[default]
    Smooth,
    /// No antialiasing: a pixel is in or out by the sign at its centre.
    Hard,
    /// Positions snap to the centres of a grid this many pixels square, aligned
    /// with the surface's own pixels, before anything is evaluated, so the edge
    /// is a staircase of whole cells.
    Grid(f32),
}

impl EdgeMode {
    /// Parses the name a configuration uses, with the grid's cell size; a
    /// grid of no size is the hard edge.
    pub fn parse(name: &str, grid: f32) -> Option<Self> {
        Some(match name {
            "smooth" => Self::Smooth,
            "hard" => Self::Hard,
            "grid" if grid > 0.0 => Self::Grid(grid),
            "grid" => Self::Hard,
            _ => return None,
        })
    }

    /// The name a configuration reads back.
    pub fn name(self) -> &'static str {
        match self {
            Self::Smooth => "smooth",
            Self::Hard => "hard",
            Self::Grid(_) => "grid",
        }
    }

    /// Whether the edge is antialiased.
    pub fn antialiased(self) -> bool {
        self == Self::Smooth
    }

    /// The grid's cell size, or zero when positions are not snapped.
    pub fn grid(self) -> f32 {
        match self {
            Self::Grid(size) => size.max(0.0),
            _ => 0.0,
        }
    }

    /// Where a point in surface coordinates is evaluated: the centre of its
    /// grid cell, or the point itself.
    pub fn snap(self, point: [f32; 2]) -> [f32; 2] {
        snap_to_grid(point, self.grid())
    }
}

/// The centre of the `grid`-sized cell holding `point`, the grid starting at
/// the origin: the CPU twin of `field.wgsl`'s `snap_to_grid`.
pub fn snap_to_grid(point: [f32; 2], grid: f32) -> [f32; 2] {
    if grid <= 0.0 {
        return point;
    }
    point.map(|value| ((value / grid).floor() + 0.5) * grid)
}
