//! Service-manager readiness and watchdog notifications over `NOTIFY_SOCKET`.

use std::env;
use std::os::unix::net::UnixDatagram;
use std::time::Duration;

/// Sends a `key=value` notification payload to `$NOTIFY_SOCKET`, if set.
pub fn send(state: &str) -> bool {
    let Some(target) = env::var_os("NOTIFY_SOCKET") else {
        return false;
    };
    send_to(&target, state)
}

/// Signals that the supervisor has initialized its surfaces and control socket.
pub fn ready() -> bool {
    send("READY=1")
}

/// Signals that the supervisor event loop is alive.
pub fn watchdog() -> bool {
    send("WATCHDOG=1")
}

/// Signals that the supervisor is beginning graceful shutdown.
pub fn stopping() -> bool {
    send("STOPPING=1")
}

/// Returns half the configured `WATCHDOG_USEC` period for this process, if active.
pub fn watchdog_interval() -> Option<Duration> {
    if let Ok(pid_str) = env::var("WATCHDOG_PID")
        && !pid_str.is_empty()
        && pid_str.parse::<u32>().ok() != Some(std::process::id())
    {
        return None;
    }
    let usec = env::var("WATCHDOG_USEC").ok()?.parse::<u64>().ok()?;
    if usec == 0 {
        return None;
    }
    Some(Duration::from_micros((usec / 2).max(250_000)))
}

fn send_to(target: &std::ffi::OsStr, state: &str) -> bool {
    let bytes = target.as_encoded_bytes();
    if bytes.is_empty() {
        return false;
    }
    let Ok(sock) = UnixDatagram::unbound() else {
        return false;
    };
    #[cfg(target_os = "linux")]
    if bytes[0] == b'@' {
        use std::os::linux::net::SocketAddrExt;
        use std::os::unix::net::SocketAddr;
        let Ok(addr) = SocketAddr::from_abstract_name(&bytes[1..]) else {
            return false;
        };
        return sock.send_to_addr(state.as_bytes(), &addr).is_ok();
    }
    sock.send_to(state.as_bytes(), std::path::Path::new(target))
        .is_ok()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn delivers_ready_and_watchdog_datagrams() {
        let dir = env::temp_dir().join(format!("morf-notify-test-{}", std::process::id()));
        let _ = std::fs::create_dir_all(&dir);
        let sock_path = dir.join("notify.sock");
        let _ = std::fs::remove_file(&sock_path);

        let receiver = UnixDatagram::bind(&sock_path).expect("bind notify socket");
        receiver
            .set_read_timeout(Some(Duration::from_secs(1)))
            .unwrap();

        assert!(send_to(sock_path.as_os_str(), "READY=1"));
        assert!(send_to(sock_path.as_os_str(), "WATCHDOG=1"));

        let mut buf = [0u8; 64];
        let n1 = receiver.recv(&mut buf).expect("recv READY");
        assert_eq!(&buf[..n1], b"READY=1");
        let n2 = receiver.recv(&mut buf).expect("recv WATCHDOG");
        assert_eq!(&buf[..n2], b"WATCHDOG=1");

        let _ = std::fs::remove_dir_all(&dir);
    }
}
