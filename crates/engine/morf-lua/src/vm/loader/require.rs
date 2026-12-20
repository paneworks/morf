//! `require`: `morf` and its namespaces, then `package.loaded`, then the runtime
//! path.

use luna::{Callback, CallbackReturn, Context, StashedTable, Value as LuaValue};
use std::cell::RefCell;
use std::path::PathBuf;
use std::rc::Rc;

use super::{resolve_runtime_module, run_module};
use crate::api::ui::scene::HostError;
use crate::vm::types::Limits;

pub(crate) struct Require {
    pub(crate) morf: StashedTable,
    pub(crate) loaded: StashedTable,
    pub(crate) roots: Rc<RefCell<Vec<PathBuf>>>,
    pub(crate) limits: Limits,
}

pub(crate) fn install_require<'gc>(ctx: Context<'gc>, require: Require) {
    ctx.set_global(
        "require",
        Callback::from_fn(&ctx, move |ctx, exec, mut stack| {
            let key: luna::String = stack.consume(ctx)?;
            let bytes = key.as_bytes();
            if bytes == b"morf" {
                stack.replace(ctx, ctx.fetch(&require.morf));
                return Ok(CallbackReturn::Return);
            }
            if let Some(rest) = bytes.strip_prefix(b"morf.")
                && !rest.contains(&b'.')
                && let Ok(rest_str) = std::str::from_utf8(rest)
            {
                let value = ctx.fetch(&require.morf).get_value(ctx, rest_str);
                if matches!(value, LuaValue::Table(_)) {
                    stack.replace(ctx, value);
                    return Ok(CallbackReturn::Return);
                }
            }
            let loaded = ctx.fetch(&require.loaded);
            let cached = loaded.get_value(ctx, key);
            if !matches!(cached, LuaValue::Nil) {
                stack.replace(ctx, cached);
                return Ok(CallbackReturn::Return);
            }
            let located = |error: String| match exec.frame_at(0) {
                Some(frame) => format!(
                    "{}:{}: {error}",
                    frame.chunk_name.display_lossy(),
                    frame.current_line
                ),
                None => error,
            };
            let lossy;
            let name = match key.to_str() {
                Ok(s) => s,
                Err(_) => {
                    lossy = key.display_lossy().to_string();
                    lossy.as_str()
                }
            };
            loaded.set(ctx, key, true)?;
            match load(ctx, &require, name) {
                Ok(module) => {
                    loaded.set(ctx, key, module)?;
                    stack.replace(ctx, module);
                }
                Err((error, at_call)) => {
                    loaded.set(ctx, key, LuaValue::Nil)?;
                    let error = if at_call { located(error) } else { error };
                    return Err(HostError(error).into());
                }
            }
            Ok(CallbackReturn::Return)
        }),
    );
}

/// Resolves and runs one module; an error says whether it belongs
/// to the `require` call (not found) or to the module itself.
fn load<'gc>(
    ctx: Context<'gc>,
    require: &Require,
    name: &str,
) -> Result<LuaValue<'gc>, (String, bool)> {
    let roots = require.roots.borrow().clone();
    let (_, source) = resolve_runtime_module(&roots, name).map_err(|error| (error, true))?;
    let closure =
        super::load_compiled(ctx, name, &source).map_err(|error| (error.to_string(), false))?;
    match run_module(ctx, closure, require.limits) {
        Ok(LuaValue::Nil) => Ok(LuaValue::Boolean(true)),
        Ok(module) => Ok(module),
        Err(error) => Err((error, false)),
    }
}
