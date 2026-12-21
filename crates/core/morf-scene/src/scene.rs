use crate::property_store::SlotValue;
use slotmap::SlotMap;
use std::collections::HashMap;

use crate::{animation::*, hashing::*, motion::*, motion_values::*, schema::*, types::*};

impl Scene {
    /// Creates an empty scene arena.
    pub fn new() -> Self {
        Self {
            nodes: SlotMap::with_key(),
            roots: Vec::new(),
            property_slots: 0,
            defaults: FastMap::default(),
            behaviors: FastMap::default(),
            animations: FastMap::default(),
            physics: FastMap::default(),
            physics_specs: FastMap::default(),
            paused_physics: FastSet::default(),
            events: Vec::new(),
            groups: HashMap::new(),
            group_events: Vec::new(),
            next_group: 0,
            layout_revision: 0,
            root_revisions: FastMap::default(),
            paint_revision: 0,
            input_revision: 0,
            detached_revisions: FastMap::default(),
            motion_scale: 1.0,
            motion_speed: 1.0,
            start_on_tick: false,
            colour_tween: None,
            removed: Vec::new(),
            shaders: FastMap::default(),
            custom_shapes: Default::default(),
            terminal_screens: FastMap::default(),
            glass_nodes: FastSet::default(),
            tracks: FastMap::default(),
            hit_shapes: FastMap::default(),
            hit_targets: FastSet::default(),
            masks: FastMap::default(),
            mask_owners: FastMap::default(),
            stretch: FastMap::default(),
            clock: 0.0,
            field_motion: FastSet::default(),
            exit_specs: FastMap::default(),
            exit_placed: FastMap::default(),
            exiting: FastMap::default(),
        }
    }

    /// Allocates an element whose properties all read their defaults.
    pub fn create(&mut self, element: Element) -> NodeHandle {
        self.ensure_defaults(element);
        let node = self.nodes.insert(Node {
            element,
            parent: None,
            children: Vec::new(),
            properties: FastMap::default(),
            stamps: LayoutStamps::default(),
            paint: 0,
            input: 0,
            has_transform: false,
        });
        let handle = NodeHandle(node);
        self.roots.push(handle);
        // A new node is a tree of its own until it is given a parent.
        self.bump_layout(node);
        handle
    }

    /// How many nodes are live.
    pub fn node_count(&self) -> usize {
        self.nodes.len()
    }

    /// How many property slots the scene holds (defaults plus node overrides).
    pub fn property_signal_count(&self) -> usize {
        self.property_slots
    }

    /// Returns whether a handle still refers to a live node generation.
    pub fn contains(&self, node: NodeHandle) -> bool {
        self.nodes.contains_key(node.0)
    }

    /// Returns all live nodes without a parent.
    pub fn roots(&self) -> Vec<NodeHandle> {
        self.roots.clone()
    }

    /// Borrows all live nodes without a parent as a slice.
    pub fn roots_slice(&self) -> &[NodeHandle] {
        &self.roots
    }

    /// Returns the element kind for a live node.
    pub fn element(&self, node: NodeHandle) -> Result<Element, SceneError> {
        Ok(self.nodes[self.live(node)?].element)
    }

    /// Checks whether a live element schema declares a property.
    pub fn has_property(&self, node: NodeHandle, property: &str) -> Result<bool, SceneError> {
        Ok(self.lookup(self.live(node)?, property).is_ok())
    }

    /// Reports whether a property currently advances on animation ticks.
    pub fn is_animating(&self, node: NodeHandle, property: &str) -> Result<bool, SceneError> {
        let id = self.live(node)?;
        let (name, _) = self.lookup(id, property)?;
        let key = PropertyKey {
            node: id,
            property: name,
        };
        Ok(self.animations.contains_key(&key) || self.physics.contains_key(&key))
    }

