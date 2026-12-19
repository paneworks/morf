//! A window's dmabufs shown on its `wl_surface`: `zwp_linux_dmabuf_v1`
//! buffers, attached and committed, their releases heard.
//!
//! The sink talks to the compositor on an event queue of its own on the
//! window's connection -- the way a driver's swapchain does -- so it never
//! touches the host's queue, and the host's loop reading the socket is
//! enough to wake it.

use std::any::Any;
use std::collections::HashMap;
use std::sync::Arc;
use std::sync::atomic::{AtomicBool, Ordering};
use std::time::{Duration, Instant};

use morf_value::present::{BufferSink, ColorSupport, Damage, DmabufPlane, Encoding, SinkBuffer};
use rustix::event::{PollFd, PollFlags, Timespec, poll};
use wayland_client::protocol::{
    wl_buffer::{self, WlBuffer},
    wl_surface::WlSurface,
};
use wayland_client::{Connection, Dispatch, EventQueue, Proxy, QueueHandle};
use wayland_protocols::wp::color_management::v1::client::{
    wp_color_management_surface_v1::WpColorManagementSurfaceV1,
    wp_color_manager_v1::WpColorManagerV1,
};
use wayland_protocols::wp::linux_dmabuf::zv1::client::{
    zwp_linux_buffer_params_v1::{self, ZwpLinuxBufferParamsV1},
    zwp_linux_dmabuf_v1::ZwpLinuxDmabufV1,
};

use crate::backend::wayland::WaylandWindowTarget;

/// Cached connection-wide dmabuf and color globals shared across buffer sinks.
#[derive(Debug)]
pub(crate) struct SinkGlobals {
    pub(crate) dmabuf: ZwpLinuxDmabufV1,
    pub(crate) formats: Arc<Vec<(u32, u64)>>,
    pub(crate) color_manager: Option<WpColorManagerV1>,
    pub(crate) color: ColorSupport,
}

/// What the compositor said on the sink's queue.
#[derive(Default)]
pub(super) struct SinkState {
    /// Every (format, modifier) it takes.
    formats: Arc<Vec<(u32, u64)>>,
    /// What it can be told about colour.
    pub(super) color: ColorSupport,
    /// Its answer to the last image description made.
    pub(super) described: Option<Result<(), String>>,
    /// Result of the last synchronous `zwp_linux_buffer_params_v1.create`.
    imported: Option<Result<WlBuffer, String>>,
    /// Busy flag for the buffer currently being imported.
    pending_busy: Option<Arc<AtomicBool>>,
    /// Busy flags by `wl_buffer` protocol id so `wl_buffer.release` clears the caller's flag.
    buffer_busy: HashMap<u32, Arc<AtomicBool>>,
}

impl Dispatch<ZwpLinuxBufferParamsV1, ()> for SinkState {
    fn event(
        state: &mut Self,
        _: &ZwpLinuxBufferParamsV1,
        event: zwp_linux_buffer_params_v1::Event,
        _: &(),
        _: &Connection,
        _: &QueueHandle<Self>,
    ) {
        match event {
            zwp_linux_buffer_params_v1::Event::Created { buffer } => {
                if let Some(busy) = state.pending_busy.take() {
                    state.buffer_busy.insert(buffer.id().protocol_id(), busy);
                }
                state.imported = Some(Ok(buffer));
            }
            zwp_linux_buffer_params_v1::Event::Failed => {
                state.pending_busy = None;
                state.imported = Some(Err("compositor refused dmabuf import".to_owned()));
            }
            _ => {}
        }
    }

    fn event_created_child(
        opcode: u16,
        qhandle: &QueueHandle<Self>,
    ) -> Arc<dyn wayland_client::backend::ObjectData> {
        if opcode == zwp_linux_buffer_params_v1::EVT_CREATED_OPCODE {
            qhandle.make_data::<WlBuffer, ()>(())
        } else {
            panic!("unexpected child opcode {opcode} on zwp_linux_buffer_params_v1");
        }
    }
}

impl Dispatch<WlBuffer, ()> for SinkState {
    fn event(
        state: &mut Self,
        buffer: &WlBuffer,
        event: wl_buffer::Event,
        _: &(),
        _: &Connection,
        _: &QueueHandle<Self>,
    ) {
        if let wl_buffer::Event::Release = event
            && let Some(busy) = state.buffer_busy.get(&buffer.id().protocol_id())
        {
            busy.store(false, Ordering::Release);
        }
    }
}

/// A dmabuf as a `wl_buffer`, destroyed with it.
struct WaylandBuffer(WlBuffer);

impl SinkBuffer for WaylandBuffer {
    fn label(&self) -> u32 {
        self.0.id().protocol_id()
    }

    fn as_any(&self) -> &dyn Any {
        self
    }
}

impl Drop for WaylandBuffer {
    fn drop(&mut self) {
        self.0.destroy();
    }
}

