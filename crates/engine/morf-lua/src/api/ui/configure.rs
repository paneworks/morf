//! A node configured from its constructor table: its properties, handlers,
//! engine relations, `enter`, `exit` and `behaviors`.

use crate::api::media::shader::attach_shader;
use crate::api::ui::configure_states::configure_states;
use luna::{Context, Function, Table, Value as LuaValue};
use std::rc::Rc;
use std::time::Duration;

use morf_scene::{Behavior, Motion, NodeHandle, Repeat, RotationDirection};

use crate::{
    api::ui::bindings::*, api::ui::scene::*, runtime::events::*, runtime::state::*, value::lua::*,
    value::table::*, vm::types::*,
};

mod behaviors;
mod entrance;

pub(crate) use behaviors::{
    configure_behaviors, parse_color_space, parse_hue, parse_motion, parse_repeat,
    parse_rotation_direction,
};
use entrance::{configure_exit, enter_values};

pub(crate) fn configure_element<'gc>(
    state: &Rc<StateCell<ReactiveState>>,
    ctx: Context<'gc>,
    limits: Limits,
    node: NodeHandle,
    properties: Table<'gc>,
) -> Result<(), String> {
    let mut children = Vec::<(i64, NodeHandle)>::new();
    let mut named_behavior = None;
    let mut named_enter = None;
    let mut named_loop = None;
    let mut named_exit = None;
    let mut named_states = None;
    let mut named_transitions = LuaValue::Nil;
    let mut named_shader: Option<luna::String<'gc>> = None;
    let mut named_shader_params: Option<Table<'gc>> = None;
    let mut state_value = None;
    let mut bound_tables = Vec::<(luna::String<'gc>, Table<'gc>)>::new();
    let mut queued_bindings = 0usize;

    // Sets a registered shape before the parameters it names.
    if let shape @ LuaValue::String(_) = properties.get_value(ctx, "shape") {
        let value = lua_to_scene(ctx, shape, 0)?;
        assign_scene_property(&mut state.borrow_mut(), node, "shape", value)?;
    }

    for (key, value) in properties.iter(ctx) {
        match key {
            LuaValue::Integer(index) => {
                let LuaValue::UserData(child) = value else {
                    return Err(format!("child {index} must be a morf node"));
                };
                let child = child
                    .downcast_static::<NodeToken>()
                    .map_err(|_| format!("child {index} must be a morf node"))?;
                children.push((index, child.handle));
            }
            LuaValue::String(key_str) => {
                let lossy;
                let property = match key_str.to_str() {
                    Ok(s) => s,
                    Err(_) => {
                        lossy = key_str.display_lossy().to_string();
                        lossy.as_str()
                    }
                };
                match property {
                    "behavior" => named_behavior = Some(value),
                    "enter" => named_enter = Some(value),
                    "loop" => named_loop = Some(value),
                    "exit" => named_exit = Some(value),
                    "states" => named_states = Some(value),
                    "transitions" => named_transitions = value,
                    "shader" => {
                        if let LuaValue::String(name) = value {
                            named_shader = Some(name);
                        }
                    }
                    "shader_params" => {
                        if let LuaValue::Table(table) = value {
                            named_shader_params = Some(table);
                        }
                    }
                    "state" => state_value = Some(value),
                    "on_destroyed" => {
                        let LuaValue::Function(Function::Closure(closure)) = value else {
                            return Err("on_destroyed must be a function".to_owned());
                        };
                        state
                            .borrow_mut()
                            .destroy_hooks_mut()
                            .set(node, crate::vm::handler_store::register(ctx.stash(closure)));
                    }
                    "stretch" | "track" | "hit_shape" | "shortcuts" => {
                        assign_engine_relation(
                            &mut state.borrow_mut(),
                            ctx,
                            node,
                            property,
                            value,
                        )?;
                    }
                    "mask" if !matches!(value, LuaValue::Function(_)) => {
                        assign_engine_relation(
                            &mut state.borrow_mut(),
                            ctx,
                            node,
                            property,
                            value,
                        )?;
                    }
                    _ => {
                        refuse_runtime_owned(&state.borrow(), node, property)?;
                        if let Some(event) = handler_event(property) {
                            let LuaValue::Function(Function::Closure(closure)) = value else {
                                return Err(format!("{property} must be a function"));
                            };
                            state.borrow_mut().events_mut().set(
                                node,
                                event,
                                Some(crate::vm::handler_store::register(ctx.stash(closure))),
                            );
                            continue;
                        }
                        if let LuaValue::Table(table) = value
                            && crate::api::ui::configure_states::binds_inside(property)
                            && table
                                .iter(ctx)
                                .any(|(_, entry)| matches!(entry, LuaValue::Function(_)))
                        {
                            bound_tables.push((key_str, table));
                            continue;
                        }
                        if let LuaValue::Function(Function::Closure(closure)) = value {
                            if !state
                                .borrow()
                                .scene()
                                .has_property(node, property)
                                .map_err(|error| error.to_string())?
                            {
                                let element = state
                                    .borrow()
                                    .scene()
                                    .element(node)
                                    .map_err(|error| error.to_string())?;
                                return Err(format!("unknown {element:?} property `{property}`"));
                            }
                            queue_property_binding(state, ctx, node, property.to_owned(), closure);
                            queued_bindings += 1;
                        } else {
                            let value = lua_to_scene(ctx, value, 0)?;
                            assign_scene_property(&mut state.borrow_mut(), node, property, value)?;
                        }
                    }
                }
            }
            value => {
                return Err(format!(
                    "element table key must be a string or integer, found {}",
                    value.type_name()
                ));
            }
        }
    }

    for (key_str, table) in bound_tables {
        let property = match key_str.to_str() {
            Ok(s) => s.to_owned(),
            Err(_) => key_str.display_lossy().to_string(),
        };
        if let Some(closure) =
            crate::api::ui::configure_states::table_binding(state, ctx, table, limits)?
        {
            if !state
                .borrow()
                .scene()
                .has_property(node, &property)
                .map_err(|error| error.to_string())?
            {
                let element = state
                    .borrow()
                    .scene()
                    .element(node)
                    .map_err(|error| error.to_string())?;
                return Err(format!("unknown {element:?} property `{property}`"));
            }
            queue_property_binding(state, ctx, node, property, closure);
            queued_bindings += 1;
        }
    }

    let mut state_selector = None;
    if let Some(states) = named_states {
        state_selector = configure_states(state, ctx, limits, node, states, named_transitions)?;
    }
    if let Some(name) = named_shader {
        let lossy;
        let shader_name = match name.to_str() {
            Ok(s) => s,
            Err(_) => {
                lossy = name.display_lossy().to_string();
                lossy.as_str()
            }
        };
        attach_shader(state, ctx, node, shader_name, named_shader_params)?;
    }

    let needs_pre_flush = named_enter.is_some()
        || named_behavior.is_some()
        || matches!(state_value, Some(LuaValue::String(_)));
    if queued_bindings > 0 && needs_pre_flush {
        let _span = crate::profile::span(|| "engine: element bindings first run".to_owned());
        let _ = flush_reactive(state, ctx, limits);
        queued_bindings = 0;
    }

    let (entering, entrance) = match named_enter {
        Some(enter) => enter_values(state, ctx, node, enter)?,
        None => (Vec::new(), None),
    };
    if let Some(behavior) = named_behavior {
        configure_behaviors(state, ctx, node, behavior)?;
    }
    for (property, settled) in entering {
        match entrance {
            Some(timing) => {
                let mut state = state.borrow_mut();
                let start = state
                    .scene()
                    .current(node, &property)
                    .map_err(|error| error.to_string())?
                    .clone();
                state
                    .scene_mut()
                    .animate_from(node, &property, start, settled, timing)
                    .map_err(|error| error.to_string())?;
            }
            None => assign_scene_property(&mut state.borrow_mut(), node, &property, settled)?,
        }
    }
    if let Some(exit) = named_exit {
        configure_exit(state, ctx, node, exit)?;
    }
    if let Some(value) = named_loop {
        match value {
            LuaValue::Function(Function::Closure(closure)) => {
                queue_loop_binding(state, ctx, node, closure);
                queued_bindings += 1;
            }
            value => {
                let value = lua_to_scene(ctx, value, 0)?;
                morf_runtime::animation::loops::apply_loops(
                    &mut *state.borrow_mut(),
                    node,
                    &value,
                )?;
            }
        }
    }
    children.sort_by_key(|(index, _)| *index);
    for (_, child) in children {
        state
            .borrow_mut()
            .scene_mut()
            .reparent(child, Some(node))
            .map_err(|error| error.to_string())?;
    }
    if let Some(selector) = state_selector {
        if state_value.is_some() {
            return Err("states with `when` choose themselves; drop `state`".into());
        }
        queue_state_binding(state, ctx, node, selector);
        queued_bindings += 1;
    }
    if let Some(value) = state_value {
        match value {
            LuaValue::Function(Function::Closure(closure)) => {
                queue_state_binding(state, ctx, node, closure);
                queued_bindings += 1;
            }
            LuaValue::String(name) => {
                let mut remaining = limits.frame_fuel;
                let lossy;
                let state_name = match name.to_str() {
                    Ok(s) => s,
                    Err(_) => {
                        lossy = name.display_lossy().to_string();
                        lossy.as_str()
                    }
                };
                apply_state(state, ctx, limits, &mut remaining, node, state_name)?;
            }
            _ => return Err("state must be a string or binding function".into()),
        }
    }
    if queued_bindings > 0 && !state.borrow().reactive().in_batch() {
        let _span = crate::profile::span(|| "engine: element bindings first run".to_owned());
        let _ = flush_reactive(state, ctx, limits);
    }
    Ok(())
}

