//! `morf.fuel()`: the Lua instructions this process has run so far, about
//! one a VM instruction, so the difference across a piece of work is what
//! it cost against the budgets `MORF_LIMITS` sets.

use luna::{Callback, CallbackReturn, Context, Table};

pub(crate) fn install_fuel_api<'gc>(ctx: Context<'gc>, morf: Table<'gc>) {
    let fuel = Callback::from_fn(&ctx, |ctx, mut exec, mut stack| {
        let remaining = exec.fuel().remaining();
        let spent = crate::vm::fuel_meter::spent(remaining);
        stack.replace(ctx, i64::try_from(spent).unwrap_or(i64::MAX));
        Ok(CallbackReturn::Return)
    });
    morf.set_field(ctx, "fuel", fuel);
}
