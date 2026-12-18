//! Shared metatables and compiled Lua factory closures cached per runtime.

use luna::{StashedClosure, StashedTable};

#[derive(Default)]
pub(crate) struct Metatables {
    model: Option<StashedTable>,
    node: Option<StashedTable>,
    state: Option<StashedTable>,
    read_only_signal: Option<StashedTable>,
    color: Option<StashedTable>,
    state_selector_factory: Option<StashedClosure>,
    table_binding_factory: Option<StashedClosure>,
}

impl Metatables {
    pub(crate) fn model(&self) -> Option<StashedTable> {
        self.model.clone()
    }

    pub(crate) fn set_model(&mut self, metatable: StashedTable) {
        self.model = Some(metatable);
    }

    pub(crate) fn node(&self) -> Option<StashedTable> {
        self.node.clone()
    }

    pub(crate) fn set_node(&mut self, metatable: StashedTable) {
        self.node = Some(metatable);
    }

    pub(crate) fn state(&self) -> Option<StashedTable> {
        self.state.clone()
    }

    pub(crate) fn set_state(&mut self, metatable: StashedTable) {
        self.state = Some(metatable);
    }

    pub(crate) fn read_only_signal(&self) -> Option<StashedTable> {
        self.read_only_signal.clone()
    }

    pub(crate) fn set_read_only_signal(&mut self, metatable: StashedTable) {
        self.read_only_signal = Some(metatable);
    }

    pub(crate) fn color_ref(&self) -> Option<&StashedTable> {
        self.color.as_ref()
    }

    pub(crate) fn set_color(&mut self, metatable: StashedTable) {
        self.color = Some(metatable);
    }

    pub(crate) fn state_selector_factory(&self) -> Option<StashedClosure> {
        self.state_selector_factory.clone()
    }

    pub(crate) fn set_state_selector_factory(&mut self, factory: StashedClosure) {
        self.state_selector_factory = Some(factory);
    }

    pub(crate) fn table_binding_factory(&self) -> Option<StashedClosure> {
        self.table_binding_factory.clone()
    }

    pub(crate) fn set_table_binding_factory(&mut self, factory: StashedClosure) {
        self.table_binding_factory = Some(factory);
    }
}
