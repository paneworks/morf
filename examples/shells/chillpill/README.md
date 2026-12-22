# chillpill

[ChillPill-Shell](https://github.com/LUCKYS1NGHH/ChillPill-Shell), the pill
bar for Hyprland, on morf instead of Quickshell. Every part of it is one of
morf's shell archetypes or kit widgets, drawn by a skin: its own,
`chillpill`, unless the appearance names another.

Run it, as a Rust program on `morf::Shell`
([`crates/frontend/morf/examples/chillpill.rs`](../../../crates/frontend/morf/examples/chillpill.rs)):

```sh
cargo run --release -p morf --example chillpill
```

Its specs load it headless:

```sh
MORF_SPEC_FILTER=chillpill cargo test -p morf --test example_specs
```

## What is here

| Original | Here | Built from |
|---|---|---|
| `PillBarModules.qml`, `Battery`, `Volume`, `Workspaces`, `Network`, `Clock`, `Bluetooth`, `Weather`, `Vpn` | `bar.lua` | `panel`, `workspace_indicator`, `tray_icon` with a label for each module `pillModules` lists, a flat button for the clock |
| `MediaPlayer`, `CcButtons`, `CcSliders`, `NotificationModule`, `WifiPanel`, `BluetoothPanel`, `CountdownModule` | `control.lua` | `quick_tile` for Wi-Fi, silent, the timer and Bluetooth, a `list_view` behind each tile's arrow, `scale` sliders, `media_controls`, the notification history |
| `NotificationPopup`, `NotificationStack` | `notify.lua` | the `org.freedesktop.Notifications` server, the `notification` stack under the pill and the `notification_center` |
| `OsdBar`, `FullscreenOsd` | `osd.lua` | `level_osd` for volume, brightness, battery and the timer |
| `MediaPopup`, `MprisModule` | `mediapopup.lua` | `image` and `media_controls` for the track that just started |
| `CalendarBox`, `Datetime`, `IpStatus`, `DataUsage`, `WeatherModule`, `WeatherPopup` | `dashboard.lua`, `weather.lua` | `avatar`, buttons, the `calendar` with public holidays marked, the weather |
| `AppLauncher` | `launcher.lua` | `launcher` over every desktop entry |
| `Cliphist` | `cliphist.lua` | `launcher` over `cliphist list` |
| `WallpaperSwitcher` | `wallpapers.lua` | `launcher` over `wallpapersDir` beside a `wallpaper` preview |
| `Theme.qml` | `skins/chillpill` | a skin package that extends `pixel` |
| `config.jsonc` | `config.lua` | the same keys, read from `~/.config/chillpill/config.json` |

`services.lua` reads the machine through morf's library services: battery
from UPower, the track from MPRIS, Wi-Fi from NetworkManager and Bluetooth
from BlueZ over D-Bus, sound from `morf.audio`, the backlight, uptime and
traffic from `lib.services.sysinfo`. Each one that cannot be reached
reads as absent: no bus and no Hyprland still give a working pill.
`hypr.lua` reads workspaces from Hyprland's own sockets. `keyboard.lua` is
the layer surface with the keyboard that the launcher, the clipboard, the
wallpapers and the Wi-Fi password each open.

## The skin

`shell/skins/chillpill` is a skin package: `pixel` in ChillPill's greys
(dark, light and high contrast) and its Monocraft face, shipped in
`skins/chillpill/fonts` (OFL-1.1) and set at 18 px, where its pixels are
pixel's 2 px cells. It sits beside `init.lua` because a
package is found as `skins/<id>/skin.lua` on the configuration's module
path, and its fonts are registered from there.

The shell starts in it, dark. An appearance file
(`~/.config/morf/appearance.json`, or `MORF_SKIN`) chooses another and
its scheme; the shell rebuilds itself in the new skin as the file changes.
`chillpill skin` answers which one draws it now.

## Keys

The original toggles its panels with `qs ipc call <module> toggle`; here
the same program, given a verb, calls it on the running shell
(`target/release/examples/chillpill <verb>`):

| verb | does |
|---|---|
| `launcher` | opens the app launcher |
| `cliphist` | opens the clipboard history |
| `wallpapers` | opens the wallpaper switcher |
| `control` | opens the control center |
| `wifi`, `bluetooth` | opens the control center with that list out |
| `dashboard` | opens the mini dashboard |
| `osd <kind> [level]` | shows the OSD: `volume`, `brightness`, `battery` or `timer`, at a level from 0 to 100 or the one read now |
| `notify <summary> [body]` | posts a notification of its own |
| `close` | closes everything |
| `skin` | answers the skin in use |

`toggle <name>` takes the original's names too: `appLauncher`,
`controlCenter`, `miniDashboard`, `wallpaperSwitcher`, `cliphist`.

In the launcher, clipboard and wallpaper surfaces: type to filter, arrows
to move, Enter to choose, Escape to clear and then leave. The wheel over the
volume module changes the volume and a right click mutes it; a click on a
workspace switches to it. The timer tile starts and stops; its arrow lists
the presets. Reboot and power off ask for a second click within three
seconds.

## Settings

`~/.config/chillpill/config.json`, with the original's keys; comments and
trailing commas are fine. The defaults are in `config.lua`. `country` is
new: the two letters the calendar's public holidays are fetched for.
`pillScale`, `dpiScale`, `fontFamily` and `iconFont` are gone: the
skin sets the faces, and the appearance's `text_scale` the size.

Gone from the original too: removing a clipboard entry with Delete,
forgetting a Bluetooth device, and album art fetched over HTTP (a local
`file://` cover still shows).

## Shape

One fullscreen layer surface holds the pill, the panels, the popups and
the OSD; its input region is exactly the parts that can be clicked, so the
desktop underneath keeps working. The launcher, the clipboard history, the
wallpaper switcher and the Wi-Fi password prompt each get a layer surface of
their own with exclusive keyboard focus.

Every output runs the configuration once. A verb from the terminal reaches
all of them and the instance on the focused monitor acts; the pill on each
output follows the focused monitor's workspaces, or `MORF_MONITOR`'s. The
notification server can be owned by only one instance, so popups appear on
one output.

Needs: PipeWire or PulseAudio, NetworkManager, BlueZ, UPower, `hyprctl`
and hyprpaper; optionally `cliphist` and `wl-copy` for the clipboard,
`brightnessctl` when the backlight cannot be written, `curl` for the
weather and holidays.
