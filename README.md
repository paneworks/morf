<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/logo-light.svg">
    <source media="(prefers-color-scheme: light)" srcset="docs/logo-dark.svg">
    <img src="docs/logo-dark.svg" alt="morf" width="520">
  </picture>
</p>

<p align="center"><em>Rust + Lua UI rendering and Wayland desktop shell library</em></p>

`morf` is a pure Rust library workspace embedding [Luna](https://github.com/onix-os/luna) as a declarative Lua UI DSL, paired with a native scene graph, layout engine, wgpu renderer, Wayland host, widget kit, and shipped skins (`base`, `adwaita`, `pixel`, `material`, `tsugumori`). Complete desktop shells and applications (such as `evaa`) link `morf` directly as a crate dependency.

```
crates/
  core/      morf-value  morf-scene  morf-layout
  graphics/  morf-text  morf-vector  morf-image  morf-paint  morf-render
  platform/  morf-app  morf-desktop  morf-io  morf-audio  morf-terminal  morf-system
  engine/    morf-shader  morf-runtime  morf-kit  morf-lua
  frontend/  morf  morf-host
```

## Using Morf as a Rust library

Depend on `crates/frontend/morf` (`morf`), write UI layouts and custom skin extensions in Lua, and keep application state, threads, and native modules in Rust:

- `morf::App` — windowed Wayland applications with native Rust modules (`require("my_mod")`), shared reactive signals, and the embedded widget kit + skins (`adwaita`, `pixel`, `material`, `tsugumori`).
- `morf::Shell` — multi-output Wayland layer-shell desktops, `ext-session-lock` lock screens, and greeters with custom control socket namespaces (`Shell::new().namespace("eva")`) and `.lua_dir(...)` skin/widget extensions.
- `morf::IpcClient` — typed control-socket client for calling IPC verbs, reading logs, and managing running shell/app instances.
- `morf::testing` — headless `check_file`, `check_source`, `render_file_png`, `run_lua_spec`, `check_skin`, `check_kit`, and `write_type_defs` helpers.

## Examples

Rust programs in [`crates/frontend/morf/examples`](crates/frontend/morf/examples):

```sh
cargo run -p morf --example task_studio            # an App over a Rust task store
cargo run -p morf --example shell_demo             # a Shell top bar
cargo run -p morf --example gallery [SKIN]         # the Adwaita gallery, in SKIN or the appearance's skin
cargo run -p morf --example editor [SKIN]          # the editor: a dock of canvases
cargo run -p morf --example settings [SKIN]        # the settings application
cargo run -p morf --example skins [SKIN]           # the shipped skins side by side
cargo run -p morf --example chillpill              # the ChillPill shell for Hyprland
cargo run -p morf --example chillpill -- launcher  # one of its IPC verbs, on the running shell
```

Lua they and the tests run, in [`examples`](examples):

- `apps/adwaita`: the gallery after libadwaita's demo, every kit widget page
  for page, with a header switch that restyles its window in another skin live;
- `apps/editor`, `apps/settings`, `apps/skins`: applications on the kit's dock
  and canvases, its preference rows and dialogs, and the shipped skins side by side;
- `shells/chillpill`: ChillPill-Shell, the pill bar for Hyprland, built only from the
  kit's shell archetypes and drawn by its own skin package, `pixel` in its greys and font;
- `skins/probe`: a skin package written outside the library;
- `skins/dusk`, `skins/lattice`, `skins/dial`: skin packages at each layer of
  customising: adwaita's tokens, a slot and a verb replaced; a whole skin in Lua
  with its own shape in WGSL; the Range archetype replaced by a knob in Lua.

Their specs (`examples/**/tests/*_spec.lua`) run headless with
`cargo test -p morf --test example_specs`; see [`docs/TESTING.md`](docs/TESTING.md).

## Development & Verification

```sh
oslo make build
oslo make test
oslo make lua-test
oslo make verify
```

Architecture & crate layering rules: [`docs/SYSTEM.md`](docs/SYSTEM.md).
Writing Lua UI, layout, state, animation, SDF, shaders, kit & skins: [`docs/UI.md`](docs/UI.md).
Processes, files, sockets, D-Bus, and `morf.*` namespaces: [`docs/IO.md`](docs/IO.md).
Writing or changing a skin, from a setting to a new archetype: [`docs/SKINS.md`](docs/SKINS.md).
