//! Ergonomic builder for registering native Rust functions as a Lua module.

use std::fmt::Display;
use std::rc::Rc;
use std::sync::Arc;

use morf_lua::HostFunction;
use morf_value::IpcValue;

use crate::value::{FromValue, IntoValue};

pub(crate) type SharedFn =
    Arc<dyn Fn(Vec<IpcValue>) -> Result<Vec<IpcValue>, String> + Send + Sync>;

/// Collects typed Rust functions to expose as `require("<name>")` in Lua.
#[derive(Default)]
pub struct ModuleBuilder {
    functions: Vec<(String, SharedFn)>,
}

impl ModuleBuilder {
    /// Registers a raw multi-argument / multi-return Rust function.
    pub fn raw<F>(&mut self, name: impl Into<String>, f: F) -> &mut Self
    where
        F: Fn(Vec<IpcValue>) -> Result<Vec<IpcValue>, String> + Send + Sync + 'static,
    {
        self.functions.push((name.into(), Arc::new(f)));
        self
    }

    /// Registers a 0-argument Rust function.
    pub fn fn0<R, F>(&mut self, name: impl Into<String>, f: F) -> &mut Self
    where
        R: IntoValue,
        F: Fn() -> R + Send + Sync + 'static,
    {
        self.raw(name, move |_| Ok(vec![f().into_value()]))
    }

    /// Registers a fallible 0-argument Rust function.
    pub fn try_fn0<R, E, F>(&mut self, name: impl Into<String>, f: F) -> &mut Self
    where
        R: IntoValue,
        E: Display,
        F: Fn() -> Result<R, E> + Send + Sync + 'static,
    {
        self.raw(name, move |_| {
            f().map(|r| vec![r.into_value()]).map_err(|e| e.to_string())
        })
    }

    /// Registers a 1-argument Rust function.
    pub fn fn1<A, R, F>(&mut self, name: impl Into<String>, f: F) -> &mut Self
    where
        A: FromValue,
        R: IntoValue,
        F: Fn(A) -> R + Send + Sync + 'static,
    {
        let label = name.into();
        let err_label = label.clone();
        self.raw(label, move |args| {
            let a = arg::<A>(&args, 0, &err_label)?;
            Ok(vec![f(a).into_value()])
        })
    }

    /// Registers a fallible 1-argument Rust function.
    pub fn try_fn1<A, R, E, F>(&mut self, name: impl Into<String>, f: F) -> &mut Self
    where
        A: FromValue,
        R: IntoValue,
        E: Display,
        F: Fn(A) -> Result<R, E> + Send + Sync + 'static,
    {
        let label = name.into();
        let err_label = label.clone();
        self.raw(label, move |args| {
            let a = arg::<A>(&args, 0, &err_label)?;
            f(a).map(|r| vec![r.into_value()])
                .map_err(|e| e.to_string())
        })
    }

    /// Registers a 2-argument Rust function.
    pub fn fn2<A, B, R, F>(&mut self, name: impl Into<String>, f: F) -> &mut Self
    where
        A: FromValue,
        B: FromValue,
        R: IntoValue,
        F: Fn(A, B) -> R + Send + Sync + 'static,
    {
        let label = name.into();
        let err_label = label.clone();
        self.raw(label, move |args| {
            let a = arg::<A>(&args, 0, &err_label)?;
            let b = arg::<B>(&args, 1, &err_label)?;
            Ok(vec![f(a, b).into_value()])
        })
    }

    /// Registers a fallible 2-argument Rust function.
    pub fn try_fn2<A, B, R, E, F>(&mut self, name: impl Into<String>, f: F) -> &mut Self
    where
        A: FromValue,
        B: FromValue,
        R: IntoValue,
        E: Display,
        F: Fn(A, B) -> Result<R, E> + Send + Sync + 'static,
    {
        let label = name.into();
        let err_label = label.clone();
        self.raw(label, move |args| {
            let a = arg::<A>(&args, 0, &err_label)?;
            let b = arg::<B>(&args, 1, &err_label)?;
            f(a, b)
                .map(|r| vec![r.into_value()])
                .map_err(|e| e.to_string())
        })
    }

    /// Registers a 3-argument Rust function.
    pub fn fn3<A, B, C, R, F>(&mut self, name: impl Into<String>, f: F) -> &mut Self
    where
        A: FromValue,
        B: FromValue,
        C: FromValue,
        R: IntoValue,
        F: Fn(A, B, C) -> R + Send + Sync + 'static,
    {
        let label = name.into();
        let err_label = label.clone();
        self.raw(label, move |args| {
            let a = arg::<A>(&args, 0, &err_label)?;
            let b = arg::<B>(&args, 1, &err_label)?;
            let c = arg::<C>(&args, 2, &err_label)?;
            Ok(vec![f(a, b, c).into_value()])
        })
    }

    pub(crate) fn into_entries(self) -> Vec<(String, SharedFn)> {
        self.functions
    }
}

pub(crate) fn to_host_functions(entries: &[(String, SharedFn)]) -> Vec<(String, HostFunction)> {
    entries
        .iter()
        .map(|(name, f)| {
            let f = Arc::clone(f);
            let boxed: HostFunction = Rc::new(move |args| f(args));
            (name.clone(), boxed)
        })
        .collect()
}

fn arg<T: FromValue>(args: &[IpcValue], index: usize, fn_name: &str) -> Result<T, String> {
    let raw = args.get(index).unwrap_or(&IpcValue::Nil);
    T::from_value(raw).map_err(|e| format!("{fn_name}: arg #{}: {e}", index + 1))
}
