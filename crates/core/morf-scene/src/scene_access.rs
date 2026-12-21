use crate::{animation::*, hashing::*, property_store::SlotValue, types::*};

impl Scene {
    /// Reports whether `node` has any non-default transform property or stretch.
    pub fn has_transform(&self, node: NodeHandle) -> bool {
        self.nodes
            .get(node.id())
            .is_some_and(|entry| entry.has_transform)
    }

    /// Reads the value currently used by layout or paint.
    pub fn current(&self, node: NodeHandle, property: &str) -> Result<&Value, SceneError> {
        let node = self.node_ref(node)?;
        Self::slot_of(&self.defaults, &self.custom_shapes, node, property)
            .map(|(_, slot)| slot.value.current())
    }

    /// Reads the settled value most recently produced by a binding or assignment.
    pub fn target(&self, node: NodeHandle, property: &str) -> Result<&Value, SceneError> {
        let node = self.node_ref(node)?;
        Self::slot_of(&self.defaults, &self.custom_shapes, node, property)
            .map(|(_, slot)| slot.value.target())
    }

    /// Reads a numeric current property.
    pub fn number(&self, node: NodeHandle, property: &str) -> Result<f64, SceneError> {
        match self.current(node, property)? {
            Value::Number(value) => Ok(*value),
            _ => Err(SceneError::Reactive(format!(
                "property `{property}` is not numeric"
            ))),
        }
    }

    /// Reads a string current property.
    pub fn string_value(&self, node: NodeHandle, property: &str) -> Result<&str, SceneError> {
        match self.current(node, property)? {
            Value::String(value) => Ok(value),
            _ => Err(SceneError::Reactive(format!(
                "property `{property}` is not a string"
            ))),
        }
    }

    /// Reads a boolean current property.
    pub fn bool_value(&self, node: NodeHandle, property: &str) -> Result<bool, SceneError> {
        match self.current(node, property)? {
            Value::Bool(value) => Ok(*value),
            _ => Err(SceneError::Reactive(format!(
                "property `{property}` is not boolean"
            ))),
        }
    }

    /// Reads a color current property.
    pub fn color_value(&self, node: NodeHandle, property: &str) -> Result<Color, SceneError> {
        match self.current(node, property)? {
            Value::Color(value) => Ok(*value),
            _ => Err(SceneError::Reactive(format!(
                "property `{property}` is not a color"
            ))),
        }
    }

    pub(crate) fn live(&self, node: NodeHandle) -> Result<NodeId, SceneError> {
        self.nodes
            .contains_key(node.0)
            .then_some(node.0)
            .ok_or(SceneError::StaleNode)
    }

    /// Returns a live node's slot for `property` and its canonical schema name.
    pub(crate) fn lookup(
        &self,
        id: NodeId,
        property: &str,
    ) -> Result<(&'static str, &PropertySlot), SceneError> {
        Self::slot_of(
            &self.defaults,
            &self.custom_shapes,
            &self.nodes[id],
            property,
        )
    }

    /// Returns a mutable reference to the node's own slot for a known schema `name`.
    pub(crate) fn owned_slot_mut(&mut self, id: NodeId, name: &'static str) -> &mut PropertySlot {
        let element = self.nodes[id].element;
        // A registered shape's parameter starts from the shape's default.
        if !self.nodes[id].properties.contains_key(name)
            && let Some(seed) =
                self.custom_shapes
                    .seed(&self.defaults[&element], &self.nodes[id], name)
        {
            self.property_slots += 1;
            return self.nodes[id].properties.entry(name).or_insert(seed);
        }
        let defaults = &self.defaults;
        let property_slots = &mut self.property_slots;
        self.nodes[id].properties.entry(name).or_insert_with(|| {
            *property_slots += 1;
            defaults[&element][name].clone()
        })
    }

    /// Returns a live node's own slot for `property`, copying the default if unset.
    pub(crate) fn owned(
        &mut self,
        id: NodeId,
        property: &str,
    ) -> Result<(&'static str, &mut PropertySlot), SceneError> {
        let name = self.lookup(id, property)?.0;
        let slot = self.owned_slot_mut(id, name);
        Ok((name, slot))
    }

    fn slot_of<'a>(
        defaults: &'a FastMap<Element, FastMap<&'static str, PropertySlot>>,
        shapes: &'a crate::custom_shapes::CustomShapes,
        node: &'a Node,
        property: &str,
    ) -> Result<(&'static str, &'a PropertySlot), SceneError> {
        let own = defaults.get(&node.element);
        node.properties
            .get_key_value(property)
            .or_else(|| own?.get_key_value(property))
            .map(|(name, slot)| (*name, slot))
            .or_else(|| shapes.alias(own?, node, property))
            .ok_or_else(|| SceneError::UnknownProperty {
                element: node.element.name(),
                property: property.to_owned(),
            })
    }

    /// Populates `element`'s shared default slots on first creation.
    pub(crate) fn ensure_defaults(&mut self, element: Element) {
        if self.defaults.contains_key(&element) {
            return;
        }
        let slots: FastMap<&'static str, PropertySlot> = crate::schema::schema(element)
            .into_iter()
            .map(|spec| {
                let slot = PropertySlot {
                    value: SlotValue::Static(spec.default),
                    kind: spec.kind,
                };
                (spec.name, slot)
            })
            .collect();
        self.property_slots += slots.len();
        self.defaults.insert(element, slots);
    }

    /// Borrows a live node, or reports that its handle has gone stale.
    pub(crate) fn node_ref(&self, node: NodeHandle) -> Result<&Node, SceneError> {
        self.nodes.get(node.id()).ok_or(SceneError::StaleNode)
    }
}

