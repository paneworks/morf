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

Run the embedded Rust examples:

```sh
cargo run -p morf --example task_studio
cargo run -p morf --example shell_demo
```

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
