//! Widget archetypes: behaviour with no look.
//!
//! An archetype owns a control's state, its response to the pointer and the
//! keyboard, and the slots a skin fills; a theme's skin, in Lua, draws it.
//! The engine does not know this crate: `register` adds `morf.kit.native`
//! to every runtime made afterwards, and `library/lib/kit/` builds controls
//! on it. A configuration that never requires the kit pays nothing for it.
//!
//! Each archetype is a state machine ([`Archetype`]): it is sent events --
//! `"pressed"`, `"key"`, `"focus"` -- and answers with [`Effects`]: the
//! state that changed and the signals to raise. The Lua side applies the
//! state to the table a skin reads and calls the configuration's handlers.

mod access;
mod alert;
mod bars;
mod breakpoint;
mod canvas;
mod carousel;
mod collection;
mod contract;
mod control;
mod desktop;
mod disclosure;
mod dock;
mod drag;
mod flow;
mod group;
mod module;
mod motion;
mod navigation;
mod plane;
mod popup;
mod press;
mod range;
mod scroll;
mod selection;
mod shell;
mod sidebar;
mod slots;
mod split;
mod style;
mod swipe;
mod tabs;
mod text_field;
mod toasts;
mod value;

pub use access::{item_role, role_of, roles_of, states_of};
pub use contract::{
    BASE_SETTINGS, BASE_SIGNALS, Contract, contract_of, keys_of, settings_of, signals_of,
};
pub use control::{ControlState, implicit_size};
pub use desktop::ARCHETYPES as SHELL_ARCHETYPES;
pub use module::{NativeFunction, NativeKit, native_module};
pub use slots::{ARCHETYPES, WINDOW, slots_of};
pub use style::{ACCENTS, COLOR_SCHEMES, accent, is_dark, nearest_accent, standalone};

use morf_value::IpcValue;

/// What an archetype answers an event with.
#[derive(Clone, Debug, Default, PartialEq)]
pub struct Effects {
    /// State fields that changed, with their new values.
    pub changed: Vec<(String, IpcValue)>,
    /// Signals to raise, in order, each with its arguments.
    pub signals: Vec<(String, Vec<IpcValue>)>,
    /// Whether a key sent was used; one that was not goes on to whatever
    /// around the control takes keys.
    pub handled: bool,
    /// What the event did to other controls -- the rest of an exclusive
    /// group -- by id.
    pub others: Vec<(i64, Effects)>,
}

impl Effects {
    /// Records a field's new value.
    pub fn set(&mut self, field: &str, value: impl Into<IpcValue>) {
        let value = value.into();
        match self.changed.iter_mut().find(|(name, _)| name == field) {
            Some(entry) => entry.1 = value,
            None => self.changed.push((field.to_owned(), value)),
        }
    }

    /// Raises a signal.
    pub fn raise(&mut self, signal: &str, arguments: Vec<IpcValue>) {
        self.signals.push((signal.to_owned(), arguments));
    }

    /// Takes in another set of effects after these.
    pub fn extend(&mut self, other: Effects) {
        for (field, value) in other.changed {
            self.set(&field, value);
        }
        self.signals.extend(other.signals);
        self.handled |= other.handled;
        self.others.extend(other.others);
    }

    /// Whether no state fields changed, no signals were raised, and no other controls changed.
    pub fn is_empty(&self) -> bool {
        self.changed.is_empty() && self.signals.is_empty() && self.others.is_empty()
    }

    /// Marks a key as used.
    pub fn handled(mut self) -> Self {
        self.handled = true;
        self
    }
}

/// A behaviour with no look.
pub trait Archetype {
    /// Its name: `"Control"`, `"Press"`, ...
    fn name(&self) -> &'static str;
    /// Base control state shared by archetypes.
    fn base(&self) -> Option<&ControlState> {
        None
    }
    /// Every state field and its value, for the table a skin reads.
    fn state(&self) -> Vec<(String, IpcValue)>;
    /// Accessible states read directly from live archetype fields.
    fn accessible_states(&self, _role: &str) -> Vec<(&'static str, IpcValue)> {
        if let Some(base) = self.base() {
            vec![("disabled", (!base.enabled).into())]
        } else {
            Vec::new()
        }
    }
    /// Takes one event and answers what it changed.
    fn handle(&mut self, event: &str, arguments: &[IpcValue]) -> Result<Effects, String>;
    /// Takes a setting the configuration wrote (`checked`, `value`, ...).
    fn configure(&mut self, field: &str, value: &IpcValue) -> Result<Effects, String>;
    /// Told once the settings it was made with are in.
    fn made(&mut self) {}
    /// The exclusive group it belongs to, if any: the registry keeps one
    /// checked at a time across its members.
    fn group(&self) -> Option<group::Membership> {
        None
    }
    /// Lets the registry change it as a member of its group.
    fn as_member(&mut self) -> Option<&mut dyn group::Member> {
        None
    }
}