    /// Appends a node to a new parent while preserving the child's identity.
    pub fn reparent(
        &mut self,
        child: NodeHandle,
        parent: Option<NodeHandle>,
    ) -> Result<(), SceneError> {
        let child_id = self.live(child)?;
        let parent_id = parent.map(|handle| self.live(handle)).transpose()?;
        if parent_id == Some(child_id) {
            return Err(SceneError::ParentCycle);
        }
        let mut ancestor = parent_id;
        while let Some(node) = ancestor {
            if node == child_id {
                return Err(SceneError::ParentCycle);
            }
            ancestor = self.nodes[node].parent;
        }

        // Both trees change: the one it left and the one it joined. Before
        // the move, the tree it is in; after, the tree it is in now.
        self.bump_layout(child_id);
        let old_parent = self.nodes[child_id].parent;
        if let Some(old_parent) = old_parent {
            self.nodes[old_parent]
                .children
                .retain(|node| node.id() != child_id);
            // The parent it left has one child fewer, and the tree lost a
            // node its last layout placed.
            self.bump_layout(old_parent);
            self.mark_detached(old_parent);
        }
        // A mask moved anywhere but under the node it masks stops masking.
        if let Some(owner) = self.mask_owners.get(&child_id).copied()
            && parent_id != Some(owner.id())
        {
            self.mask_owners.remove(&child_id);
            self.masks.remove(&owner.id());
        }
        self.nodes[child_id].parent = parent_id;
        match (old_parent, parent_id) {
            (None, Some(_)) => {
                if let Some(pos) = self.roots.iter().rposition(|h| h.id() == child_id) {
                    self.roots.remove(pos);
                }
            }
            (Some(_), None) => {
                self.roots.push(child);
            }
            _ => {}
        }
        if let Some(parent) = parent_id {
            self.nodes[parent].children.push(child);
            // No longer a root, so no longer a tree with a revision of its own.
            self.root_revisions.remove(&child_id);
            self.detached_revisions.remove(&child_id);
            self.bump_layout(parent);
        }
        self.bump_layout(child_id);
        self.nodes[child_id].stamps.attached = self.layout_revision;
        Ok(())
    }

    /// Puts `order` first among a parent's children, in that order.
    ///
    /// Children not named keep their relative order after the named ones.
    /// Handles that are not this parent's children are ignored, so a stale
    /// list is harmless. What a reconciled view uses to make paint order and
    /// positioner order follow the model's order.
    pub fn reorder_children(
        &mut self,
        parent: NodeHandle,
        order: &[NodeHandle],
    ) -> Result<(), SceneError> {
        let parent_id = self.live(parent)?;
        let current = std::mem::take(&mut self.nodes[parent_id].children);
        let mut arranged = Vec::with_capacity(current.len());
        for wanted in order {
            if current.contains(wanted) && !arranged.contains(wanted) {
                arranged.push(*wanted);
            }
        }
        let changed = arranged.iter().zip(current.iter()).any(|(a, b)| a != b);
        for child in current {
            if !arranged.contains(&child) {
                arranged.push(child);
            }
        }
        if changed {
            self.bump_layout(parent_id);
        }
        self.nodes[parent_id].children = arranged;
        Ok(())
    }

    /// Returns the current parent handle.
    pub fn parent(&self, node: NodeHandle) -> Result<Option<NodeHandle>, SceneError> {
        Ok(self.nodes[self.live(node)?].parent.map(NodeHandle))
    }

    /// Returns child handles in tree order.
    ///
    /// Tree order is what positioners lay out by and what key focus walks.
    /// Paint and hit testing use [`Scene::paint_order`], which is this order
    /// with `z` applied.
    pub fn children(&self, node: NodeHandle) -> Result<&[NodeHandle], SceneError> {
        Ok(&self.nodes[self.live(node)?].children)
    }

