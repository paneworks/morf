use luna::{Callback, CallbackReturn, Context, Table, UserData, UserRef, Value as LuaValue};
use std::rc::Rc;

use crate::{
    api::ui::bindings::*, api::ui::scene::*, runtime::helpers::*, runtime::host_types::*,
    runtime::state::*, vm::types::*,
};

pub(crate) fn install_signal_api<'gc>(
    ctx: Context<'gc>,
    state: Rc<StateCell<ReactiveState>>,
    morf: Table<'gc>,
    limits: Limits,
) {
    let get = Callback::from_fn(&ctx, {
        let state = Rc::clone(&state);
        move |ctx, _, mut stack| {
            let signal: UserRef<SignalToken> = stack.consume(ctx)?;
            let mut state = state.borrow_mut();
            let lua_value = if let Some(active) = state.tracking_mut().capture() {
                active.reads.insert(signal.id);
                if let Some((_, written)) =
                    active.writes.iter().rev().find(|(id, _)| *id == signal.id)
                {
                    let written = written.clone();
                    written.to_lua_with(ctx, state.metatables().color_ref())
                } else {
                    let value = state
                        .reactive()
                        .value(signal.id)
                        .ok_or_else(|| HostError("stale reactive signal".to_owned()))?;
                    value.to_lua_with(ctx, state.metatables().color_ref())
                }
            } else {
                let value = state
                    .reactive()
                    .value(signal.id)
                    .ok_or_else(|| HostError("stale reactive signal".to_owned()))?;
                value.to_lua_with(ctx, state.metatables().color_ref())
            };
            stack.replace(ctx, lua_value);
            Ok(CallbackReturn::Return)
        }
    });

    let set = Callback::from_fn(&ctx, {
        let state = Rc::clone(&state);
        move |ctx, _, mut stack| {
            let (signal, value): (UserRef<SignalToken>, LuaValue) = stack.consume(ctx)?;
            let value = IpcValue::from_lua_deep(ctx, value).map_err(HostError)?;
            {
                let mut state = state.borrow_mut();
                if let Some(active) = state.tracking_mut().capture() {
                    active.writes.push((signal.id, value));
                    stack.replace(ctx, true);
                    return Ok(CallbackReturn::Return);
                }
                state
                    .reactive_mut()
                    .write(signal.id, value)
                    .map_err(HostError)?;
                state.shared_mut().note_write(signal.id);
                // Inside a handler the write is enough: the graph is flushed
                // once, when the handler returns, however many writes it made.
                if state.tracking().in_handler() || state.reactive().in_batch() {
                    state.tracking_mut().defer_flush();
                    stack.replace(ctx, true);
                    return Ok(CallbackReturn::Return);
                }
            }
            replace_status(ctx, &mut stack, flush_status(&state, ctx, limits));
            Ok(CallbackReturn::Return)
        }
    });

    let revision = Callback::from_fn(&ctx, {
        let state = Rc::clone(&state);
        move |ctx, _, mut stack| {
            let signal: UserRef<SignalToken> = stack.consume(ctx)?;
            let mut state = state.borrow_mut();
            let base = state
                .reactive()
                .revision(signal.id)
                .ok_or_else(|| HostError("stale reactive signal".to_owned()))?;
            let rev = if let Some(active) = state.tracking_mut().capture() {
                active.reads.insert(signal.id);
                let staged = active
                    .writes
                    .iter()
                    .filter(|(id, _)| *id == signal.id)
                    .count() as u64;
                base.wrapping_add(staged)
            } else {
                base
            };
            stack.replace(ctx, rev as i64);
            Ok(CallbackReturn::Return)
        }
    });

    let methods = Table::new(&ctx);
    methods.set_field(ctx, "get", get);
    methods.set_field(ctx, "set", set);
    methods.set_field(ctx, "revision", revision);
    let signal_metatable = Table::new(&ctx);
    signal_metatable.set_field(ctx, "__index", methods);
    let signal_metatable = ctx.stash(signal_metatable);
    // A signal only its owner writes (a claim's presence): read as any
    // other, and a `set` refused.
    let read_only = Table::new(&ctx);
    read_only.set_field(ctx, "get", get);
    read_only.set_field(ctx, "revision", revision);
    read_only.set_field(
        ctx,
        "set",
        Callback::from_fn(&ctx, |_, _, _| {
            Err(HostError("this signal is read-only: its owner moves it".to_owned()).into())
        }),
    );
    let read_only_metatable = Table::new(&ctx);
    read_only_metatable.set_field(ctx, "__index", read_only);
    state
        .borrow_mut()
        .metatables_mut()
        .set_read_only_signal(ctx.stash(read_only_metatable));

    let signal = Callback::from_fn(&ctx, {
        let state = Rc::clone(&state);
        let signal_metatable = signal_metatable.clone();
        move |ctx, _, mut stack| {
            let (name, value): (String, LuaValue) = stack.consume(ctx)?;
            let value = IpcValue::from_lua_deep(ctx, value).map_err(HostError)?;
            let id = {
                let mut state = state.borrow_mut();
                state
                    .reactive_mut()
                    .signal(name, value)
                    .ok_or_else(|| HostError(morf_runtime::reactive::GRAPH_RUNNING.to_owned()))?
            };
            let userdata = UserData::new_static(&ctx, SignalToken { id });
            userdata.set_metatable(ctx, Some(ctx.fetch(&signal_metatable)));
            stack.replace(ctx, userdata);
            Ok(CallbackReturn::Return)
        }
    });

    let reloadable = Callback::from_fn(&ctx, {
        let state = Rc::clone(&state);
        let signal_metatable = signal_metatable.clone();
        move |ctx, _, mut stack| {
            let (name, initial): (String, LuaValue) = stack.consume(ctx)?;
            let initial = IpcValue::from_lua_deep(ctx, initial).map_err(HostError)?;
            let (id, _) = register_reloadable_value(&mut state.borrow_mut(), name, initial)
                .map_err(HostError)?;
            let userdata = UserData::new_static(&ctx, SignalToken { id });
            userdata.set_metatable(ctx, Some(ctx.fetch(&signal_metatable)));
            stack.replace(ctx, userdata);
            Ok(CallbackReturn::Return)
        }
    });

    morf.set_field(ctx, "signal", signal);

    // Memoized derived signal backed by the reactive graph (`morf.computed`).
    let computed = Callback::from_fn(&ctx, {
        let state = Rc::clone(&state);
        move |ctx, _, mut stack| {
            let (first, second, third): (LuaValue, LuaValue, LuaValue) = stack.consume(ctx)?;
            let (name, closure, options) = match first {
                LuaValue::String(name) => {
                    let LuaValue::Function(luna::Function::Closure(closure)) = second else {
                        return Err(HostError("morf.computed expects a function".into()).into());
                    };
                    (name.display_lossy().to_string(), closure, third)
                }
                LuaValue::Function(luna::Function::Closure(closure)) => {
                    let next = state.borrow().reactive().signal_count() + 1;
                    (format!("computed.{next}"), closure, second)
                }
                _ => {
                    return Err(HostError(
                        "morf.computed expects (name, fn [, opts]) or (fn [, opts])".into(),
                    )
                    .into());
                }
            };
            let owner = match options {
                LuaValue::Nil => None,
                LuaValue::Table(opts) => match opts.get_value(ctx, "owner") {
                    LuaValue::Nil => None,
                    LuaValue::UserData(node) => Some(
                        node.downcast_static::<NodeToken>()
                            .map_err(|_| HostError("computed owner must be a morf node".into()))?
                            .handle,
                    ),
                    _ => return Err(HostError("computed owner must be a morf node".into()).into()),
                },
                _ => return Err(HostError("computed options must be a table".into()).into()),
            };
            let (id, flush_now, metatable) = {
                let mut guard = state.borrow_mut();
                let id = guard
                    .reactive_mut()
                    .signal(name.clone(), IpcValue::Nil)
                    .ok_or_else(|| HostError(morf_runtime::reactive::GRAPH_RUNNING.to_owned()))?;
                let token = guard.tracking_mut().next_effect_token();
                guard.reactive_mut().add_effect(
                    token,
                    LuaEffect {
                        handler: crate::vm::handler_store::register(ctx.stash(closure)),
                        sink: Some(EffectSink::Computed(id)),
                        owner,
                    },
                );
                guard.register_external_effect(token, name);
                let flush_now = !guard.reactive().in_batch() && !guard.tracking().capturing();
                let mt = guard
                    .metatables()
                    .read_only_signal()
                    .ok_or_else(|| HostError("signal metatable unavailable".into()))?;
                (id, flush_now, mt)
            };
            if flush_now {
                let _ = flush_reactive(&state, ctx, limits);
            }
            let userdata = UserData::new_static(&ctx, SignalToken { id });
            userdata.set_metatable(ctx, Some(ctx.fetch(&metatable)));
            stack.replace(ctx, userdata);
            Ok(CallbackReturn::Return)
        }
    });
    morf.set_field(ctx, "computed", computed);

    // An untracked span: what an effect reads between the two is not kept
    // as its dependencies.
    let untrack_begin = Callback::from_fn(&ctx, {
        let state = Rc::clone(&state);
        move |_, _, _| {
            state.borrow_mut().tracking_mut().begin_untrack();
            Ok(CallbackReturn::Return)
        }
    });
    let untrack_end = Callback::from_fn(&ctx, {
        let state = Rc::clone(&state);
        move |ctx, _, mut stack| {
            let closed = state.borrow_mut().tracking_mut().end_untrack();
            stack.replace(ctx, closed);
            Ok(CallbackReturn::Return)
        }
    });
    let batch = Callback::from_fn(&ctx, {
        let state = Rc::clone(&state);
        move |ctx, _, mut stack| {
            let function: luna::Function = stack.consume(ctx)?;
            state.borrow_mut().reactive_mut().begin_batch();
            let executor = luna::Executor::start(ctx, function, ());
            let budget = limits.delegate_fuel.min(limits.fuel);
            let run = crate::vm::execute::drive_executor(ctx, executor, limits, budget, "batch")
                .and_then(
                    |_| match executor.take_result::<luna::Variadic<Vec<LuaValue>>>(ctx) {
                        Ok(Ok(values)) => Ok(values),
                        Ok(Err(error)) => Err(error.to_string()),
                        Err(error) => Err(error.to_string()),
                    },
                );
            let outermost = state.borrow_mut().reactive_mut().end_batch();
            if outermost {
                state.borrow_mut().tracking_mut().cancel_flush();
                let flush = flush_reactive(&state, ctx, limits);
                if run.is_ok() {
                    flush.map_err(HostError)?;
                }
            }
            let values = run.map_err(HostError)?;
            stack.replace(ctx, luna::Variadic(values));
            Ok(CallbackReturn::Return)
        }
    });
    morf.set_field(ctx, "batch", batch);
    morf.set_field(ctx, "untrack_begin", untrack_begin);
    morf.set_field(ctx, "untrack_end", untrack_end);
    morf.set_field(ctx, "reloadable", reloadable);
    let shared = Callback::from_fn(&ctx, {
        let state = Rc::clone(&state);
        let signal_metatable = signal_metatable.clone();
        move |ctx, _, mut stack| {
            let (name, initial): (String, LuaValue) = stack.consume(ctx)?;
            let initial = IpcValue::from_lua_deep(ctx, initial).map_err(HostError)?;
            let id = crate::runtime::helpers::validate_scope_part(&name)
                .and_then(|()| {
                    let waker = morf_io::waker();
                    let ring: morf_runtime::shared::Ring =
                        std::sync::Arc::new(move || waker.wake());
                    state.borrow_mut().shared_signal(name, initial, ring)
                })
                .map_err(HostError)?;
            let userdata = UserData::new_static(&ctx, SignalToken { id });
            userdata.set_metatable(ctx, Some(ctx.fetch(&signal_metatable)));
            stack.replace(ctx, userdata);
            Ok(CallbackReturn::Return)
        }
    });
    morf.set_field(ctx, "shared", shared);
    crate::api::ui::channels::install(ctx, Rc::clone(&state), morf);
    let clock = UserData::new_static(
        &ctx,
        SignalToken {
            id: state.borrow().clocks().seconds,
        },
    );
    clock.set_metatable(ctx, Some(ctx.fetch(&signal_metatable)));
    crate::api::namespace::table(ctx, morf, "time").set_field(ctx, "clock", clock);
    // The same clock at coarser grains, for a binding that shows or checks
    // something by the minute or the hour: reading one of these instead of
    // `morf.time.clock` is what lets an idle shell sleep between them.
    for (name, id) in [
        ("minute_clock", state.borrow().clocks().minutes),
        ("hour_clock", state.borrow().clocks().hours),
    ] {
        let token = UserData::new_static(&ctx, SignalToken { id });
        token.set_metatable(ctx, Some(ctx.fetch(&signal_metatable)));
        crate::api::namespace::table(ctx, morf, "time").set_field(ctx, name, token);
    }
    // Where the session lock stands, for a binding to follow: "unlocked",
    // "pending", "locked" or "failed". Written by the lock loop only.
    let session_lock = UserData::new_static(
        &ctx,
        SignalToken {
            id: state.borrow().session().lock,
        },
    );
    session_lock.set_metatable(ctx, Some(ctx.fetch(&signal_metatable)));
    crate::api::namespace::table(ctx, morf, "lock").set_field(ctx, "state", session_lock);
}
