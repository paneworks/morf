//! Opening the GPU device: the one instance of the process, and the devices
//! every backend on an adapter shares.

use super::super::backend_types::GpuError;

fn low_power_rank(device_type: wgpu::DeviceType) -> u8 {
    match device_type {
        wgpu::DeviceType::IntegratedGpu => 0,
        wgpu::DeviceType::DiscreteGpu => 1,
        wgpu::DeviceType::VirtualGpu => 2,
        wgpu::DeviceType::Other => 3,
        wgpu::DeviceType::Cpu => 4,
    }
}

fn device_descriptor(
    available: wgpu::Features,
    limits: wgpu::Limits,
) -> (bool, wgpu::DeviceDescriptor<'static>) {
    let lcd_supported = !morf_value::env::debug("no_dual_source")
        && available.contains(wgpu::Features::DUAL_SOURCE_BLENDING);
    let required_features = if lcd_supported {
        wgpu::Features::DUAL_SOURCE_BLENDING
    } else {
        wgpu::Features::empty()
    } | super::super::profile::features_for(available)
        | (available & (wgpu::Features::SUBGROUP | wgpu::Features::PIPELINE_CACHE));
    let descriptor = wgpu::DeviceDescriptor {
        label: Some("morf device"),
        required_features,
        required_limits: limits,
        ..Default::default()
    };
    (lcd_supported, descriptor)
}

type OpenedHal = (
    wgpu::Adapter,
    wgpu::Device,
    wgpu::Queue,
    Option<crate::gpu::dmabuf::DmabufSupport>,
    bool,
);

/// Enumerates Vulkan adapters once through wgpu-hal and opens the preferred device.
async fn open_vulkan_single_enum(instance: &wgpu::Instance) -> Option<OpenedHal> {
    use crate::gpu::dmabuf;
    use wgpu::hal::Instance as _;
    use wgpu::hal::api::Vulkan;

    let hal_instance = unsafe { instance.as_hal::<Vulkan>() }?;
    let raw_instance = hal_instance.shared_instance().raw_instance();
    let mut adapters = unsafe { hal_instance.enumerate_adapters(None) };
    if adapters.is_empty() {
        return None;
    }
    let best_idx = adapters
        .iter()
        .enumerate()
        .min_by_key(|(_, exposed)| low_power_rank(exposed.info.device_type))
        .map(|(idx, _)| idx)?;
    let exposed = adapters.swap_remove(best_idx);
    warn_if_not_vulkan(&exposed.info);
    let mut limits = exposed.capabilities.limits.clone();
    limits.max_buffer_size = limits.max_buffer_size.min(u32::MAX as u64);
    limits.max_uniform_buffer_binding_size =
        limits.max_uniform_buffer_binding_size.min(u32::MAX as u64);
    limits.max_storage_buffer_binding_size = limits
        .max_storage_buffer_binding_size
        .min(u32::MAX as u64 & !3);
    let (lcd_supported, descriptor) = device_descriptor(exposed.features, limits);
    let physical = exposed.adapter.raw_physical_device();
    if let Some(extensions) = dmabuf::supported_extensions(raw_instance, physical) {
        let render_node = dmabuf::render_node(raw_instance, physical);
        let sync_file = extensions.contains(&ash::khr::external_semaphore_fd::NAME);
        let open = unsafe {
            exposed.adapter.open_with_callback(
                descriptor.required_features,
                &descriptor.required_limits,
                &descriptor.memory_hints,
                Some(Box::new(
                    |args: wgpu::hal::vulkan::CreateDeviceCallbackArgs<'_, '_, '_>| {
                        for extension in &extensions {
                            if !args.extensions.contains(extension) {
                                args.extensions.push(extension);
                            }
                        }
                    },
                )),
            )
        }
        .ok()?;
        let queue_family = open.device.queue_family_index();
        let adapter = unsafe { instance.create_adapter_from_hal::<Vulkan>(exposed) };
        let (device, queue) =
            unsafe { adapter.create_device_from_hal::<Vulkan>(open, &descriptor) }.ok()?;
        return Some((
            adapter,
            device,
            queue,
            Some(dmabuf::DmabufSupport {
                render_node,
                queue_family,
                sync_file,
            }),
            lcd_supported,
        ));
    }
    let adapter = unsafe { instance.create_adapter_from_hal::<Vulkan>(exposed) };
    let (device, queue) = adapter.request_device(&descriptor).await.ok()?;
    Some((adapter, device, queue, None, lcd_supported))
}