    /// Returns child handles in paint order: tree order, stably sorted by
    /// `z`, so a child with a higher `z` paints over, and is hit before, its
    /// siblings whatever its place in the tree.
    ///
    /// Borrowed when no child sets `z`, which is nearly always.
    pub fn paint_order(
        &self,
        node: NodeHandle,
    ) -> Result<std::borrow::Cow<'_, [NodeHandle]>, SceneError> {
        let children = self.children(node)?;
        // A mask is drawn only as its owner's mask, and hit never.
        if !self.mask_owners.is_empty() && children.iter().any(|child| self.is_mask(*child)) {
            let z = |child: &NodeHandle| match self.current(*child, "z") {
                Ok(Value::Number(z)) => *z,
                _ => 0.0,
            };
            let mut sorted: Vec<NodeHandle> = children
                .iter()
                .copied()
                .filter(|child| !self.is_mask(*child))
                .collect();
            sorted.sort_by(|a, b| z(a).total_cmp(&z(b)));
            return Ok(std::borrow::Cow::Owned(sorted));
        }
        let z = |child: &NodeHandle| match self.current(*child, "z") {
            Ok(Value::Number(z)) => *z,
            _ => 0.0,
        };
        if children.iter().all(|child| z(child) == 0.0) {
            return Ok(std::borrow::Cow::Borrowed(children));
        }
        let mut sorted = children.to_vec();
        sorted.sort_by(|a, b| z(a).total_cmp(&z(b)));
        Ok(std::borrow::Cow::Owned(sorted))
    }

    /// Removes a node and all descendants, invalidating their handles.
    pub fn remove(&mut self, node: NodeHandle) -> Result<(), SceneError> {
        let id = self.live(node)?;
        self.bump_layout(id);
        if let Some(parent) = self.nodes[id].parent {
            self.nodes[parent]
                .children
                .retain(|handle| handle.id() != id);
            self.bump_layout(parent);
            self.mark_detached(parent);
        } else if let Some(pos) = self.roots.iter().rposition(|handle| handle.id() == id) {
            self.roots.remove(pos);
        }
        let mut pending = vec![id];
        let mut relations = false;
        while let Some(current) = pending.pop() {
            pending.extend(self.nodes[current].children.iter().map(|child| child.id()));
            self.removed.push(NodeHandle(current));
            self.root_revisions.remove(&current);
            self.detached_revisions.remove(&current);
            self.terminal_screens.remove(&current);
            self.glass_nodes.remove(&current);
            self.field_motion.remove(&current);
            self.tracks.remove(&current);
            relations |=
                self.hit_shapes.remove(&current).is_some() || self.hit_targets.contains(&current);
            self.masks.remove(&current);
            if let Some(owner) = self.mask_owners.remove(&current) {
                self.masks.remove(&owner.id());
            }
            self.stretch.remove(&current);
            self.exit_specs.remove(&current);
            self.exit_placed.remove(&current);
            self.exiting.remove(&current);
            if let Some(gone) = self.nodes.remove(current) {
                self.property_slots -= gone.properties.len();
            }
        }
        // Once for the whole subtree, not once a node: a panel of a thousand
        // nodes let go with a few hundred behaviours was a few hundred
        // thousand key comparisons, and several milliseconds of the turn
        // that closed it.
        let nodes = &self.nodes;
        self.behaviors.retain(|key, _| nodes.contains_key(key.node));
        self.animations
            .retain(|key, _| nodes.contains_key(key.node));
        self.physics.retain(|key, _| nodes.contains_key(key.node));
        self.physics_specs
            .retain(|key, _| nodes.contains_key(key.node));
        self.paused_physics
            .retain(|key| nodes.contains_key(key.node));
        if relations {
            self.hit_shapes
                .retain(|_, shape| nodes.contains_key(shape.id()));
            self.recount_hit_targets();
        }
        self.retain_live_groups();
        Ok(())
    }

    /// Assigns and coerces a plain value to both target and rendered property levels.
    pub fn assign(
        &mut self,
        node: NodeHandle,
        property: &str,
        value: impl Into<Value>,
    ) -> Result<(), SceneError> {
        self.assign_checked(node, property, value).map(|_| ())
    }

    /// Assigns a value and returns `(current_changed, target_changed)`.
    pub fn assign_checked(
        &mut self,
        node: NodeHandle,
        property: &str,
        value: impl Into<Value>,
    ) -> Result<(bool, bool), SceneError> {
        let value = value.into();
        if let Some(written) = self.split_radius(node, property, &value, None) {
            return written;
        }
        let id = self.live(node)?;
        let element = self.nodes[id].element;
        let (property_name, kind, value) = {
            let (name, slot) = self.lookup(id, property)?;
            let kind = slot.kind;
            let value = coerce(element, property, kind, value)?;
            if slot.value.target() == &value {
                return Ok((false, false));
            }
            (name, kind, value)
        };
        let key = PropertyKey {
            node: id,
            property: property_name,
        };
        let jump = self.colour_jumps(id, property_name, &value);
        let changed = if !jump
            && let Some(spec) = self.physics_specs.get(&key).copied()
            && let Value::Color(target) = value
            && let Value::Color(current) = *self.owned_slot_mut(id, property_name).value.current()
        {
            let velocity = self
                .physics
                .get(&key)
                .map_or([0.0; 4], PhysicsAnimation::color_velocity);
            self.animations.remove(&key);
            self.owned_slot_mut(id, property_name)
                .value
                .set_target(Value::Color(target));
            self.physics.insert(
                key,
                physics_animation_color(current, target, velocity, spec),
            );
            (false, true)
        } else if let Some(spec) = self.physics_specs.get(&key).copied()
            && let Value::Number(target) = value
            && let Value::Number(current) = *self.owned_slot_mut(id, property_name).value.current()
        {
            let velocity = self
                .physics
                .get(&key)
                .map_or(0.0, PhysicsAnimation::velocity);
            self.animations.remove(&key);
            self.owned_slot_mut(id, property_name)
                .value
                .set_target(Value::Number(target));
            self.physics
                .insert(key, physics_animation(current, target, velocity, spec));
            (false, true)
        } else if !jump
            && let Some(behavior) = self.behaviors.get(&key).copied().or_else(|| {
                self.colour_tween
                    .filter(|_| matches!(value, Value::Color(_)))
            })
            && behavior.intercepts()
            && interpolatable(
                self.owned_slot_mut(id, property_name).value.current(),
                &value,
            )
        {
            let current = self
                .owned_slot_mut(id, property_name)
                .value
                .current()
                .clone();
            let from = animation_start(property_name, current, &value, behavior.rotation_direction);
            let initial_velocity = self
                .animations
                .get(&key)
                .filter(|_| behavior.keep_velocity)
                .map(Animation::velocity)
                .unwrap_or_else(|| zero_velocity(&from));
            self.owned_slot_mut(id, property_name)
                .value
                .set_target(value.clone());
            self.animations.insert(
                key,
                Animation::new(
                    from,
                    value,
                    initial_velocity,
                    initial_velocity.is_moving(),
                    behavior,
                ),
            );
            (false, true)
        } else {
            let interrupted =
                self.animations.remove(&key).is_some() | self.physics.remove(&key).is_some();
            self.paused_physics.remove(&key);
            if interrupted {
                self.push_event(key, AnimationEnd::Canceled);
            }
            if let Some(slot) = self.nodes[id].properties.get_mut(property_name) {
                slot.value.set_static(value)
            } else {
                self.nodes[id].properties.insert(
                    property_name,
                    PropertySlot {
                        value: SlotValue::Static(value),
                        kind,
                    },
                );
                self.property_slots += 1;
                (true, true)
            }
        };
        self.touch_layout(id, property_name);
        if property_name == "glass" {
            self.expand_glass(node)?;
        }
        Ok(changed)
    }
}
