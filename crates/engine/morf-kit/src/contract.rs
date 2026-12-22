//! What each archetype answers to, beside the slots a skin fills
//! (`slots.rs`): the settings `configure` takes, the signals its events
//! raise and the keys it uses. `NativeKit` lets only these settings
//! through, and in a debug build asserts that an archetype raises only the
//! signals and uses only the keys listed here; `morf.kit.native` gives the
//! lists to Lua, where the kit's contract reads them.

mod table;
#[cfg(test)]
mod tests;

use std::rc::Rc;

use morf_value::IpcValue;

use crate::Effects;
use crate::module::{NativeFunction, list};
use crate::slots::slots_of;
use crate::value::text;

/// An archetype's settings, signals and keys, besides the base's.
#[derive(Clone, Copy, Debug)]
pub struct Contract {
    /// What `configure` takes.
    pub settings: &'static [&'static str],
    /// What its events raise.
    pub signals: &'static [&'static str],
    /// The keys it uses: a key's name (`"Return"`, any modifiers), a chord
    /// (`"ctrl+a"`), `"text"` (typed text: type-ahead) or `"any"` (every
    /// key: a shortcut recorder).
    pub keys: &'static [&'static str],
}

/// The settings every archetype takes.
pub const BASE_SETTINGS: &[&str] = &["enabled", "mirrored", "highlighted"];

/// The signals every archetype's base raises.
pub const BASE_SIGNALS: &[&str] = &["pressed", "released"];

/// The contract of `archetype`, or `None` for a name the kit lacks.
pub fn contract_of(archetype: &str) -> Option<&'static Contract> {
    table::of(archetype)
}

/// Every setting `archetype` takes, the base's first.
pub fn settings_of(archetype: &str) -> Option<Vec<&'static str>> {
    let own = contract_of(archetype)?.settings;
    Some(BASE_SETTINGS.iter().chain(own).copied().collect())
}

/// Every signal `archetype` raises, the base's first.
pub fn signals_of(archetype: &str) -> Option<Vec<&'static str>> {
    let own = contract_of(archetype)?.signals;
    Some(BASE_SIGNALS.iter().chain(own).copied().collect())
}

/// Every signal some archetype raises, each once.
pub fn raised_signals() -> Vec<&'static str> {
    let own = table::all().flat_map(|contract| contract.signals);
    let mut signals: Vec<&'static str> = BASE_SIGNALS.iter().chain(own).copied().collect();
    signals.sort_unstable();
    signals.dedup();
    signals
}

/// The keys `archetype` uses.
pub fn keys_of(archetype: &str) -> Option<&'static [&'static str]> {
    Some(contract_of(archetype)?.keys)
}

/// Whether `archetype` takes the setting `field`.
pub(crate) fn takes(archetype: &str, field: &str) -> bool {
    BASE_SETTINGS.contains(&field)
        || contract_of(archetype).is_some_and(|c| c.settings.contains(&field))
}

/// Whether a key `archetype` used is one it lists. The key's name is the
/// event's first argument (its second after a split button's part), the
/// modifiers the next, the typed text the one after.
fn lists_key(contract: &Contract, arguments: &[IpcValue]) -> bool {
    let word = |i: usize| text(arguments.get(i)).unwrap_or("");
    (0..2).any(|at| {
        let (name, modifiers, typed) = (word(at), word(at + 1), word(at + 2));
        contract.keys.iter().any(|entry| match *entry {
            "any" => true,
            "text" => !typed.is_empty(),
            chord => {
                let mut parts = chord.rsplit('+');
                let key = parts.next().unwrap_or("");
                key.eq_ignore_ascii_case(name) && parts.all(|m| modifiers.contains(m))
            }
        })
    })
}

/// Asserts, in a debug build, that what `archetype` answered an event with
/// raises and uses only what its contract lists.
pub(crate) fn audit(archetype: &str, event: &str, arguments: &[IpcValue], effects: &Effects) {
    if !cfg!(debug_assertions) {
        return;
    }
    let Some(contract) = contract_of(archetype) else {
        return;
    };
    for (signal, _) in &effects.signals {
        assert!(
            BASE_SIGNALS.contains(&signal.as_str()) || contract.signals.contains(&signal.as_str()),
            "{archetype} raised `{signal}`, which its contract (contract/table) does not list"
        );
    }
    assert!(
        event != "key" || !effects.handled || lists_key(contract, arguments),
        "{archetype} used the key {arguments:?}, which its contract (contract/table) does not list"
    );
}

fn names(values: impl IntoIterator<Item = &'static str>) -> IpcValue {
    list(values.into_iter().map(IpcValue::from).collect())
}

fn archetype_of(arguments: &[IpcValue], what: &str) -> Result<String, String> {
    text(arguments.first())
        .map(str::to_owned)
        .ok_or_else(|| format!("kit.{what} wants an archetype name"))
}

/// `morf.kit.native`'s `settings`, `signals`, `keys`, `slots`, `role`
/// and `roles`: what an archetype answers to, by name (`slots` also the
/// window chrome's, `Window`, which the contract's windows section reads);
/// `raised`, every signal some archetype raises; and `base`: the
/// settings and signals every archetype has, and whether this build audits
/// what an archetype raises and uses.
pub(crate) fn functions() -> Vec<(&'static str, NativeFunction)> {
    let unknown = |name: &str| format!("no archetype {name}");
    vec![
        (
            "settings",
            Rc::new(move |arguments| {
                let name = archetype_of(&arguments, "settings")?;
                let settings = settings_of(&name).ok_or_else(|| unknown(&name))?;
                Ok(vec![names(settings)])
            }),
        ),
        (
            "signals",
            Rc::new(move |arguments| {
                let name = archetype_of(&arguments, "signals")?;
                let signals = signals_of(&name).ok_or_else(|| unknown(&name))?;
                Ok(vec![names(signals)])
            }),
        ),
        (
            "keys",
            Rc::new(move |arguments| {
                let name = archetype_of(&arguments, "keys")?;
                let keys = keys_of(&name).ok_or_else(|| unknown(&name))?;
                Ok(vec![names(keys.iter().copied())])
            }),
        ),
        (
            "slots",
            Rc::new(move |arguments| {
                let name = archetype_of(&arguments, "slots")?;
                let slots = slots_of(&name).ok_or_else(|| unknown(&name))?;
                Ok(vec![names(slots.iter().copied())])
            }),
        ),
        (
            "role",
            Rc::new(|arguments| {
                let archetype = archetype_of(&arguments, "role")?;
                let widget = text(arguments.get(1)).unwrap_or("");
                let checkable = matches!(arguments.get(2), Some(IpcValue::Boolean(true)));
                let item = crate::access::item_role(&archetype, widget)
                    .map(IpcValue::from)
                    .unwrap_or(IpcValue::Nil);
                Ok(vec![
                    crate::access::role_of(&archetype, widget, checkable).into(),
                    item,
                ])
            }),
        ),
        (
            "roles",
            Rc::new(|arguments| {
                let archetype = archetype_of(&arguments, "roles")?;
                Ok(vec![names(crate::access::roles_of(&archetype))])
            }),
        ),
        ("raised", Rc::new(|_| Ok(vec![names(raised_signals())]))),
        (
            "base",
            Rc::new(|_| {
                Ok(vec![
                    names(BASE_SETTINGS.iter().copied()),
                    names(BASE_SIGNALS.iter().copied()),
                    cfg!(debug_assertions).into(),
                ])
            }),
        ),
    ]
}
