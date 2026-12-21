//! The metatable every node handle shares: properties read and written
//! through it, its methods, and the properties the runtime keeps for itself.

use super::*;

pub(crate) fn node_metatable<'gc>(
    ctx: Context<'gc>,
    state: Rc<StateCell<ReactiveState>>,
) -> Table<'gc> {
    let read_state = Rc::clone(&state);
    let index = Callback::from_fn(&ctx, move |ctx, _, mut stack| {
        let (node, key_val): (UserRef<NodeToken>, luna::String) = stack.consume(ctx)?;
        let lossy;
        let key = match key_val.to_str() {
            Ok(s) => s,
            Err(_) => {
                lossy = key_val.display_lossy().to_string();
                lossy.as_str()
            }
        };
        let element = read_state
            .borrow()
            .scene()
            .element(node.handle)
            .map_err(|error| HostError(error.to_string()))?;
        if key == "item" && element == Element::Loader {
            let child = read_state
                .borrow()
                .scene()
                .children(node.handle)
                .map_err(|error| HostError(error.to_string()))?
                .first()
                .copied();
            match child {
                Some(child) => {
                    stack.replace(ctx, node_userdata(ctx, Rc::clone(&read_state), child))
                }
                None => stack.replace(ctx, LuaValue::Nil),
            }
            return Ok(CallbackReturn::Return);
        }
        if element == Element::TextInput
            && let Some(method) = text_input_method(ctx, &read_state, key)
        {
            stack.replace(ctx, method);
            return Ok(CallbackReturn::Return);
        }
        if element == Element::Terminal
            && let Some(method) = terminal_method(ctx, &read_state, key)
        {
            stack.replace(ctx, method);
            return Ok(CallbackReturn::Return);
        }
        if (key == "track" && element == Element::SdfShape)
            || (key == "hit_shape" && element == Element::MouseArea)
        {
            let scene_state = read_state.borrow();
            let target = match key {
                "track" => scene_state.scene().track(node.handle),
                _ => scene_state.scene().hit_shape(node.handle),
            };
            drop(scene_state);
            match target {
                Some(target) => {
                    stack.replace(ctx, node_userdata(ctx, Rc::clone(&read_state), target))
                }
                None => stack.replace(ctx, LuaValue::Nil),
            }
            return Ok(CallbackReturn::Return);
        }
        if key == "mask" {
            let mask = read_state.borrow().scene().mask(node.handle);
            if let Some(mask) = mask {
                stack.replace(ctx, node_userdata(ctx, Rc::clone(&read_state), mask));
                return Ok(CallbackReturn::Return);
            }
        }
        if key == CONTAINS_POINTER {
            note_read_str(&read_state, node.handle, CONTAINS_POINTER, false);
            let value = match read_state.try_borrow_mut() {
                Ok(mut state) => state.events_mut().pointer_watch.read(node.handle),
                Err(_) => read_state
                    .borrow()
                    .events()
                    .pointer_watch
                    .read_lent(node.handle),
            };
            stack.replace(ctx, LuaValue::Boolean(value));
            return Ok(CallbackReturn::Return);
        }
        if key == "stretch" {
            let stretch = read_state.borrow().scene().stretch(node.handle);
            let value = match stretch {
                Some(stretch) => SceneValue::Map(
                    [
                        ("stiffness", stretch.stiffness),
                        ("damping", stretch.damping),
                        ("scale", stretch.scale),
                        ("max", stretch.max),
                    ]
                    .into_iter()
                    .map(|(key, value)| (key.to_owned(), SceneValue::Number(value)))
                    .collect(),
                ),
                None => SceneValue::Nil,
            };
            stack.replace(ctx, scene_to_lua(ctx, &value).map_err(HostError)?);
            return Ok(CallbackReturn::Return);
        }
        let key = if key == "active_async" && element == Element::Loader {
            "active"
        } else {
            key
        };
        if key == "effective_direction" {
            note_read_str(&read_state, node.handle, LAYOUT_SIZE, false);
            let rtl = read_state.borrow().scene().is_rtl(node.handle);
            stack.replace(ctx, if rtl { "rtl" } else { "ltr" });
            return Ok(CallbackReturn::Return);
        }
        if let Some(axis) = key.strip_prefix("layout_")
            && matches!(axis, "x" | "y" | "width" | "height")
        {
            let which = if matches!(axis, "x" | "y") {
                LAYOUT_POSITION
            } else {
                LAYOUT_SIZE
            };
            note_read_str(&read_state, node.handle, which, false);
            let state = read_state.borrow();
            let value =
                state
                    .transform_tracker()
                    .geometry(node.handle)
                    .map_or(LuaValue::Nil, |geometry| {
                        LuaValue::Number(match axis {
                            "x" => geometry.x,
                            "y" => geometry.y,
                            "width" => geometry.width,
                            _ => geometry.height,
                        })
                    });
            stack.replace(ctx, value);
            return Ok(CallbackReturn::Return);
        }
        let (property, target) = key
            .strip_suffix("_target")
            .map_or((key, false), |property| (property, true));
        let lua_value = {
            let state = read_state.borrow();
            let result = if target {
                state.scene().target(node.handle, property)
            } else {
                state.scene().current(node.handle, property)
            };
            let value = match result {
                Ok(value) => value,
                Err(morf_scene::SceneError::UnknownProperty { .. }) => {
                    return Err(HostError(format!("unknown node property `{key}`")).into());
                }
                Err(error) => return Err(HostError(error.to_string()).into()),
            };
            scene_to_lua_with(ctx, value, state.metatables().color_ref()).map_err(HostError)?
        };
        note_read_str(&read_state, node.handle, property, target);
        stack.replace(ctx, lua_value);
        Ok(CallbackReturn::Return)
    });
    let new_index = Callback::from_fn(&ctx, move |ctx, _, mut stack| {
        let (node, key_val, value): (UserRef<NodeToken>, luna::String, LuaValue) =
            stack.consume(ctx)?;
        let lossy;
        let property = match key_val.to_str() {
            Ok(s) => s,
            Err(_) => {
                lossy = key_val.display_lossy().to_string();
                lossy.as_str()
            }
        };
        if let Some(event) = crate::api::ui::configure::handler_event(property) {
            let mut state = state.try_borrow_mut().map_err(|_| {
                HostError("nodes cannot be written to from inside a layout function".to_owned())
            })?;
            match value {
                LuaValue::Function(luna::Function::Closure(closure)) => {
                    state.events_mut().set(
                        node.handle,
                        event,
                        Some(crate::vm::handler_store::register(ctx.stash(closure))),
                    );
                }
                LuaValue::Nil => {
                    state.events_mut().set(node.handle, event, None);
                }
                _ => return Err(HostError(format!("{property} must be a function or nil")).into()),
            }
            return Ok(CallbackReturn::Return);
        }
        if matches!(
            property,
            "stretch" | "track" | "hit_shape" | "mask" | "shortcuts"
        ) {
            let mut state = state.try_borrow_mut().map_err(|_| {
                HostError("nodes cannot be written to from inside a layout function".to_owned())
            })?;
            crate::api::ui::configure::assign_engine_relation(
                &mut state,
                ctx,
                node.handle,
                property,
                value,
            )
            .map_err(HostError)?;
            return Ok(CallbackReturn::Return);
        }
        let value = match value {
            LuaValue::Table(table) if crate::api::ui::configure_states::binds_inside(property) => {
                let limits = state.try_borrow().map(|s| *s.limits()).map_err(|_| {
                    HostError("nodes cannot be written to from inside a layout function".to_owned())
                })?;
                match crate::api::ui::configure_states::table_binding(&state, ctx, table, limits)
                    .map_err(HostError)?
                {
                    Some(closure) => LuaValue::Function(luna::Function::Closure(closure)),
                    None => value,
                }
            }
            LuaValue::Nil
                if matches!(
                    property,
                    "accessible_name" | "accessible_description" | "accessible_role"
                ) =>
            {
                LuaValue::String(ctx.intern(b""))
            }
            _ => value,
        };
        if let LuaValue::Function(luna::Function::Closure(closure)) = value {
            {
                let state = state.try_borrow().map_err(|_| {
                    HostError("nodes cannot be written to from inside a layout function".to_owned())
                })?;
                refuse_runtime_owned(&state, node.handle, property).map_err(HostError)?;
                refuse_claimed(&state, node.handle, property).map_err(HostError)?;
                if !state
                    .scene()
                    .has_property(node.handle, property)
                    .map_err(|error| HostError(error.to_string()))?
                {
                    let element = state
                        .scene()
                        .element(node.handle)
                        .map_err(|error| HostError(error.to_string()))?;
                    return Err(
                        HostError(format!("unknown {element:?} property `{property}`")).into(),
                    );
                }
            }
            crate::api::ui::bindings::rebind_property(
                &state,
                ctx,
                node.handle,
                property.to_owned(),
                closure,
            );
            return Ok(CallbackReturn::Return);
        }
        let value = lua_to_scene(ctx, value, 0).map_err(HostError)?;
        let mut state = state.try_borrow_mut().map_err(|_| {
            HostError("nodes cannot be written to from inside a layout function".to_owned())
        })?;
        refuse_runtime_owned(&state, node.handle, property).map_err(HostError)?;
        assign_scene_property(&mut state, node.handle, property, value).map_err(HostError)?;
        if state.scene().element(node.handle).ok() == Some(Element::TextInput) {
            crate::runtime::text_inputs::pull(&mut *state, node.handle);
            if property == "focus" {
                crate::runtime::text_inputs::reconcile_focus(&mut *state);
            }
        }
        Ok(CallbackReturn::Return)
    });
    let eq = Callback::from_fn(&ctx, |ctx, _, mut stack| {
        let (a, b): (LuaValue, LuaValue) = stack.consume(ctx)?;
        let same = match (a, b) {
            (LuaValue::UserData(a), LuaValue::UserData(b)) => {
                match (
                    a.downcast_static::<NodeToken>(),
                    b.downcast_static::<NodeToken>(),
                ) {
                    (Ok(a), Ok(b)) => a.handle == b.handle,
                    _ => false,
                }
            }
            _ => false,
        };
        stack.replace(ctx, same);
        Ok(CallbackReturn::Return)
    });
    let metatable = Table::new(&ctx);
    metatable.set_field(ctx, "__index", index);
    metatable.set_field(ctx, "__newindex", new_index);
    metatable.set_field(ctx, "__eq", eq);
    metatable
}

