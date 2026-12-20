//! `morf.animation.ticker(fn)`: a handler the frame clock calls on every
//! frame it runs, with the milliseconds that frame moved motion by.

use luna::{
    Callback, CallbackReturn, Closure, Context, Table, UserData, UserRef, Value as LuaValue,
};
use std::rc::Rc;

use crate::{runtime::state::*, value::tokens::TickerToken};

/// Installs `morf.animation.ticker`. The handle's `:stop()` ends it and
/// says whether it was running; `:active()` says whether it runs.
pub(crate) fn install_ticker_api<'gc>(
    ctx: Context<'gc>,
    state: Rc<StateCell<ReactiveState>>,
    morf: Table<'gc>,
) {
    let stop = Callback::from_fn(&ctx, {
        let state = Rc::clone(&state);
        move |ctx, _, mut stack| {
            let token: UserRef<TickerToken> = stack.consume(ctx)?;
            let stopped = state
                .borrow_mut()
                .animation_mut()
                .tickers
                .remove(&token.id)
                .is_some();
            stack.replace(ctx, stopped);
            Ok(CallbackReturn::Return)
        }
    });
    let active = Callback::from_fn(&ctx, {
        let state = Rc::clone(&state);
        move |ctx, _, mut stack| {
            let token: UserRef<TickerToken> = stack.consume(ctx)?;
            let running = state.borrow().animation().tickers.contains_key(&token.id);
            stack.replace(ctx, running);
            Ok(CallbackReturn::Return)
        }
    });
    let methods = Table::new(&ctx);
    methods.set_field(ctx, "stop", stop);
    methods.set_field(ctx, "active", active);
    let metatable = Table::new(&ctx);
    metatable.set_field(ctx, "__index", methods);
    let metatable = ctx.stash(metatable);

    let ticker = Callback::from_fn(&ctx, move |ctx, _, mut stack| {
        let callback: Closure = stack.consume(ctx)?;
        let handler = crate::vm::handler_store::register(ctx.stash(callback));
        let id = state.borrow_mut().animation_mut().start_ticker(handler);
        let value = UserData::new_static(&ctx, TickerToken { id });
        value.set_metatable(ctx, Some(ctx.fetch(&metatable)));
        stack.replace(ctx, value);
        Ok(CallbackReturn::Return)
    });
    let animation: Table = match morf.get_value(ctx, "animation") {
        LuaValue::Table(animation) => animation,
        _ => unreachable!("the animation table is installed before its ticker"),
    };
    animation.set_field(ctx, "ticker", ticker);
}