/// Opens the adapter's device with the dmabuf extensions enabled, when it can.
fn open_with_dmabuf(
    instance: &wgpu::Instance,
    adapter: &wgpu::Adapter,
    descriptor: &wgpu::DeviceDescriptor<'_>,
) -> Option<(wgpu::Device, wgpu::Queue, crate::gpu::dmabuf::DmabufSupport)> {
    use crate::gpu::dmabuf;
    use wgpu::hal::Instance as _;
    use wgpu::hal::api::Vulkan;
    if adapter.get_info().backend != wgpu::Backend::Vulkan {
        return None;
    }
    let hal_instance = unsafe { instance.as_hal::<Vulkan>() }?;
    let raw_instance = hal_instance.shared_instance().raw_instance();
    // The same physical device wgpu chose, found again among hal's adapters:
    // hal hands out its own adapter objects, and the one to open is the one
    // whose device is the device wgpu already reported.
    let wanted = adapter.get_info();
    let exposed = unsafe { hal_instance.enumerate_adapters(None) }
        .into_iter()
        .find(|exposed| exposed.info.device == wanted.device && exposed.info.name == wanted.name)?;
    let physical = exposed.adapter.raw_physical_device();
    let extensions = dmabuf::supported_extensions(raw_instance, physical)?;
    let render_node = dmabuf::render_node(raw_instance, physical);
    let sync_file = extensions.contains(&ash::khr::external_semaphore_fd::NAME);
    let open = unsafe {
        exposed.adapter.open_with_callback(
            descriptor.required_features,
            &descriptor.required_limits,
            &descriptor.memory_hints,
            Some(Box::new(
                |args: wgpu::hal::vulkan::CreateDeviceCallbackArgs<'_, '_, '_>| {
                    for extension in &extensions {
                        if !args.extensions.contains(extension) {
                            args.extensions.push(extension);
                        }
                    }
                },
            )),
        )
    }
    .ok()?;
    let queue_family = open.device.queue_family_index();
    let hal_adapter = unsafe { instance.create_adapter_from_hal::<Vulkan>(exposed) };
    let (device, queue) =
        unsafe { hal_adapter.create_device_from_hal::<Vulkan>(open, descriptor) }.ok()?;
    Some((
        device,
        queue,
        dmabuf::DmabufSupport {
            render_node,
            queue_family,
            sync_file,
        },
    ))
}

/// The one GPU instance of the process, which every backend opens its device
/// through.
///
/// One per backend was what the Vulkan loader could not survive. Enumerating
/// the physical devices of a fresh instance unloads the drivers that found
/// none, and the loader edits its lists of instances and drivers as it does —
/// while a device-level call from another thread, such as naming an object
/// for the validation layer, walks those same lists to find its driver. Two
/// outputs coming up at once, or the GPU tests run in parallel, crashed inside
/// the loader. Destroying an instance edits the lists the same way. With one
/// instance, made once and never destroyed, the drivers are sorted out once,
/// before anything has a device to call through.
pub(super) fn shared_instance() -> wgpu::Instance {
    static INSTANCE: std::sync::OnceLock<wgpu::Instance> = std::sync::OnceLock::new();
    INSTANCE
        .get_or_init(|| {
            // Vulkan alone when there is a Vulkan GPU: an instance with GL in
            // it also makes an EGL surface for every output, from each
            // output's own thread, and EGL fails that (`BadAccess`) with a
            // panic -- a second screen took the whole shell down even with
            // Vulkan doing the drawing. GL only where there is no Vulkan.
            let make = |backends| {
                let mut descriptor = wgpu::InstanceDescriptor::new_without_display_handle();
                descriptor.backends = backends;
                wgpu::Instance::new(descriptor)
            };
            let vulkan = make(wgpu::Backends::VULKAN);
            let has_vulkan = unsafe { vulkan.as_hal::<wgpu::hal::api::Vulkan>() }
                .and_then(|hal| unsafe {
                    hal.shared_instance()
                        .raw_instance()
                        .enumerate_physical_devices()
                        .ok()
                })
                .is_some_and(|devices| !devices.is_empty());
            if has_vulkan {
                vulkan
            } else {
                make(wgpu::Backends::VULKAN | wgpu::Backends::GL)
            }
        })
        .clone()
}

/// A native wgpu future's answer: they are ready when made, and this polls
/// until it is, without a runtime to wait in.
pub(crate) fn ready<T>(future: impl std::future::Future<Output = T>) -> T {
    let mut future = std::pin::pin!(future);
    let mut context = std::task::Context::from_waker(std::task::Waker::noop());
    loop {
        if let std::task::Poll::Ready(value) = future.as_mut().poll(&mut context) {
            return value;
        }
        std::thread::yield_now();
    }
}