impl Scene {
    /// Attaches a compiled shader to a node.
    ///
    /// The program is named by the hash of its generated WGSL, which is what
    /// the renderer registered it under: the scene never holds shader source
    /// and never compiles anything.
    pub fn attach_shader(&mut self, node: NodeHandle, shader: NodeShader) {
        self.shaders.insert(node.0, shader);
        self.bump_paint(node.0);
    }

    /// Removes a node's shader, if it had one.
    pub fn detach_shader(&mut self, node: NodeHandle) {
        if self.shaders.remove(&node.0).is_some() {
            self.bump_paint(node.0);
        }
    }

    /// Hangs a picture of a terminal's screen on its node, for the renderer.
    pub fn set_terminal_screen(
        &mut self,
        node: NodeHandle,
        screen: std::sync::Arc<crate::TerminalScreen>,
    ) {
        if self.nodes.contains_key(node.0) {
            self.terminal_screens.insert(node.0, screen);
            self.bump_paint(node.0);
        }
    }

    /// What a `Terminal` node's screen last showed.
    pub fn terminal_screen(
        &self,
        node: NodeHandle,
    ) -> Option<&std::sync::Arc<crate::TerminalScreen>> {
        self.terminal_screens.get(&node.0)
    }

    /// Makes a field layer follow another node's rendered geometry, or stop.
    ///
    /// The layer's rectangle is then wherever `target` is drawn this frame —
    /// its layout box through every transform above it and its own, a stretch
    /// included — resolved by the renderer as it paints, so a layer follows
    /// a node that a behavior or a spring is moving without the configuration
    /// doing anything per frame.
    pub fn set_track(
        &mut self,
        node: NodeHandle,
        target: Option<NodeHandle>,
    ) -> Result<(), SceneError> {
        let id = self.live(node)?;
        match target {
            Some(target) => {
                self.live(target)?;
                if target == node {
                    return Err(SceneError::InvalidPropertyValue {
                        element: self.element(node)?.name(),
                        property: "track".to_owned(),
                        message: "a layer cannot follow itself".to_owned(),
                    });
                }
                self.tracks.insert(id, target);
            }
            None => {
                self.tracks.remove(&id);
            }
        }
        self.bump_paint(id);
        Ok(())
    }

    /// The node a field layer follows, if it follows one that still exists.
    pub fn track(&self, node: NodeHandle) -> Option<NodeHandle> {
        self.tracks
            .get(&node.0)
            .copied()
            .filter(|target| self.nodes.contains_key(target.0))
    }

    /// Makes `area` hit where `shape` covers rather than by its box: a
    /// field (`Sdf`), whose first layer is the hit layer, or one layer of a
    /// field (`SdfShape`). `None` hits the area by its box again.
    pub fn set_hit_shape(
        &mut self,
        area: NodeHandle,
        shape: Option<NodeHandle>,
    ) -> Result<(), SceneError> {
        let id = self.live(area)?;
        match shape {
            Some(shape) => {
                let element = self.element(shape)?;
                if !matches!(element, Element::Sdf | Element::SdfShape) {
                    return Err(SceneError::InvalidPropertyValue {
                        element: self.element(area)?.name(),
                        property: "hit_shape".to_owned(),
                        message: format!("a {} is not a field or a field layer", element.name()),
                    });
                }
                self.hit_shapes.insert(id, shape);
            }
            None => {
                self.hit_shapes.remove(&id);
            }
        }
        self.recount_hit_targets();
        self.bump_paint_and_input(id);
        Ok(())
    }

    /// The drawing an area is hit by, if it names one that still exists.
    pub fn hit_shape(&self, area: NodeHandle) -> Option<NodeHandle> {
        self.hit_shapes
            .get(&area.0)
            .copied()
            .filter(|shape| self.nodes.contains_key(shape.0))
    }

    /// Every area that names a drawing it is hit by.
    pub fn hit_shaped_areas(&self) -> impl Iterator<Item = NodeHandle> + '_ {
        self.hit_shapes.keys().map(|id| NodeHandle(*id))
    }

    /// Whether some area is hit by `node`.
    pub fn is_hit_target(&self, node: NodeHandle) -> bool {
        self.hit_targets.contains(&node.0)
    }

    pub(crate) fn recount_hit_targets(&mut self) {
        self.hit_targets = self.hit_shapes.values().map(|shape| shape.0).collect();
    }

    /// The shader attached to a node.
    pub fn node_shader(&self, node: NodeHandle) -> Option<&NodeShader> {
        self.shaders.get(&node.0)
    }

    /// Fills one of an attached shader's data blocks.
    ///
    /// The values are copied, truncated or zero-padded to the length the
    /// shader declared — a configuration handing over the wrong number of them
    /// is a mistake worth surviving, because the alternative is a frame that
    /// reads past the end of a buffer.
    pub fn set_shader_data(&mut self, node: NodeHandle, index: usize, values: &[f32]) {
        if let Some(shader) = self.shaders.get_mut(&node.0)
            && let Some(block) = shader.data.get_mut(index)
        {
            let length = block.len();
            block.clear();
            block.extend(values.iter().take(length).copied());
            block.resize(length, 0.0);
            self.bump_paint(node.0);
        }
    }

    /// Sets one parameter of an attached shader.
    ///
    /// Out-of-range indices are ignored rather than panicking: the index comes
    /// from a configuration, and a shader can be swapped for one with fewer
    /// parameters between the write and the read.
    pub fn set_shader_param(&mut self, node: NodeHandle, index: usize, value: f32) {
        if let Some(shader) = self.shaders.get_mut(&node.0)
            && let Some(slot) = shader.params.get_mut(index)
        {
            *slot = value;
            self.bump_paint(node.0);
        }
    }
}
