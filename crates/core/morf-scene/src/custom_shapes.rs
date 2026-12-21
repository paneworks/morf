//! Shapes a configuration registers by name, and the parameters a
//! `SdfShape` layer of one carries under their own names.

use crate::{
    Element, SceneError, Value,
    hashing::FastMap,
    property_store::SlotValue,
    types::{Node, PropertySlot, PropertyType, Scene},
};

/// The most parameters a registered shape takes.
pub const SHAPE_PARAM_LIMIT: usize = 4;

/// The `SdfShape` properties a registered shape's parameters live in, in
/// declaration order.
pub(crate) const SHAPE_PARAMS: [&str; SHAPE_PARAM_LIMIT] =
    ["param_1", "param_2", "param_3", "param_4"];

/// One registered shape: its id, its parameters' names, and their defaults.
struct CustomShape {
    id: u16,
    names: Vec<String>,
    defaults: Vec<PropertySlot>,
}

/// Every registered shape, by name.
#[derive(Default)]
pub(crate) struct CustomShapes {
    by_name: FastMap<String, CustomShape>,
}

impl CustomShapes {
    /// The slot a parameter name stands for on `node`, when the node is a
    /// layer of a registered shape that declares it: the node's own, or the
    /// shape's default.
    pub(crate) fn alias<'a>(
        &'a self,
        defaults: &'a FastMap<&'static str, PropertySlot>,
        node: &'a Node,
        property: &str,
    ) -> Option<(&'static str, &'a PropertySlot)> {
        let shape = self.of_node(defaults, node)?;
        let index = shape.names.iter().position(|param| param == property)?;
        let slot = SHAPE_PARAMS[index];
        Some((
            slot,
            node.properties.get(slot).unwrap_or(&shape.defaults[index]),
        ))
    }

    /// The default a parameter slot starts from on `node`: its registered
    /// shape's, when the shape declares that many.
    pub(crate) fn seed(
        &self,
        defaults: &FastMap<&'static str, PropertySlot>,
        node: &Node,
        slot: &str,
    ) -> Option<PropertySlot> {
        let index = SHAPE_PARAMS.iter().position(|param| *param == slot)?;
        self.of_node(defaults, node)?.defaults.get(index).cloned()
    }

    /// The registered shape an `SdfShape` node names.
    fn of_node(
        &self,
        defaults: &FastMap<&'static str, PropertySlot>,
        node: &Node,
    ) -> Option<&CustomShape> {
        if node.element != Element::SdfShape || self.by_name.is_empty() {
            return None;
        }
        let shape = node
            .properties
            .get("shape")
            .or_else(|| defaults.get("shape"))?;
        let Value::String(name) = shape.value.current() else {
            return None;
        };
        self.by_name.get(name)
    }
}

impl Scene {
    /// Registers a shape under `name` with its parameters' names and
    /// defaults, or replaces the parameters of one already registered, and
    /// returns its id.
    pub fn define_shape(
        &mut self,
        name: &str,
        params: &[(String, f64)],
    ) -> Result<u16, SceneError> {
        let invalid = |message: String| SceneError::InvalidPropertyValue {
            element: Element::SdfShape.name(),
            property: "shape".to_owned(),
            message,
        };
        if params.len() > SHAPE_PARAM_LIMIT {
            return Err(invalid(format!(
                "shape `{name}` declares {} parameters; at most {SHAPE_PARAM_LIMIT}",
                params.len()
            )));
        }
        self.ensure_defaults(Element::SdfShape);
        if let Some((param, _)) = params
            .iter()
            .find(|(param, _)| self.defaults[&Element::SdfShape].contains_key(param.as_str()))
        {
            return Err(invalid(format!(
                "shape `{name}` parameter `{param}` is already an SdfShape property"
            )));
        }
        let count = self.custom_shapes.by_name.len();
        let id = match self.custom_shapes.by_name.get(name) {
            Some(shape) => shape.id,
            None => u16::try_from(count)
                .map_err(|_| invalid("too many registered shapes".to_owned()))?,
        };
        self.custom_shapes.by_name.insert(
            name.to_owned(),
            CustomShape {
                id,
                names: params.iter().map(|(param, _)| param.clone()).collect(),
                defaults: params
                    .iter()
                    .map(|(_, value)| PropertySlot {
                        value: SlotValue::Static(Value::Number(*value)),
                        kind: PropertyType::Number,
                    })
                    .collect(),
            },
        );
        Ok(id)
    }

    /// A registered shape's id and its parameters' names.
    pub fn custom_shape(&self, name: &str) -> Option<(u16, &[String])> {
        self.custom_shapes
            .by_name
            .get(name)
            .map(|shape| (shape.id, shape.names.as_slice()))
    }
}