/// One opened GPU device, which every backend on that adapter draws with.
///
/// Opening a device is most of what bringing a surface up costs -- a few
/// hundred milliseconds on a laptop's integrated GPU, for every layer
/// surface, popup and output -- and each one held its own copy of every
/// driver-side structure. The surfaces of one process draw on one GPU, so
/// they share one device and one queue; each keeps its own swapchain,
/// targets, pipelines and atlases.
#[derive(Clone)]
pub(crate) struct SharedDevice {
    pub(super) adapter: wgpu::Adapter,
    pub(super) device: wgpu::Device,
    pub(super) queue: wgpu::Queue,
    pub(super) dmabuf: Option<crate::gpu::dmabuf::DmabufSupport>,
    pub(super) lcd_supported: bool,
    pub(super) lost: std::sync::Arc<std::sync::atomic::AtomicBool>,
    pub(super) pipelines: std::sync::Arc<super::shared_pipelines::SharedPipelines>,
    pub(super) glyph_fields: morf_text::SharedFieldCache,
}

impl SharedDevice {
    fn is_lost(&self) -> bool {
        self.lost.load(std::sync::atomic::Ordering::Acquire)
    }
}

/// The devices opened so far, one per adapter.
///
/// Usually one. A second appears only when a surface cannot be presented
/// from an adapter already open -- an output wired to another GPU -- which
/// is asked of each adapter before its device is reused.
fn shared_devices() -> &'static std::sync::Mutex<Vec<SharedDevice>> {
    static DEVICES: std::sync::OnceLock<std::sync::Mutex<Vec<SharedDevice>>> =
        std::sync::OnceLock::new();
    DEVICES.get_or_init(|| std::sync::Mutex::new(Vec::new()))
}

/// `MORF_DEBUG=gpu_unshared`: every backend opens a device of its own, as before
/// devices were shared. For measuring the difference.
fn sharing_wanted() -> bool {
    static WANTED: std::sync::OnceLock<bool> = std::sync::OnceLock::new();
    *WANTED.get_or_init(|| !morf_value::env::debug("gpu_unshared"))
}

/// How many devices this process has opened, for tests and diagnostics.
pub fn opened_device_count() -> usize {
    OPENED.load(std::sync::atomic::Ordering::Relaxed)
}

static OPENED: std::sync::atomic::AtomicUsize = std::sync::atomic::AtomicUsize::new(0);

fn device_open_lock() -> &'static std::sync::Mutex<()> {
    static OPENING: std::sync::OnceLock<std::sync::Mutex<()>> = std::sync::OnceLock::new();
    OPENING.get_or_init(|| std::sync::Mutex::new(()))
}

/// Initializes the shared GPU instance and default device ahead of first surface creation.
pub fn prewarm_device() {
    let instance = shared_instance();
    let _ = ready(device_for(&instance, None));
}

/// The device to draw `surface` with (or offscreen, without one): an open
/// one whose adapter can present to it, or a new one.
pub(super) async fn device_for(
    instance: &wgpu::Instance,
    surface: Option<&wgpu::Surface<'static>>,
) -> Result<SharedDevice, GpuError> {
    if !sharing_wanted() {
        return open_device(instance, surface).await;
    }
    let reusable = |devices: &mut Vec<SharedDevice>| {
        devices.retain(|shared| !shared.is_lost());
        devices
            .iter()
            .find(|shared| {
                surface.is_none_or(|surface| shared.adapter.is_surface_supported(surface))
            })
            .cloned()
    };
    let lock = || {
        shared_devices()
            .lock()
            .unwrap_or_else(std::sync::PoisonError::into_inner)
    };
    if let Some(shared) = reusable(&mut lock()) {
        return Ok(shared);
    }
    let _opening = device_open_lock()
        .lock()
        .unwrap_or_else(std::sync::PoisonError::into_inner);
    if let Some(shared) = reusable(&mut lock()) {
        return Ok(shared);
    }
    let opened = ready(open_device(instance, surface))?;
    let mut devices = lock();
    if let Some(shared) = reusable(&mut devices) {
        return Ok(shared);
    }
    devices.push(opened.clone());
    Ok(opened)
}

/// Says so, once and loudly, when the GPU found is not a Vulkan one on real
/// hardware. The machine then has no Vulkan driver for its GPU (only another
/// vendor's, or none), and morf falls back to OpenGL -- which cannot drive
/// several outputs from their own threads -- or to a CPU renderer, which
/// draws every pixel of every screen on the processor. Nothing else would
/// tell the person why the shell is slow, hot or did not start.
fn warn_if_not_vulkan(info: &wgpu::AdapterInfo) {
    static SAID: std::sync::Once = std::sync::Once::new();
    let software = info.device_type == wgpu::DeviceType::Cpu;
    if info.backend == wgpu::Backend::Vulkan && !software {
        return;
    }
    SAID.call_once(|| {
        eprintln!(
            "morf: gpu: drawing with {:?} on {} ({}){} -- no Vulkan driver for this \
             machine's GPU was found. Install one (vulkan-intel, vulkan-radeon, or \
             nvidia's): without it morf is slow{} and may not start on several screens.",
            info.backend,
            info.name,
            info.driver,
            if software { ", a CPU renderer" } else { "" },
            if software {
                " and burns the processor"
            } else {
                ""
            },
        );
    });
}