/// `stretch` on any node, `track` on a field layer and `hit_shape` on a
/// MouseArea: settings the engine keeps beside the node rather than as
/// properties, because they name another node or are a spring the engine
/// runs, and almost no node has one. Written at construction or later
/// through the node, the same way.
pub(crate) fn assign_engine_relation<'gc>(
    state: &mut ReactiveState,
    ctx: Context<'gc>,
    node: NodeHandle,
    property: &str,
    value: LuaValue<'gc>,
) -> Result<(), String> {
    match property {
        "shortcuts" => {
            let shortcuts = crate::runtime::shortcut::read_table(ctx, value)?;
            state.shortcuts_mut().set(node, shortcuts);
        }
        "stretch" => {
            if matches!(value, LuaValue::Function(_)) {
                return Err("stretch is a setting, not a binding: give it a table or true".into());
            }
            let spec = morf_scene::Stretch::from_value(&lua_to_scene(ctx, value, 0)?)?;
            state
                .scene_mut()
                .set_stretch(node, spec)
                .map_err(|error| error.to_string())?;
        }
        // A node is kept as the mask (and moved under this one); a table is
        // a gradient, which replaces it; nothing takes either away.
        "mask" => match value {
            LuaValue::UserData(userdata) => {
                let mask = userdata
                    .downcast_static::<NodeToken>()
                    .map_err(|_| "mask must be a morf node, a table or nil".to_owned())?
                    .handle;
                state
                    .scene_mut()
                    .set_mask(node, Some(mask))
                    .map_err(|error| error.to_string())?;
            }
            LuaValue::Nil | LuaValue::Boolean(false) | LuaValue::Table(_) => {
                state
                    .scene_mut()
                    .set_mask(node, None)
                    .map_err(|error| error.to_string())?;
                let value = match value {
                    LuaValue::Table(_) => lua_to_scene(ctx, value, 0)?,
                    _ => morf_scene::Value::Nil,
                };
                crate::api::ui::scene::assign_scene_property(state, node, "mask", value)?;
            }
            _ => return Err("mask must be a morf node, a table or nil".to_owned()),
        },
        "hit_shape" => {
            let element = state
                .scene()
                .element(node)
                .map_err(|error| error.to_string())?;
            if element != morf_scene::Element::MouseArea {
                return Err(format!("unknown {element:?} property `hit_shape`"));
            }
            let shape = node_or_nil(value, "hit_shape")?;
            state
                .scene_mut()
                .set_hit_shape(node, shape)
                .map_err(|error| error.to_string())?;
        }
        _ => {
            let element = state
                .scene()
                .element(node)
                .map_err(|error| error.to_string())?;
            if element != morf_scene::Element::SdfShape {
                return Err(format!("unknown {element:?} property `track`"));
            }
            let target = node_or_nil(value, "track")?;
            state
                .scene_mut()
                .set_track(node, target)
                .map_err(|error| error.to_string())?;
        }
    }
    state.revisions_mut().bump_scene();
    state.tracking_mut().defer_flush();
    Ok(())
}

