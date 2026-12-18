//! `morf.kit.native`: direct Lua bindings over `morf_kit::NativeKit`.

use std::cell::RefCell;
use std::rc::Rc;

use luna::{
    Callback, CallbackReturn, Context, StashedTable, Table, UserRef, Value as LuaValue, Variadic,
};
use morf_kit::{Effects, NativeKit};
use morf_scene::{FastMap, NodeHandle};
use morf_value::IpcValue;

use crate::api::ui::scene::HostError;
use crate::value::ipc::{IpcFromLua, IpcToLua};
use crate::value::tokens::NodeToken;

/// Pre-stashed immutable empty tables reused across no-op effects.
#[derive(Clone)]
struct EmptyShapes {
    empty_table: StashedTable,
    empty_effects_false: StashedTable,
    empty_effects_true: StashedTable,
}

impl EmptyShapes {
    fn new(ctx: Context<'_>) -> Self {
        let empty = Table::new(&ctx);
        let mk_effects = |handled: bool| {
            let t = Table::new(&ctx);
            t.set_field(ctx, "state", empty);
            t.set_field(ctx, "signals", empty);
            t.set_field(ctx, "handled", handled);
            t.set_field(ctx, "others", empty);
            ctx.stash(t)
        };
        Self {
            empty_table: ctx.stash(empty),
            empty_effects_false: mk_effects(false),
            empty_effects_true: mk_effects(true),
        }
    }
}

/// Converts `Effects` directly to a Lua table, reusing empty shapes when possible.
fn effects_to_lua<'gc>(
    ctx: Context<'gc>,
    effects: Effects,
    shapes: &EmptyShapes,
    color_mt: Option<&StashedTable>,
) -> Table<'gc> {
    if effects.is_empty() {
        return if effects.handled {
            ctx.fetch(&shapes.empty_effects_true)
        } else {
            ctx.fetch(&shapes.empty_effects_false)
        };
    }
    let out = Table::new(&ctx);
    let state = if effects.changed.is_empty() {
        ctx.fetch(&shapes.empty_table)
    } else {
        let t = Table::new(&ctx);
        for (field, value) in effects.changed {
            let _ = t.set(
                ctx,
                ctx.intern(field.as_bytes()),
                value.to_lua_with(ctx, color_mt),
            );
        }
        t
    };
    let signals = if effects.signals.is_empty() {
        ctx.fetch(&shapes.empty_table)
    } else {
        let t = Table::new(&ctx);
        for (i, (name, args)) in effects.signals.into_iter().enumerate() {
            let row = Table::new(&ctx);
            let _ = row.set(ctx, 1i64, ctx.intern(name.as_bytes()));
            for (j, arg) in args.into_iter().enumerate() {
                let _ = row.set(ctx, j as i64 + 2, arg.to_lua_with(ctx, color_mt));
            }
            let _ = t.set(ctx, i as i64 + 1, row);
        }
        t
    };
    let others = if effects.others.is_empty() {
        ctx.fetch(&shapes.empty_table)
    } else {
        let t = Table::new(&ctx);
        for (i, (id, other)) in effects.others.into_iter().enumerate() {
            let pair = Table::new(&ctx);
            let _ = pair.set(ctx, 1i64, id);
            let _ = pair.set(ctx, 2i64, effects_to_lua(ctx, other, shapes, color_mt));
            let _ = t.set(ctx, i as i64 + 1, pair);
        }
        t
    };
    out.set_field(ctx, "state", state);
    out.set_field(ctx, "signals", signals);
    out.set_field(ctx, "handled", effects.handled);
    out.set_field(ctx, "others", others);
    out
}

fn id_from_lua(value: LuaValue<'_>) -> Result<i64, HostError> {
    match value {
        LuaValue::Integer(id) => Ok(id),
        LuaValue::Number(id) => Ok(id as i64),
        _ => Err(HostError("expected a control id".to_owned())),
    }
}

