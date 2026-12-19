//! Typed conversions between Rust types, `serde` values, and Morf [`Value`].

use std::collections::BTreeMap;
use std::sync::Arc;

use morf_value::{IpcTable, IpcValue};
use serde::Serialize;
use serde::de::DeserializeOwned;

/// Wrapper for passing any `serde::Serialize` / `serde::Deserialize` Rust value
/// across the Lua boundary automatically.
#[derive(Clone, Debug, PartialEq)]
pub struct Json<T>(pub T);

/// Converts a Rust value into a Morf [`IpcValue`] for Lua.
pub trait IntoValue {
    /// Converts `self` into an [`IpcValue`].
    fn into_value(self) -> IpcValue;
}

/// Extracts a typed Rust value from a Morf [`IpcValue`].
pub trait FromValue: Sized {
    /// Parses `value`, returning a descriptive error if the type does not match.
    fn from_value(value: &IpcValue) -> Result<Self, String>;
}

impl IntoValue for IpcValue {
    fn into_value(self) -> IpcValue {
        self
    }
}

impl FromValue for IpcValue {
    fn from_value(value: &IpcValue) -> Result<Self, String> {
        Ok(value.clone())
    }
}

impl IntoValue for () {
    fn into_value(self) -> IpcValue {
        IpcValue::Nil
    }
}

impl IntoValue for bool {
    fn into_value(self) -> IpcValue {
        IpcValue::Boolean(self)
    }
}

impl FromValue for bool {
    fn from_value(value: &IpcValue) -> Result<Self, String> {
        match value {
            IpcValue::Boolean(b) => Ok(*b),
            other => Err(format!("expected boolean, got {other:?}")),
        }
    }
}

impl IntoValue for i64 {
    fn into_value(self) -> IpcValue {
        IpcValue::Integer(self)
    }
}

impl FromValue for i64 {
    fn from_value(value: &IpcValue) -> Result<Self, String> {
        match value {
            IpcValue::Integer(n) => Ok(*n),
            IpcValue::Number(n) if n.fract() == 0.0 => Ok(*n as i64),
            other => Err(format!("expected integer, got {other:?}")),
        }
    }
}

impl IntoValue for i32 {
    fn into_value(self) -> IpcValue {
        IpcValue::Integer(i64::from(self))
    }
}

impl FromValue for i32 {
    fn from_value(value: &IpcValue) -> Result<Self, String> {
        let n = i64::from_value(value)?;
        i32::try_from(n).map_err(|_| format!("integer {n} out of i32 range"))
    }
}

impl IntoValue for usize {
    fn into_value(self) -> IpcValue {
        IpcValue::Integer(self as i64)
    }
}

impl FromValue for usize {
    fn from_value(value: &IpcValue) -> Result<Self, String> {
        let n = i64::from_value(value)?;
        usize::try_from(n).map_err(|_| format!("integer {n} out of usize range"))
    }
}

impl IntoValue for f64 {
    fn into_value(self) -> IpcValue {
        IpcValue::Number(self)
    }
}

impl FromValue for f64 {
    fn from_value(value: &IpcValue) -> Result<Self, String> {
        match value {
            IpcValue::Number(n) => Ok(*n),
            IpcValue::Integer(n) => Ok(*n as f64),
            other => Err(format!("expected number, got {other:?}")),
        }
    }
}

impl IntoValue for f32 {
    fn into_value(self) -> IpcValue {
        IpcValue::Number(f64::from(self))
    }
}

impl FromValue for f32 {
    fn from_value(value: &IpcValue) -> Result<Self, String> {
        Ok(f64::from_value(value)? as f32)
    }
}

impl IntoValue for String {
    fn into_value(self) -> IpcValue {
        IpcValue::String(self)
    }
}

impl IntoValue for &str {
    fn into_value(self) -> IpcValue {
        IpcValue::String(self.to_owned())
    }
}

impl FromValue for String {
    fn from_value(value: &IpcValue) -> Result<Self, String> {
        match value {
            IpcValue::String(s) => Ok(s.clone()),
            other => Err(format!("expected string, got {other:?}")),
        }
    }
}

