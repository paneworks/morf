//! `morf.kit.native`: widget archetype registry and native module functions.

use std::cell::RefCell;
use std::collections::{BTreeMap, HashMap};
use std::rc::Rc;
use std::sync::Arc;

use morf_value::{IpcTable, IpcValue};

use crate::collection::Collection;
use crate::contract::takes;
use crate::control::{Control, implicit_size};
use crate::disclosure::Disclosure;
use crate::drag::Drag;
use crate::group::arrow_step;
use crate::navigation::Navigation;
use crate::plane::Plane;
use crate::popup::Popup;
use crate::press::Press;
use crate::range::Range;
use crate::scroll::Scroll;
use crate::selection::Selection;
use crate::slots::ARCHETYPES;
use crate::text_field::TextField;
use crate::value::{expect_number, number, text};
use crate::{Archetype, Effects};

#[derive(Default)]
struct Registry {
    next: i64,
    controls: HashMap<i64, Box<dyn Archetype>>,
    /// Exclusive group members indexed by group name, sorted by control id.
    groups: HashMap<String, Vec<i64>>,
    /// Current exclusive group name for each grouped control.
    control_group: HashMap<i64, String>,
}

impl Registry {
    /// Updates the exclusive group index for `id`.
    fn sync_group(&mut self, id: i64) {
        let next = self
            .controls
            .get(&id)
            .and_then(|c| c.group())
            .filter(|g| g.exclusive)
            .map(|g| g.name);
        if self.control_group.get(&id) == next.as_ref() {
            return;
        }
        if let Some(old) = self.control_group.remove(&id)
            && let Some(members) = self.groups.get_mut(&old)
        {
            if let Ok(pos) = members.binary_search(&id) {
                members.remove(pos);
            }
            if members.is_empty() {
                self.groups.remove(&old);
            }
        }
        if let Some(name) = next {
            let members = self.groups.entry(name.clone()).or_default();
            match members.binary_search(&id) {
                Ok(_) => {}
                Err(pos) => members.insert(pos, id),
            }
            self.control_group.insert(id, name);
        }
    }

    /// Removes `id` from controls and any exclusive group index.
    fn remove(&mut self, id: i64) {
        self.controls.remove(&id);
        if let Some(old) = self.control_group.remove(&id)
            && let Some(members) = self.groups.get_mut(&old)
        {
            if let Ok(pos) = members.binary_search(&id) {
                members.remove(pos);
            }
            if members.is_empty() {
                self.groups.remove(&old);
            }
        }
    }

    /// Returns members of `id`'s exclusive group in creation order.
    fn members(&self, id: i64) -> Vec<i64> {
        let Some(name) = self.control_group.get(&id) else {
            return Vec::new();
        };
        self.groups.get(name).cloned().unwrap_or_default()
    }

    /// Unchecks sibling members when `id` becomes checked in an exclusive group.
    fn settle_group(&mut self, id: i64, effects: &mut Effects) {
        if !self.control_group.contains_key(&id) {
            return;
        }
        let checked_now = effects
            .changed
            .iter()
            .any(|(f, v)| f == "checked" && *v == IpcValue::Boolean(true));
        if !checked_now {
            return;
        }
        for other in self.members(id).into_iter().filter(|other| *other != id) {
            if let Some(member) = self.controls.get_mut(&other).and_then(|c| c.as_member())
                && member.checked()
            {
                let change = member.set_checked_by_group(false);
                effects.others.push((other, change));
            }
        }
    }

    /// Holds what an event did to the contracts of the controls it reached.
    fn audit(&self, id: i64, event: &str, arguments: &[IpcValue], effects: &Effects) {
        let name = |id: &i64| self.controls.get(id).map_or("", |c| c.name());
        crate::contract::audit(name(&id), event, arguments, effects);
        for (other, change) in &effects.others {
            crate::contract::audit(name(other), "", &[], change);
        }
    }

    /// Moves check and focus to the next enabled member of `id`'s exclusive group.
    fn arrow_in_group(&mut self, id: i64, name: &str, effects: &mut Effects) {
        if !self.control_group.contains_key(&id) {
            return;
        }
        let mirrored = self
            .controls
            .get(&id)
            .and_then(|c| c.base())
            .is_some_and(|base| base.mirrored);
        let Some(step) = arrow_step(name, mirrored) else {
            return;
        };
        let members = self.members(id);
        let Some(at) = members.iter().position(|m| *m == id) else {
            return;
        };
        let count = members.len() as i64;
        for offset in 1..count {
            let next = members[(at as i64 + step * offset).rem_euclid(count) as usize];
            let Some(member) = self.controls.get_mut(&next).and_then(|c| c.as_member()) else {
                continue;
            };
            if !member.enabled() {
                continue;
            }
            let mut change = member.set_checked_by_group(true);
            change.raise("focus_request", Vec::new());
            change.raise("clicked", Vec::new());
            effects.others.push((next, change));
            if let Some(this) = self.controls.get_mut(&id).and_then(|c| c.as_member()) {
                effects.extend(this.set_checked_by_group(false));
            }
            effects.handled = true;
            return;
        }
    }
}

