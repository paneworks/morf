//! Three-stage layout for morf scene nodes.

mod attached;
mod custom;
mod distribute;
mod flex;
mod flex_style;
mod geometry;
mod helpers;
mod hit;
mod hit_shape;
mod incremental;
mod input_region;
mod layout;
mod reparent;
mod resolve_containers;
mod stretch;
mod text_input;
mod text_style;
mod transform;

pub use custom::{CustomLayout, NoCustom};
pub use geometry::{
    Geometry, Size, TextAlignment, TextElide, TextMeasurer, TextOptions, Transform2D,
    TransformParameters,
};
pub use helpers::LayoutError;
pub use hit::{Hit, link_at};
pub use hit_shape::hit_shape;
pub use input_region::InputBox;
pub use layout::{Layout, TransformTracker, TransformWatcher};
pub use reparent::ReparentTransition;
pub use stretch::observe_stretch;
pub use text_input::{InputDisplay, InputShape};
pub use text_style::{
    FontAxis, FontStretch, FontStyle, LineHeight, OpticalSizing, TextStyle, TextStyleKey,
};
pub use transform::{node_transform, node_transform_unstretched};
#[cfg(test)]
mod tests;