impl<T: IntoValue> IntoValue for Option<T> {
    fn into_value(self) -> IpcValue {
        match self {
            Some(v) => v.into_value(),
            None => IpcValue::Nil,
        }
    }
}

impl<T: FromValue> FromValue for Option<T> {
    fn from_value(value: &IpcValue) -> Result<Self, String> {
        match value {
            IpcValue::Nil => Ok(None),
            other => T::from_value(other).map(Some),
        }
    }
}

impl<T: IntoValue> IntoValue for Vec<T> {
    fn into_value(self) -> IpcValue {
        IpcValue::Table(Arc::new(IpcTable::List(
            self.into_iter().map(IntoValue::into_value).collect(),
        )))
    }
}

impl<T: FromValue> FromValue for Vec<T> {
    fn from_value(value: &IpcValue) -> Result<Self, String> {
        match value {
            IpcValue::Table(table) => match table.as_ref() {
                IpcTable::List(items) => items.iter().map(T::from_value).collect(),
                IpcTable::Map(map) if map.is_empty() => Ok(Vec::new()),
                IpcTable::Map(_) => Err("expected list table, got map table".to_owned()),
            },
            other => Err(format!("expected list table, got {other:?}")),
        }
    }
}

impl<T: IntoValue> IntoValue for BTreeMap<String, T> {
    fn into_value(self) -> IpcValue {
        let map = self.into_iter().map(|(k, v)| (k, v.into_value())).collect();
        IpcValue::Table(Arc::new(IpcTable::Map(map)))
    }
}

impl<T: Serialize> IntoValue for Json<T> {
    fn into_value(self) -> IpcValue {
        to_value(&self.0).unwrap_or(IpcValue::Nil)
    }
}

impl<T: DeserializeOwned> FromValue for Json<T> {
    fn from_value(value: &IpcValue) -> Result<Self, String> {
        from_value(value).map(Json)
    }
}

/// Converts any `serde::Serialize` Rust value into a Morf [`IpcValue`].
pub fn to_value<T: Serialize>(value: &T) -> Result<IpcValue, String> {
    let json = serde_json::to_value(value).map_err(|e| e.to_string())?;
    Ok(json_to_ipc(json))
}

/// Deserializes any `serde::Deserialize` Rust value from a Morf [`IpcValue`].
pub fn from_value<T: DeserializeOwned>(value: &IpcValue) -> Result<T, String> {
    serde_json::from_value(value.to_json()).map_err(|e| e.to_string())
}

fn json_to_ipc(json: serde_json::Value) -> IpcValue {
    match json {
        serde_json::Value::Null => IpcValue::Nil,
        serde_json::Value::Bool(b) => IpcValue::Boolean(b),
        serde_json::Value::Number(n) => {
            if let Some(i) = n.as_i64() {
                IpcValue::Integer(i)
            } else {
                IpcValue::Number(n.as_f64().unwrap_or(0.0))
            }
        }
        serde_json::Value::String(s) => IpcValue::String(s),
        serde_json::Value::Array(items) => IpcValue::Table(Arc::new(IpcTable::List(
            items.into_iter().map(json_to_ipc).collect(),
        ))),
        serde_json::Value::Object(map) => {
            let entries = map.into_iter().map(|(k, v)| (k, json_to_ipc(v))).collect();
            IpcValue::Table(Arc::new(IpcTable::Map(entries)))
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde::{Deserialize, Serialize};

    #[derive(Debug, PartialEq, Serialize, Deserialize)]
    struct Task {
        id: i64,
        title: String,
        done: bool,
    }

    #[test]
    fn round_trips_primitives_and_serde_structs() {
        assert_eq!(i64::from_value(&42_i64.into_value()).unwrap(), 42);
        assert_eq!(String::from_value(&"hi".into_value()).unwrap(), "hi");
        let task = Task {
            id: 7,
            title: "Ship Rust crate".to_owned(),
            done: true,
        };
        let encoded = to_value(&task).unwrap();
        let decoded: Task = from_value(&encoded).unwrap();
        assert_eq!(decoded, task);
    }
}