fn lua_number(value: LuaValue<'_>, what: &str) -> Result<f64, HostError> {
    match value {
        LuaValue::Integer(n) => Ok(n as f64),
        LuaValue::Number(n) if n.is_finite() => Ok(n),
        _ => Err(HostError(format!("{what} must be a number"))),
    }
}

fn lua_sides<'gc>(ctx: Context<'gc>, value: LuaValue<'gc>) -> [f64; 4] {
    match value {
        LuaValue::Table(table) => {
            let n = |i: i64| match table.get_value(ctx, i) {
                LuaValue::Integer(v) => v as f64,
                LuaValue::Number(v) if v.is_finite() => v,
                _ => 0.0,
            };
            [n(1), n(2), n(3), n(4)]
        }
        LuaValue::Integer(v) => [v as f64; 4],
        LuaValue::Number(v) if v.is_finite() => [v; 4],
        _ => [0.0; 4],
    }
}

/// Makes `morf.kit.native` available to every runtime made afterwards.
pub fn register() {
    crate::register_extension(install);
}

fn install(runtime: &mut crate::Runtime) {
    let kit = NativeKit::default();
    runtime.add_native_module("morf.kit.native", kit.functions());
    let owned: Rc<RefCell<FastMap<NodeHandle, Vec<i64>>>> = Rc::default();
    runtime.on_nodes_removed({
        let (kit, owned) = (kit.clone(), Rc::clone(&owned));
        Rc::new(move |removed| {
            let mut owned = owned.borrow_mut();
            for node in removed {
                for id in owned.remove(node).unwrap_or_default() {
                    kit.drop_control(id);
                }
            }
        })
    });
    let state_cell = Rc::clone(&runtime.reactive);
    runtime.lua.enter(|ctx| {
        let Ok(package) = ctx.get_global::<Table>("package") else {
            return;
        };
        let LuaValue::Table(loaded) = package.get_value(ctx, "loaded") else {
            return;
        };
        let LuaValue::Table(module) = loaded.get_value(ctx, "morf.kit.native") else {
            return;
        };
        let shapes = EmptyShapes::new(ctx);
        let color_mt = state_cell.borrow().metatables().color_ref().cloned();

        let new_fn = Callback::from_fn(&ctx, {
            let (kit, shapes, color_mt) = (kit.clone(), shapes.clone(), color_mt.clone());
            move |ctx, _, mut stack| {
                let (name_val, settings_val): (luna::String, Option<Table>) = stack.consume(ctx)?;
                let lossy;
                let name = match name_val.to_str() {
                    Ok(s) => s,
                    Err(_) => {
                        lossy = name_val.display_lossy().to_string();
                        lossy.as_str()
                    }
                };
                let mut settings = Vec::new();
                if let Some(table) = settings_val {
                    for (k, v) in table.iter(ctx) {
                        if let LuaValue::String(ks) = k {
                            let field = match ks.to_str() {
                                Ok(s) => s.to_owned(),
                                Err(_) => ks.display_lossy().to_string(),
                            };
                            settings
                                .push((field, IpcValue::from_lua_deep(ctx, v).map_err(HostError)?));
                        }
                    }
                }
                let (id, state_fields, effects) =
                    kit.create(name, &mut settings).map_err(HostError)?;
                let state_table = Table::new(&ctx);
                for (field, value) in state_fields {
                    let _ = state_table.set(
                        ctx,
                        ctx.intern(field.as_bytes()),
                        value.to_lua_with(ctx, color_mt.as_ref()),
                    );
                }
                let effects_table = effects_to_lua(ctx, effects, &shapes, color_mt.as_ref());
                stack.replace(ctx, (id, state_table, effects_table));
                Ok(CallbackReturn::Return)
            }
        });
        module.set_field(ctx, "new", new_fn);

        let send_fn = Callback::from_fn(&ctx, {
            let (kit, shapes, color_mt) = (kit.clone(), shapes.clone(), color_mt.clone());
            move |ctx, _, mut stack| {
                let args: Variadic<Vec<LuaValue>> = stack.consume(ctx)?;
                let id = id_from_lua(args.first().copied().unwrap_or(LuaValue::Nil))?;
                let LuaValue::String(event_val) = args.get(1).copied().unwrap_or(LuaValue::Nil)
                else {
                    return Err(HostError("kit.send wants an event name".to_owned()).into());
                };
                let lossy;
                let event = match event_val.to_str() {
                    Ok(s) => s,
                    Err(_) => {
                        lossy = event_val.display_lossy().to_string();
                        lossy.as_str()
                    }
                };
                let mut ipc_args = Vec::with_capacity(args.len().saturating_sub(2));
                for &val in args.iter().skip(2) {
                    ipc_args.push(IpcValue::from_lua_deep(ctx, val).map_err(HostError)?);
                }
                let effects = kit.send(id, event, &ipc_args).map_err(HostError)?;
                stack.replace(
                    ctx,
                    effects_to_lua(ctx, effects, &shapes, color_mt.as_ref()),
                );
                Ok(CallbackReturn::Return)
            }
        });
        module.set_field(ctx, "send", send_fn);

        let configure_fn = Callback::from_fn(&ctx, {
            let (kit, shapes, color_mt) = (kit.clone(), shapes.clone(), color_mt.clone());
            move |ctx, _, mut stack| {
                let (id_val, field_val, value): (LuaValue, luna::String, LuaValue) =
                    stack.consume(ctx)?;
                let id = id_from_lua(id_val)?;
                let lossy;
                let field = match field_val.to_str() {
                    Ok(s) => s,
                    Err(_) => {
                        lossy = field_val.display_lossy().to_string();
                        lossy.as_str()
                    }
                };
                let ipc_value = IpcValue::from_lua_deep(ctx, value).map_err(HostError)?;
                let effects = kit.configure(id, field, &ipc_value).map_err(HostError)?;
                stack.replace(
                    ctx,
                    effects_to_lua(ctx, effects, &shapes, color_mt.as_ref()),
                );
                Ok(CallbackReturn::Return)
            }
        });
        module.set_field(ctx, "configure", configure_fn);

        let state_fn = Callback::from_fn(&ctx, {
            let (kit, color_mt) = (kit.clone(), color_mt.clone());
            move |ctx, _, mut stack| {
                let id = id_from_lua(stack.consume(ctx)?)?;
                let fields = kit.state(id).map_err(HostError)?;
                let out = Table::new(&ctx);
                for (field, value) in fields {
                    let _ = out.set(
                        ctx,
                        ctx.intern(field.as_bytes()),
                        value.to_lua_with(ctx, color_mt.as_ref()),
                    );
                }
                stack.replace(ctx, out);
                Ok(CallbackReturn::Return)
            }
        });
        module.set_field(ctx, "state", state_fn);

        let accessible_fn = Callback::from_fn(&ctx, {
            let (kit, color_mt) = (kit.clone(), color_mt.clone());
            move |ctx, _, mut stack| {
                let (id_val, role_val): (LuaValue, LuaValue) = stack.consume(ctx)?;
                let id = id_from_lua(id_val)?;
                let lossy;
                let role = match role_val {
                    LuaValue::String(s) => match s.to_str() {
                        Ok(s) => s,
                        Err(_) => {
                            lossy = s.display_lossy().to_string();
                            lossy.as_str()
                        }
                    },
                    _ => "group",
                };
                let states = kit.accessible(id, role).map_err(HostError)?;
                let out = Table::new(&ctx);
                for (field, value) in states {
                    let _ = out.set(
                        ctx,
                        ctx.intern(field.as_bytes()),
                        value.to_lua_with(ctx, color_mt.as_ref()),
                    );
                }
                stack.replace(ctx, out);
                Ok(CallbackReturn::Return)
            }
        });
        module.set_field(ctx, "accessible", accessible_fn);

        let drop_fn = Callback::from_fn(&ctx, {
            let kit = kit.clone();
            move |ctx, _, mut stack| {
                let id = id_from_lua(stack.consume(ctx)?)?;
                kit.drop_control(id);
                Ok(CallbackReturn::Return)
            }
        });
        module.set_field(ctx, "drop", drop_fn);

        let count_fn = Callback::from_fn(&ctx, {
            let kit = kit.clone();
            move |ctx, _, mut stack| {
                stack.replace(ctx, kit.count());
                Ok(CallbackReturn::Return)
            }
        });
        module.set_field(ctx, "count", count_fn);

        let role_fn = Callback::from_fn(&ctx, |ctx, _, mut stack| {
            let (arch_val, widget_val, checkable): (luna::String, LuaValue, LuaValue) =
                stack.consume(ctx)?;
            let arch = arch_val.to_str().unwrap_or("");
            let widget = match widget_val {
                LuaValue::String(w) => w.to_str().unwrap_or(""),
                _ => "",
            };
            let role =
                morf_kit::role_of(arch, widget, matches!(checkable, LuaValue::Boolean(true)));
            let item = morf_kit::item_role(arch, widget)
                .map(|r| LuaValue::String(ctx.intern(r.as_bytes())))
                .unwrap_or(LuaValue::Nil);
            stack.replace(ctx, (role, item));
            Ok(CallbackReturn::Return)
        });
        module.set_field(ctx, "role", role_fn);

        let slots_fn = Callback::from_fn(&ctx, |ctx, _, mut stack| {
            let name_val: luna::String = stack.consume(ctx)?;
            let name = name_val.to_str().unwrap_or("");
            let slots = morf_kit::slots_of(name)
                .ok_or_else(|| HostError(format!("no archetype {name}")))?;
            let out = Table::new(&ctx);
            for (i, slot) in slots.iter().enumerate() {
                let _ = out.set(ctx, i as i64 + 1, ctx.intern(slot.as_bytes()));
            }
            stack.replace(ctx, out);
            Ok(CallbackReturn::Return)
        });
        module.set_field(ctx, "slots", slots_fn);

        let implicit_size_fn = Callback::from_fn(&ctx, |ctx, _, mut stack| {
            let (bw, bh, cw, ch, padding, insets): (
                LuaValue,
                LuaValue,
                LuaValue,
                LuaValue,
                LuaValue,
                LuaValue,
            ) = stack.consume(ctx)?;
            let (w, h) = morf_kit::implicit_size(
                (
                    lua_number(bw, "background width")?,
                    lua_number(bh, "background height")?,
                ),
                (
                    lua_number(cw, "content width")?,
                    lua_number(ch, "content height")?,
                ),
                lua_sides(ctx, padding),
                lua_sides(ctx, insets),
            );
            stack.replace(ctx, (w, h));
            Ok(CallbackReturn::Return)
        });
        module.set_field(ctx, "implicit_size", implicit_size_fn);

        let style_dark_fn = Callback::from_fn(&ctx, |ctx, _, mut stack| {
            let (scheme_val, sys_val): (LuaValue, LuaValue) = stack.consume(ctx)?;
            let scheme = match scheme_val {
                LuaValue::String(s) => s.to_str().unwrap_or("default"),
                _ => "default",
            };
            let system = match sys_val {
                LuaValue::String(s) => s.to_str().unwrap_or("none"),
                _ => "none",
            };
            let dark = morf_kit::is_dark(scheme, system).map_err(HostError)?;
            stack.replace(ctx, dark);
            Ok(CallbackReturn::Return)
        });
        module.set_field(ctx, "style_dark", style_dark_fn);

        let own = Callback::from_fn(&ctx, move |ctx, _, mut stack| {
            let (id, node): (i64, UserRef<NodeToken>) = stack.consume(ctx)?;
            let mut owned = owned.borrow_mut();
            let ids = owned.entry(node.handle).or_default();
            ids.retain(|id| kit.alive(*id));
            ids.push(id);
            Ok(CallbackReturn::Return)
        });
        module.set_field(ctx, "own", own);
    });
}