/// A `wl_surface` showing dmabufs.
pub struct WaylandBufferSink {
    pub(super) connection: Connection,
    pub(super) queue: EventQueue<SinkState>,
    pub(super) state: SinkState,
    pub(super) surface: WlSurface,
    dmabuf: ZwpLinuxDmabufV1,
    pub(super) color_manager: Option<WpColorManagerV1>,
    /// Made the first time a description is set: one per surface.
    pub(super) color_surface: Option<WpColorManagementSurfaceV1>,
}

impl WaylandWindowTarget {
    /// A sink for this window's dmabufs, or why the compositor cannot take
    /// them.
    pub fn buffer_sink(&self) -> Result<Box<dyn BufferSink>, String> {
        let Some(cache) = &self.sink_cache else {
            return Err("no zwp_linux_dmabuf_v1 v3".to_owned());
        };
        let connection = Connection::from_backend(self.backend.clone());
        let queue = connection.new_event_queue::<SinkState>();
        let state = SinkState {
            formats: Arc::clone(&cache.formats),
            color: cache.color,
            described: None,
            imported: None,
            pending_busy: None,
            buffer_busy: HashMap::new(),
        };
        Ok(Box::new(WaylandBufferSink {
            connection,
            queue,
            state,
            surface: self.surface.clone(),
            dmabuf: cache.dmabuf.clone(),
            color_manager: cache.color_manager.clone(),
            color_surface: None,
        }))
    }
}

impl BufferSink for WaylandBufferSink {
    fn modifiers(&self, fourcc: u32) -> Vec<u64> {
        self.state
            .formats
            .iter()
            .filter(|(format, _)| *format == fourcc)
            .map(|(_, modifier)| *modifier)
            .collect()
    }

    fn import(
        &mut self,
        plane: DmabufPlane<'_>,
        size: (u32, u32),
        fourcc: u32,
        busy: Arc<AtomicBool>,
    ) -> Result<Box<dyn SinkBuffer>, String> {
        let qh = self.queue.handle();
        let params = self.dmabuf.create_params(&qh, ());
        params.add(
            plane.fd,
            0,
            plane.offset,
            plane.stride,
            (plane.modifier >> 32) as u32,
            (plane.modifier & 0xffff_ffff) as u32,
        );
        self.state.imported = None;
        self.state.pending_busy = Some(busy);
        params.create(
            size.0 as i32,
            size.1 as i32,
            fourcc,
            zwp_linux_buffer_params_v1::Flags::empty(),
        );
        let roundtrip = self.queue.roundtrip(&mut self.state);
        params.destroy();
        if let Err(err) = roundtrip {
            self.state.pending_busy = None;
            return Err(format!("dmabuf import roundtrip failed: {err}"));
        }
        let buffer = self
            .state
            .imported
            .take()
            .unwrap_or_else(|| Err("compositor did not answer dmabuf import".to_owned()))?;
        Ok(Box::new(WaylandBuffer(buffer)))
    }

    fn present(&mut self, buffer: &dyn SinkBuffer, damage: &[Damage]) {
        let Some(WaylandBuffer(buffer)) = buffer.as_any().downcast_ref::<WaylandBuffer>() else {
            return;
        };
        self.surface.attach(Some(buffer), 0, 0);
        for rect in damage {
            self.surface.damage_buffer(
                rect.x as i32,
                rect.y as i32,
                rect.width as i32,
                rect.height as i32,
            );
        }
        self.surface.commit();
        let _ = self.connection.flush();
    }

    fn commit(&mut self) {
        self.surface.commit();
        let _ = self.connection.flush();
    }

    fn dispatch(&mut self) {
        let _ = self.queue.dispatch_pending(&mut self.state);
    }

    fn wait(&mut self, deadline: Instant) -> bool {
        // Bounded: a socket busy with other queues' events cannot hold it.
        for _ in 0..64 {
            if self.queue.dispatch_pending(&mut self.state).unwrap_or(0) > 0 {
                return true;
            }
            let _ = self.connection.flush();
            let Some(guard) = self.queue.prepare_read() else {
                continue;
            };
            let left = deadline.saturating_duration_since(Instant::now());
            let timeout = timespec(left);
            let ready = {
                let fd = guard.connection_fd();
                let mut fds = [PollFd::new(&fd, PollFlags::IN)];
                poll(&mut fds, Some(&timeout))
            };
            match ready {
                Ok(ready) if ready > 0 => {
                    if guard.read().is_err() {
                        return false;
                    }
                }
                Ok(_) => return false,
                Err(_) => drop(guard),
            }
        }
        false
    }

    fn color_support(&self) -> ColorSupport {
        self.state.color
    }

    fn set_encoding(&mut self, encoding: Encoding) -> Result<(), String> {
        self.describe(encoding)
    }
}

impl Drop for WaylandBufferSink {
    fn drop(&mut self) {
        self.drop_color();
        let _ = self.connection.flush();
    }
}

fn timespec(left: Duration) -> Timespec {
    Timespec {
        tv_sec: left.as_secs().min(i64::MAX as u64) as i64,
        tv_nsec: i64::from(left.subsec_nanos()),
    }
}
