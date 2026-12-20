//! Control-socket IPC client for talking to a running Morf shell or app from Rust.

use std::fs;
use std::path::{Path, PathBuf};

use morf_host::process::socket_path::{
    display_instance, fallback_dir_for, fitting_socket_path, lock_variant, socket_dir_for,
};
use morf_io::{IpcRequest, IpcValue, ipc_call};
use morf_lua::{LogEntry, LogLevel};

/// Metadata returned by a running shell instance (`IpcClient::info`).
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct InstanceInfo {
    /// Process ID of the running shell.
    pub pid: i64,
    /// Entry Lua configuration path.
    pub config: String,
    /// Uptime in seconds.
    pub uptime_seconds: i64,
}

/// One discovered instance socket under a namespace directory.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct ListedInstance {
    /// Display or instance name derived from the socket filename.
    pub name: String,
    /// Socket path on disk.
    pub socket: PathBuf,
    /// Live instance metadata, or `None` for a stale socket.
    pub info: Option<InstanceInfo>,
}

/// Client for sending IPC calls, reading logs, listing, or stopping a running
/// [`crate::Shell`] / [`crate::App`] instance.
#[derive(Clone, Debug)]
pub struct IpcClient {
    namespace: String,
    instance: Option<String>,
    lock: bool,
}

impl Default for IpcClient {
    fn default() -> Self {
        Self::new()
    }
}

impl IpcClient {
    /// Creates an IPC client targeting the default `"morf"` socket namespace.
    pub fn new() -> Self {
        Self::for_namespace("morf")
    }

    /// Creates an IPC client targeting a custom socket namespace (e.g. `"eva"`).
    pub fn for_namespace(namespace: impl Into<String>) -> Self {
        Self {
            namespace: namespace.into(),
            instance: None,
            lock: false,
        }
    }

    /// Targets an explicit instance name rather than `WAYLAND_DISPLAY`.
    pub fn instance(mut self, name: impl Into<String>) -> Self {
        self.instance = Some(name.into());
        self
    }

    /// Targets the session lock process socket (`<display>-lock.sock`).
    pub fn lock(mut self) -> Self {
        self.lock = true;
        self
    }

    /// Resolves the Unix socket path for this target.
    pub fn socket_path(&self) -> Result<PathBuf, String> {
        let display = match &self.instance {
            Some(name) => name.clone(),
            None => display_instance(
                &std::env::var("WAYLAND_DISPLAY")
                    .map_err(|_| "WAYLAND_DISPLAY is unset".to_owned())?,
            )?,
        };
        let dir = socket_dir_for(&self.namespace)?;
        let full = dir.join(format!("{display}.sock"));
        let plain = fitting_socket_path(full, &display, &fallback_dir_for(&self.namespace))?;
        Ok(if self.lock {
            lock_variant(&plain)
        } else {
            plain
        })
    }

    /// Calls a Lua `morf.ipc[verb]` handler on the running instance.
    pub fn call(&self, verb: &str, args: Vec<crate::Value>) -> Result<Vec<crate::Value>, String> {
        let wire_args = args
            .into_iter()
            .map(to_wire_value)
            .collect::<Result<Vec<_>, _>>()?;
        let reply = ipc_call(
            &self.socket_path()?,
            &IpcRequest::Call {
                target: verb.to_owned(),
                args: wire_args,
            },
        )
        .map_err(|e| e.to_string())?;
        if let Some(error) = reply.error {
            return Err(error);
        }
        Ok(reply.result.into_iter().map(from_wire_value).collect())
    }

    /// Lists all registered `morf.ipc` verb names on the running instance.
    pub fn verbs(&self) -> Result<Vec<String>, String> {
        let reply =
            ipc_call(&self.socket_path()?, &IpcRequest::Verbs).map_err(|e| e.to_string())?;
        if let Some(error) = reply.error {
            return Err(error);
        }
        Ok(reply
            .result
            .into_iter()
            .filter_map(|v| match v {
                IpcValue::String(s) => Some(s),
                _ => None,
            })
            .collect())
    }

    /// Drains log entries at or above `min_level` from the running instance.
    pub fn logs(&self, min_level: LogLevel) -> Result<Vec<LogEntry>, String> {
        let reply = ipc_call(&self.socket_path()?, &IpcRequest::Log).map_err(|e| e.to_string())?;
        if let Some(error) = reply.error {
            return Err(error);
        }
        Ok(reply
            .result
            .into_iter()
            .filter_map(|v| match v {
                IpcValue::String(line) => {
                    let entry = LogEntry::from_wire(&line);
                    (entry.level >= min_level).then_some(entry)
                }
                _ => None,
            })
            .collect())
    }

    /// Queries PID, config path, and uptime of the running instance.
    pub fn info(&self) -> Result<InstanceInfo, String> {
        let path = self.socket_path()?;
        query_info(&path)
    }

    /// Queries compositor and GPU capability strings reported by every output.
    pub fn capabilities(&self) -> Result<Vec<String>, String> {
        let reply =
            ipc_call(&self.socket_path()?, &IpcRequest::Capabilities).map_err(|e| e.to_string())?;
        if let Some(error) = reply.error {
            return Err(error);
        }
        Ok(reply
            .result
            .into_iter()
            .filter_map(|v| match v {
                IpcValue::String(s) => Some(s),
                _ => None,
            })
            .collect())
    }

