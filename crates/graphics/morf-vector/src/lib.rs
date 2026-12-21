//! Closed outlines and SVG paths, and what a field needs from them.
//!
//! A letter and an icon are the same kind of thing: a set of closed loops with
//! curves in them. Everything here is about those loops and nothing about where
//! they came from — no font, no document, and above all no raster. An outline
//! measured into a field keeps its edge exact at any magnification, and two
//! outlines can be walked between point by point, which a picture of an outline
//! can do neither of.
//!
//! Whoever has the outline converts it into [`Step`]s once; from there a font
//! and an SVG are indistinguishable, and so are the shapes they make.

mod contours;
mod corners;
/// Outlines fitted to polygons at the size they are drawn.
pub mod fit;
mod flatten;
pub mod geometry;
pub mod geometry_named;
mod geometry_resample;
pub mod graph;
pub mod marks;
mod morph;
pub mod series;
mod series_kinds;
mod step;
/// SVG documents read as outlines, not pictures.
pub mod svg;

pub use contours::{CONTOUR_POINTS, Contour, contour_of, contours, resample};
pub use corners::{Corner, corner_points, corners};
pub use flatten::{Segment, flatten, flatten_within};
pub use morph::{Paired, between, contour_points, pair_up, walk};
pub use step::Step;

#[cfg(test)]
mod morph_tests;
#[cfg(test)]
mod tests;
