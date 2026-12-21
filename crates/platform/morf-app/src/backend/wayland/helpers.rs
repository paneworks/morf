use rustix::fs::{MemfdFlags, memfd_create};
use smithay_client_toolkit::reexports::csd_frame::{WindowManagerCapabilities, WindowState};
use std::fs::File;
use std::io::{Seek, SeekFrom, Write};
use std::os::fd::AsFd;
use wayland_client::protocol::wl_output;
use wayland_protocols_misc::zwp_virtual_keyboard_v1::client::zwp_virtual_keyboard_v1::ZwpVirtualKeyboardV1;

pub use crate::backend::physical_size;
use crate::{ToplevelState, WmCapabilities};

/// `xdg_toplevel`'s states as morf names them.
pub(crate) fn toplevel_state(state: WindowState) -> ToplevelState {
    ToplevelState {
        maximized: state.contains(WindowState::MAXIMIZED),
        fullscreen: state.contains(WindowState::FULLSCREEN),
        activated: state.contains(WindowState::ACTIVATED),
        tiled_left: state.contains(WindowState::TILED_LEFT),
        tiled_right: state.contains(WindowState::TILED_RIGHT),
        tiled_top: state.contains(WindowState::TILED_TOP),
        tiled_bottom: state.contains(WindowState::TILED_BOTTOM),
        suspended: state.contains(WindowState::SUSPENDED),
    }
}

/// `xdg_toplevel.wm_capabilities` as morf names them.
pub(crate) fn wm_capabilities(capabilities: WindowManagerCapabilities) -> WmCapabilities {
    WmCapabilities {
        window_menu: capabilities.contains(WindowManagerCapabilities::WINDOW_MENU),
        maximize: capabilities.contains(WindowManagerCapabilities::MAXIMIZE),
        fullscreen: capabilities.contains(WindowManagerCapabilities::FULLSCREEN),
        minimize: capabilities.contains(WindowManagerCapabilities::MINIMIZE),
    }
}

pub(crate) fn output_transform_name(transform: wl_output::Transform) -> &'static str {
    match transform {
        wl_output::Transform::Normal => "normal",
        wl_output::Transform::_90 => "90",
        wl_output::Transform::_180 => "180",
        wl_output::Transform::_270 => "270",
        wl_output::Transform::Flipped => "flipped",
        wl_output::Transform::Flipped90 => "flipped_90",
        wl_output::Transform::Flipped180 => "flipped_180",
        wl_output::Transform::Flipped270 => "flipped_270",
        _ => "unknown",
    }
}

/// `wl_output.subpixel` as morf names it.
pub(crate) fn output_subpixel_name(subpixel: wl_output::Subpixel) -> &'static str {
    match subpixel {
        wl_output::Subpixel::None => "none",
        wl_output::Subpixel::HorizontalRgb => "horizontal_rgb",
        wl_output::Subpixel::HorizontalBgr => "horizontal_bgr",
        wl_output::Subpixel::VerticalRgb => "vertical_rgb",
        wl_output::Subpixel::VerticalBgr => "vertical_bgr",
        _ => "unknown",
    }
}

pub(crate) fn default_keymap() -> Option<String> {
    let context = xkbcommon::xkb::Context::new(xkbcommon::xkb::CONTEXT_NO_FLAGS);
    xkbcommon::xkb::Keymap::new_from_names(
        &context,
        "",
        "pc105",
        "us",
        "",
        None,
        xkbcommon::xkb::COMPILE_NO_FLAGS,
    )
    .map(|keymap| keymap.get_as_string(xkbcommon::xkb::KEYMAP_FORMAT_TEXT_V1))
}

pub(crate) fn install_virtual_keymap(
    keyboard: &ZwpVirtualKeyboardV1,
    keymap: &str,
) -> std::io::Result<File> {
    let mut bytes = keymap.as_bytes().to_vec();
    if !bytes.ends_with(&[0]) {
        bytes.push(0);
    }
    let fd = memfd_create("morf-keymap", MemfdFlags::CLOEXEC)?;
    let mut file = File::from(fd);
    file.write_all(&bytes)?;
    file.flush()?;
    file.seek(SeekFrom::Start(0))?;
    keyboard.keymap(1, file.as_fd(), bytes.len() as u32);
    Ok(file)
}