    /// Queries active reactive binding dependency lines reported by every output.
    pub fn bindings(&self) -> Result<Vec<String>, String> {
        let reply =
            ipc_call(&self.socket_path()?, &IpcRequest::Bindings).map_err(|e| e.to_string())?;
        if let Some(error) = reply.error {
            return Err(error);
        }
        Ok(reply
            .result
            .into_iter()
            .filter_map(|v| match v {
                IpcValue::String(s) => Some(s),
                _ => None,
            })
            .collect())
    }

    /// Triggers a live configuration reload via the `reload` IPC verb.
    pub fn reload(&self) -> Result<(), String> {
        let _ = self.call("reload", Vec::new())?;
        Ok(())
    }

    /// Requests the running instance to shut down cleanly.
    pub fn kill(&self) -> Result<(), String> {
        let reply = ipc_call(&self.socket_path()?, &IpcRequest::Kill).map_err(|e| e.to_string())?;
        if let Some(error) = reply.error {
            return Err(error);
        }
        Ok(())
    }

    /// Lists all instances under this client's socket namespace.
    pub fn list(&self, include_dead: bool) -> Result<Vec<ListedInstance>, String> {
        let dir = socket_dir_for(&self.namespace)?;
        let mut sockets = sockets_in(&dir)?;
        let fallback = fallback_dir_for(&self.namespace);
        if fallback != dir {
            sockets.extend(sockets_in(&fallback)?);
        }
        sockets.sort();
        let mut out = Vec::new();
        for socket in sockets {
            let name = socket
                .file_stem()
                .map(|s| s.to_string_lossy().into_owned())
                .unwrap_or_default();
            match query_info(&socket) {
                Ok(info) => out.push(ListedInstance {
                    name,
                    socket,
                    info: Some(info),
                }),
                Err(_) if include_dead => out.push(ListedInstance {
                    name,
                    socket,
                    info: None,
                }),
                Err(_) => {}
            }
        }
        Ok(out)
    }
}

fn to_wire_value(value: crate::Value) -> Result<IpcValue, String> {
    match value {
        crate::Value::Nil => Ok(IpcValue::Nil),
        crate::Value::Boolean(b) => Ok(IpcValue::Boolean(b)),
        crate::Value::Integer(i) => Ok(IpcValue::Integer(i)),
        crate::Value::Number(n) => Ok(IpcValue::Number(n)),
        crate::Value::String(s) => Ok(IpcValue::String(s)),
        other => Err(format!(
            "IPC wire protocol expects primitives, got {other:?}"
        )),
    }
}

fn from_wire_value(value: IpcValue) -> crate::Value {
    match value {
        IpcValue::Nil => crate::Value::Nil,
        IpcValue::Boolean(b) => crate::Value::Boolean(b),
        IpcValue::Integer(i) => crate::Value::Integer(i),
        IpcValue::Number(n) => crate::Value::Number(n),
        IpcValue::String(s) => crate::Value::String(s),
    }
}

fn query_info(socket: &Path) -> Result<InstanceInfo, String> {
    let reply = ipc_call(socket, &IpcRequest::Info).map_err(|e| e.to_string())?;
    if !reply.ok {
        return Err(reply
            .error
            .unwrap_or_else(|| "info query failed".to_owned()));
    }
    let pid = match reply.result.first() {
        Some(IpcValue::Integer(pid)) => *pid,
        _ => 0,
    };
    let config = match reply.result.get(1) {
        Some(IpcValue::String(s)) => s.clone(),
        _ => String::new(),
    };
    let uptime_seconds = match reply.result.get(2) {
        Some(IpcValue::Integer(s)) => *s,
        _ => 0,
    };
    Ok(InstanceInfo {
        pid,
        config,
        uptime_seconds,
    })
}

fn sockets_in(dir: &Path) -> Result<Vec<PathBuf>, String> {
    match fs::read_dir(dir) {
        Ok(entries) => Ok(entries
            .filter_map(Result::ok)
            .map(|e| e.path())
            .filter(|p| {
                p.extension().is_some_and(|ext| ext == "sock")
                    && !p.file_name().is_some_and(|n| {
                        let s = n.to_string_lossy();
                        s.ends_with("-lock-provider.sock") || s.ends_with("-shell-provider.sock")
                    })
            })
            .collect()),
        Err(e) if e.kind() == std::io::ErrorKind::NotFound => Ok(Vec::new()),
        Err(e) => Err(format!("could not read {}: {e}", dir.display())),
    }
}

#[cfg(test)]
mod tests {
    use super::sockets_in;
    use std::os::unix::net::UnixListener;

    #[test]
    fn provider_sockets_are_excluded_from_instance_listing() {
        let dir = std::env::temp_dir().join(format!(
            "morf-ipc-list-{}-{}",
            std::process::id(),
            std::time::SystemTime::now()
                .duration_since(std::time::UNIX_EPOCH)
                .unwrap()
                .as_nanos()
        ));
        std::fs::create_dir(&dir).unwrap();
        let names = [
            "wayland-1.sock",
            "wayland-1-lock.sock",
            "123-aabb-lock-provider.sock",
            "123-aabb-shell-provider.sock",
        ];
        let _listeners: Vec<_> = names
            .iter()
            .map(|n| UnixListener::bind(dir.join(n)).unwrap())
            .collect();
        let mut listed = sockets_in(&dir).unwrap();
        listed.sort();
        let mut expected = vec![dir.join(names[0]), dir.join(names[1])];
        expected.sort();
        assert_eq!(listed, expected);
        let _ = std::fs::remove_dir_all(dir);
    }
}