/// The node a relation names, or none for `nil` and `false`.
fn node_or_nil(value: LuaValue<'_>, what: &str) -> Result<Option<NodeHandle>, String> {
    match value {
        LuaValue::Nil | LuaValue::Boolean(false) => Ok(None),
        LuaValue::UserData(userdata) => Ok(Some(
            userdata
                .downcast_static::<NodeToken>()
                .map_err(|_| format!("{what} must be a morf node or nil"))?
                .handle,
        )),
        _ => Err(format!("{what} must be a morf node or nil")),
    }
}

pub(crate) fn handler_event(property: &str) -> Option<UiEvent> {
    if !property.as_bytes().starts_with(b"on_") {
        return None;
    }
    match property {
        "on_entered" => Some(UiEvent::PointerEntered),
        "on_exited" => Some(UiEvent::PointerExited),
        "on_position_changed" => Some(UiEvent::PointerMoved),
        "on_pressed" => Some(UiEvent::Pressed),
        "on_released" => Some(UiEvent::Released),
        "on_clicked" => Some(UiEvent::Clicked),
        "on_drag_started" => Some(UiEvent::DragStarted),
        "on_dragged" => Some(UiEvent::Dragged),
        "on_drag_finished" => Some(UiEvent::DragFinished),
        "on_wheel" => Some(UiEvent::Wheel),
        "on_key_pressed" => Some(UiEvent::KeyPressed),
        "on_key_released" => Some(UiEvent::KeyReleased),
        "on_touch_pressed" => Some(UiEvent::TouchPressed),
        "on_touch_moved" => Some(UiEvent::TouchMoved),
        "on_touch_released" => Some(UiEvent::TouchReleased),
        "on_touch_canceled" => Some(UiEvent::TouchCanceled),
        "on_moved" => Some(UiEvent::DropMoved),
        "on_dropped" => Some(UiEvent::Dropped),
        "on_text_changed" => Some(UiEvent::TextChanged),
        "on_accepted" => Some(UiEvent::Accepted),
        "on_escape" => Some(UiEvent::Escape),
        "on_focus_changed" => Some(UiEvent::FocusChanged),
        "on_link" => Some(UiEvent::LinkActivated),
        "on_long_pressed" => Some(UiEvent::LongPressed),
        "on_double_clicked" => Some(UiEvent::DoubleClicked),
        "on_swiped" => Some(UiEvent::Swiped),
        "on_pinched" => Some(UiEvent::Pinched),
        "on_edge_swiped" => Some(UiEvent::EdgeSwiped),
        "on_panned" => Some(UiEvent::Panned),
        "on_edge_panned" => Some(UiEvent::EdgePanned),
        "on_two_finger_panned" => Some(UiEvent::TwoFingerPanned),
        "on_accessible_action" => Some(UiEvent::AccessibleAction),
        _ => None,
    }
}