/// Refuses a configuration's write to a property the runtime keeps: a
/// `MouseArea`'s `hovered` and `pressed` say what the pointer is doing, and
/// a write would only be undone by the next pointer event.
pub(crate) fn refuse_runtime_owned(
    state: &ReactiveState,
    node: NodeHandle,
    property: &str,
) -> Result<(), String> {
    if matches!(property, "focused" | "visual_focus") {
        return Err(format!(
            "`{property}` is read-only: focus sets it (morf.focus.set moves focus)"
        ));
    }
    if property == CONTAINS_POINTER {
        return Err("`contains_pointer` is read-only: the pointer sets it".to_owned());
    }
    if matches!(property, "hovered" | "pressed")
        && state.scene().element(node).ok() == Some(Element::MouseArea)
    {
        return Err(format!(
            "MouseArea `{property}` is read-only: the pointer sets it"
        ));
    }
    if property == "links" && state.scene().element(node).ok() == Some(Element::Text) {
        return Err("Text `links` is read-only: the layout says where they are".to_owned());
    }
    if matches!(property, "status" | "error" | "frame_count")
        && state.scene().element(node).ok() == Some(Element::Image)
    {
        return Err(format!(
            "Image `{property}` is read-only: the runtime says what became of the source"
        ));
    }
    if matches!(
        property,
        "columns" | "rows" | "title" | "running" | "exit_code"
    ) && state.scene().element(node).ok() == Some(Element::Terminal)
    {
        return Err(format!(
            "Terminal `{property}` is read-only: the terminal and its program set it"
        ));
    }
    Ok(())
}

/// Records a property read for the active effect or layout hook without allocating unless needed.
fn note_read_str(cell: &StateCell<ReactiveState>, node: NodeHandle, property: &str, target: bool) {
    let Ok(mut state) = cell.try_borrow_mut() else {
        if let Ok(state) = cell.try_borrow() {
            state
                .layout_hooks()
                .note_read((node, property.to_owned(), target));
        }
        return;
    };
    if !state.tracking().capturing() {
        return;
    }
    let signal = state.tracking().property_signal_for(node, property, target);
    if let Some(active) = state.tracking_mut().capture() {
        match signal {
            Some(signal) => {
                active.reads.insert(signal);
            }
            None => {
                active
                    .property_reads
                    .insert((node, property.to_owned(), target));
            }
        }
    }
}
