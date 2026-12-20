//! `radius` written as a list: the four corner radii in one write.

use crate::{animation::*, types::*};

/// The properties a `radius` list sets, from the top left clockwise.
pub const CORNER_RADII: [&str; 4] = [
    "top_left_radius",
    "top_right_radius",
    "bottom_right_radius",
    "bottom_left_radius",
];

impl Scene {
    /// Writes a `radius` list as its four corner radii, each by `motion`
    /// through [`Scene::retarget_checked`]; `None` for any other write.
    pub(crate) fn split_radius(
        &mut self,
        node: NodeHandle,
        property: &str,
        value: &Value,
        motion: Option<Motion>,
    ) -> Option<Result<(bool, bool), SceneError>> {
        match value {
            Value::List(items) if property == "radius" => {
                Some(self.assign_radii(node, items, motion))
            }
            _ => None,
        }
    }

    fn assign_radii(
        &mut self,
        node: NodeHandle,
        items: &[Value],
        motion: Option<Motion>,
    ) -> Result<(bool, bool), SceneError> {
        let id = self.live(node)?;
        self.lookup(id, "radius")?;
        let radii: Vec<f64> = items
            .iter()
            .filter_map(|item| match item {
                Value::Number(radius) if radius.is_finite() => Some(*radius),
                _ => None,
            })
            .collect();
        if radii.len() != 4 || items.len() != 4 {
            return Err(SceneError::InvalidPropertyValue {
                element: self.nodes[id].element.name(),
                property: "radius".to_owned(),
                message: "a number, or a list of four { top_left, top_right, bottom_right, \
                          bottom_left }"
                    .to_owned(),
            });
        }
        let mut changed = (false, false);
        for (name, radius) in CORNER_RADII.into_iter().zip(radii) {
            let (current, target) = self.retarget_checked(node, name, radius, motion)?;
            changed = (changed.0 | current, changed.1 | target);
        }
        Ok(changed)
    }
}