fn setting_rank(field: &str) -> u8 {
    match field {
        "from" | "to" | "range" | "orientation" | "logarithmic" | "wrap" | "wrap_mode" | "step"
        | "tristate" | "checkable" | "group" | "exclusive" | "allow_none" | "mode" | "axis"
        | "pages" | "extent" | "minimum" | "maximum" | "layout" | "columns_spec" | "tree_rows"
        | "count" | "labels" | "columns" | "x_from" | "x_to" | "y_from" | "y_to" | "disabled"
        | "items" | "users" | "sessions" => 0,
        "value" | "first" | "second" | "checked" | "partial" | "current" | "selected" | "x"
        | "y" | "focused" | "user" | "session" => 2,
        _ => 1,
    }
}

fn table(entries: Vec<(String, IpcValue)>) -> IpcValue {
    IpcValue::Table(Arc::new(IpcTable::Map(
        entries.into_iter().collect::<BTreeMap<_, _>>(),
    )))
}

fn static_table(entries: Vec<(&'static str, IpcValue)>) -> IpcValue {
    IpcValue::Table(Arc::new(IpcTable::Map(
        entries
            .into_iter()
            .map(|(k, v)| (k.to_owned(), v))
            .collect::<BTreeMap<_, _>>(),
    )))
}

pub(crate) fn list(values: Vec<IpcValue>) -> IpcValue {
    IpcValue::Table(Arc::new(IpcTable::List(values)))
}

fn effects_value(effects: Effects) -> IpcValue {
    let others = effects
        .others
        .into_iter()
        .map(|(id, effects)| list(vec![IpcValue::Integer(id), effects_value(effects)]))
        .collect();
    let handled = effects.handled;
    let signals = effects
        .signals
        .into_iter()
        .map(|(name, mut arguments)| {
            arguments.insert(0, IpcValue::String(name));
            list(arguments)
        })
        .collect();
    table(vec![
        ("state".into(), table(effects.changed)),
        ("signals".into(), list(signals)),
        ("handled".into(), handled.into()),
        ("others".into(), list(others)),
    ])
}

/// Constructs an archetype instance by name.
pub(crate) fn make(archetype: &str) -> Result<Box<dyn Archetype>, String> {
    match archetype {
        "Control" => Ok(Box::new(Control::default())),
        "Press" => Ok(Box::new(Press::new())),
        "Range" => Ok(Box::new(Range::new())),
        "Plane" => Ok(Box::new(Plane::new())),
        "Popup" => Ok(Box::new(Popup::new())),
        "TextField" => Ok(Box::new(TextField::new())),
        "Scroll" => Ok(Box::new(Scroll::new())),
        "Collection" => Ok(Box::new(Collection::new())),
        "Disclosure" => Ok(Box::new(Disclosure::new())),
        "Drag" => Ok(Box::new(Drag::new())),
        "Navigation" => Ok(Box::new(Navigation::new())),
        "Selection" => Ok(Box::new(Selection::new())),
        "Shell" => Ok(Box::new(crate::shell::Shell::new())),
        "Canvas" => Ok(Box::new(crate::canvas::Canvas::new())),
        "Dock" => Ok(Box::new(crate::dock::Dock::new())),
        "SwipeTracker" => Ok(Box::new(crate::swipe::SwipeTracker::new())),
        "Breakpoint" => Ok(Box::new(crate::breakpoint::Breakpoints::new())),
        "Sidebar" => Ok(Box::new(crate::sidebar::Sidebar::new())),
        "Toasts" => Ok(Box::new(crate::toasts::Toasts::new())),
        "Carousel" => Ok(Box::new(crate::carousel::Carousel::new())),
        "Tabs" => Ok(Box::new(crate::tabs::Tabs::new())),
        "AlertResponses" => Ok(Box::new(crate::alert::AlertResponses::new())),
        "SplitButton" => Ok(Box::new(crate::split::SplitButton::new())),
        other if ARCHETYPES.contains(&other) => {
            Err(format!("archetype {other} has not arrived yet"))
        }
        other => crate::desktop::make(other).ok_or_else(|| format!("no archetype {other}")),
    }
}

fn sides(value: Option<&IpcValue>) -> [f64; 4] {
    match value {
        Some(IpcValue::Table(t)) => match t.as_ref() {
            IpcTable::List(items) if items.len() == 4 => {
                let n = |i: usize| number(items.get(i)).unwrap_or(0.0);
                [n(0), n(1), n(2), n(3)]
            }
            _ => [0.0; 4],
        },
        other => [number(other).unwrap_or(0.0); 4],
    }
}

/// A control's state fields as `(name, value)` pairs.
pub type StateFields = Vec<(String, IpcValue)>;

/// One function of the native module: IpcValues in, IpcValues out.
pub type NativeFunction = Rc<dyn Fn(Vec<IpcValue>) -> Result<Vec<IpcValue>, String>>;

/// Returns all `morf.kit.native` functions backed by a fresh registry.
pub fn native_module() -> Vec<(&'static str, NativeFunction)> {
    NativeKit::default().functions()
}

/// Per-runtime registry of kit archetype controls.
#[derive(Clone, Default)]
pub struct NativeKit {
    registry: Rc<RefCell<Registry>>,
}

impl NativeKit {
    /// Creates a new control, applies ranked settings, and returns `(id, state, effects)`.
    pub fn create(
        &self,
        archetype: &str,
        settings: &mut [(String, IpcValue)],
    ) -> Result<(i64, StateFields, Effects), String> {
        let mut control = make(archetype)?;
        if let Some((field, _)) = settings.iter().find(|(f, _)| !takes(archetype, f)) {
            return Err(format!("{archetype} has no setting `{field}`"));
        }
        let mut effects = Effects::default();
        if !settings.is_empty() {
            settings.sort_by_key(|(field, _)| setting_rank(field));
            for (field, value) in settings.iter() {
                effects.extend(control.configure(field, value)?);
            }
        }
        control.made();
        let state = control.state();
        let mut registry = self.registry.borrow_mut();
        registry.next += 1;
        let id = registry.next;
        registry.controls.insert(id, control);
        registry.sync_group(id);
        registry.settle_group(id, &mut effects);
        registry.audit(id, "", &[], &effects);
        Ok((id, state, effects))
    }

    /// Sends an event to control `id` and returns resulting effects.
    pub fn send(&self, id: i64, event: &str, arguments: &[IpcValue]) -> Result<Effects, String> {
        let mut registry = self.registry.borrow_mut();
        let control = registry.controls.get_mut(&id).ok_or("no such control")?;
        let mut effects = control.handle(event, arguments)?;
        if event == "key" && !effects.handled {
            let name = text(arguments.first()).unwrap_or("").to_owned();
            registry.arrow_in_group(id, &name, &mut effects);
        }
        registry.settle_group(id, &mut effects);
        registry.audit(id, event, arguments, &effects);
        Ok(effects)
    }

    /// Configures a setting on control `id` and returns resulting effects.
    pub fn configure(&self, id: i64, field: &str, value: &IpcValue) -> Result<Effects, String> {
        let mut registry = self.registry.borrow_mut();
        let control = registry.controls.get_mut(&id).ok_or("no such control")?;
        if !takes(control.name(), field) {
            return Err(format!("{} has no setting `{field}`", control.name()));
        }
        let mut effects = control.configure(field, value)?;
        if matches!(field, "group" | "exclusive") {
            registry.sync_group(id);
        }
        registry.settle_group(id, &mut effects);
        registry.audit(id, "", &[], &effects);
        Ok(effects)
    }

    /// Returns the full state field list for control `id`.
    pub fn state(&self, id: i64) -> Result<StateFields, String> {
        let registry = self.registry.borrow();
        let control = registry.controls.get(&id).ok_or("no such control")?;
        Ok(control.state())
    }

    /// Returns the accessible states for control `id` without allocating full state.
    pub fn accessible(&self, id: i64, role: &str) -> Result<Vec<(&'static str, IpcValue)>, String> {
        let registry = self.registry.borrow();
        let control = registry.controls.get(&id).ok_or("no such control")?;
        Ok(control.accessible_states(role))
    }

    /// Drops control `id` if present.
    pub fn drop_control(&self, id: i64) {
        self.registry.borrow_mut().remove(id);
    }

    /// Returns whether control `id` is currently live.
    pub fn alive(&self, id: i64) -> bool {
        self.registry.borrow().controls.contains_key(&id)
    }

    /// Returns the number of live controls.
    pub fn count(&self) -> i64 {
        self.registry.borrow().controls.len() as i64
    }

    /// Returns the generic `IpcValue`-based functions for `morf.kit.native`.
    pub fn functions(&self) -> Vec<(&'static str, NativeFunction)> {
        let id_of = |arguments: &[IpcValue]| match arguments.first() {
            Some(IpcValue::Integer(id)) => Ok(*id),
            Some(IpcValue::Number(id)) => Ok(*id as i64),
            _ => Err("expected a control id".to_owned()),
        };
        let mut functions: Vec<(&'static str, NativeFunction)> = Vec::new();
        let kit = self.clone();
        functions.push((
            "new",
            Rc::new(move |arguments| {
                let name = text(arguments.first()).ok_or("kit.new wants an archetype name")?;
                let mut settings = match arguments.get(1) {
                    Some(IpcValue::Table(t)) => match t.as_ref() {
                        IpcTable::Map(map) => map
                            .iter()
                            .map(|(k, v)| (k.clone(), v.clone()))
                            .collect::<Vec<_>>(),
                        _ => Vec::new(),
                    },
                    _ => Vec::new(),
                };
                let (id, state, effects) = kit.create(name, &mut settings)?;
                Ok(vec![
                    IpcValue::Integer(id),
                    table(state),
                    effects_value(effects),
                ])
            }),
        ));
        let kit = self.clone();
        functions.push((
            "send",
            Rc::new(move |arguments| {
                let id = id_of(&arguments)?;
                let event = text(arguments.get(1)).ok_or("kit.send wants an event name")?;
                let effects = kit.send(id, event, &arguments[2..])?;
                Ok(vec![effects_value(effects)])
            }),
        ));
        let kit = self.clone();
        functions.push((
            "configure",
            Rc::new(move |arguments| {
                let id = id_of(&arguments)?;
                let field = text(arguments.get(1)).ok_or("kit.configure wants a field name")?;
                let value = arguments.get(2).cloned().unwrap_or(IpcValue::Nil);
                let effects = kit.configure(id, field, &value)?;
                Ok(vec![effects_value(effects)])
            }),
        ));
        let kit = self.clone();
        functions.push((
            "state",
            Rc::new(move |arguments| {
                let id = id_of(&arguments)?;
                Ok(vec![table(kit.state(id)?)])
            }),
        ));
        let kit = self.clone();
        functions.push((
            "drop",
            Rc::new(move |arguments| {
                kit.drop_control(id_of(&arguments)?);
                Ok(Vec::new())
            }),
        ));
        let kit = self.clone();
        functions.push((
            "count",
            Rc::new(move |_| Ok(vec![IpcValue::Integer(kit.count())])),
        ));
        let kit = self.clone();
        functions.push((
            "accessible",
            Rc::new(move |arguments| {
                let id = id_of(&arguments)?;
                let role = text(arguments.get(1)).unwrap_or("group");
                Ok(vec![static_table(kit.accessible(id, role)?)])
            }),
        ));
        functions.extend(crate::contract::functions());
        functions.extend(crate::style::functions());
        functions.extend(crate::motion::functions());
        functions.extend(crate::breakpoint::functions());
        functions.extend(crate::flow::functions());
        functions.push((
            "implicit_size",
            Rc::new(|arguments| {
                let n = |i: usize, what: &str| expect_number(arguments.get(i), what);
                let (w, h) = implicit_size(
                    (n(0, "background width")?, n(1, "background height")?),
                    (n(2, "content width")?, n(3, "content height")?),
                    sides(arguments.get(4)),
                    sides(arguments.get(5)),
                );
                Ok(vec![w.into(), h.into()])
            }),
        ));
        functions
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_scripting_layer_drops_a_control_the_module_made() {
        let kit = NativeKit::default();
        let functions = kit.functions();
        let call = |name: &str, arguments: Vec<IpcValue>| {
            let (_, function) = functions.iter().find(|(n, _)| *n == name).unwrap();
            function(arguments).unwrap()
        };
        let made = call("new", vec![IpcValue::from("Press")]);
        let IpcValue::Integer(id) = made[0] else {
            panic!("an id");
        };
        assert!(kit.alive(id));
        kit.drop_control(id);
        assert!(!kit.alive(id));
        assert_eq!(call("count", Vec::new()), vec![IpcValue::Integer(0)]);
    }
}