pub(super) async fn open_device(
    instance: &wgpu::Instance,
    surface: Option<&wgpu::Surface<'static>>,
) -> Result<SharedDevice, GpuError> {
    let (adapter, device, queue, dmabuf, lcd_supported) = if surface.is_none()
        && let Some(opened) = open_vulkan_single_enum(instance).await
    {
        opened
    } else {
        let adapter = instance
            .request_adapter(&wgpu::RequestAdapterOptions {
                power_preference: wgpu::PowerPreference::LowPower,
                force_fallback_adapter: false,
                compatible_surface: surface,
                apply_limit_buckets: false,
            })
            .await
            .map_err(|error| {
                GpuError::Unsupported(format!("no compatible GPU adapter: {error}"))
            })?;
        warn_if_not_vulkan(&adapter.get_info());
        let (lcd_supported, descriptor) = device_descriptor(adapter.features(), adapter.limits());
        let (device, queue, dmabuf) = match open_with_dmabuf(instance, &adapter, &descriptor) {
            Some((device, queue, support)) => (device, queue, Some(support)),
            None => {
                let (device, queue) =
                    adapter.request_device(&descriptor).await.map_err(|error| {
                        GpuError::Other(format!("could not create GPU device: {error}"))
                    })?;
                (device, queue, None)
            }
        };
        (adapter, device, queue, dmabuf, lcd_supported)
    };
    device.on_uncaptured_error(std::sync::Arc::new(|error: wgpu::Error| {
        eprintln!("morf: gpu: {error}");
    }));
    let lost = watch_lost(&device);
    let adapter_info = adapter.get_info();
    let pipelines = std::sync::Arc::new(super::shared_pipelines::SharedPipelines::new(
        &device,
        &adapter_info,
    ));
    let glyph_fields = morf_text::SharedFieldCache::default();
    OPENED.fetch_add(1, std::sync::atomic::Ordering::Relaxed);
    Ok(SharedDevice {
        adapter,
        device,
        queue,
        dmabuf,
        lcd_supported,
        lost,
        pipelines,
        glyph_fields,
    })
}

/// A flag the driver raises when `device` is lost.
///
/// A lost device stops being shared, and every backend drawing with it fails
/// its next frame, so its output comes back up on a freshly opened device
/// instead of drawing into one that can no longer run anything.
pub(super) fn watch_lost(device: &wgpu::Device) -> std::sync::Arc<std::sync::atomic::AtomicBool> {
    let lost = std::sync::Arc::new(std::sync::atomic::AtomicBool::new(false));
    let flag = lost.clone();
    device.set_device_lost_callback(move |reason, message| {
        flag.store(true, std::sync::atomic::Ordering::Release);
        if reason == wgpu::DeviceLostReason::Unknown {
            eprintln!("morf: gpu: device lost: {message}");
        }
    });
    lost
}

/// Destroys every device this process shares, as a driver losing them would,
/// and returns how many there were.
///
/// For tests and the host's `@device-lost` hook: each backend drawing with
/// one finds it lost on its next frame and moves to a fresh device
/// (`WgpuBackend::recover`).
pub fn lose_devices() -> usize {
    let devices = shared_devices()
        .lock()
        .unwrap_or_else(std::sync::PoisonError::into_inner)
        .clone();
    for shared in &devices {
        shared.device.destroy();
        let _ = shared.device.poll(wgpu::PollType::Poll);
    }
    devices.len()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_lost_device_is_flagged_and_never_shared_again() {
        require_gpu!();
        let instance = shared_instance();
        let private = ready(open_device(&instance, None)).expect("an adapter was found");
        private.device.destroy();
        let _ = private.device.poll(wgpu::PollType::Poll);
        assert!(private.is_lost(), "the lost callback raised the flag");
        shared_devices()
            .lock()
            .unwrap_or_else(std::sync::PoisonError::into_inner)
            .insert(0, private.clone());
        let shared = ready(device_for(&instance, None)).expect("a device to share");
        assert!(!shared.is_lost(), "a lost device is not handed out");
        assert!(
            !shared_devices()
                .lock()
                .unwrap_or_else(std::sync::PoisonError::into_inner)
                .iter()
                .any(SharedDevice::is_lost)
        );
    }
}
