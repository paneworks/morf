# Testing without a compositor

`morf::testing` runs a configuration *headless*: no Wayland, no GPU unless
a picture is asked for, and the same answer every run. It is what the
workspace's own Lua suites use, and what an application or shell built on
`morf` uses for its own tests.

- **Nothing connects to Wayland.** `WAYLAND_DISPLAY`, `WAYLAND_SOCKET`,
  `HYPRLAND_INSTANCE_SIGNATURE`, `NIRI_SOCKET` and `SWAYSOCK` are removed
  from the process before anything runs, so neither the configuration nor a
  program it starts finds the session. With `no_dbus` (the default) the bus
  addresses point nowhere and every bus call fails at once.
- **Screens are made up.** The size given (default `1920x1080` for specs,
  `1280x800` for checks) is every screen's logical size;
  `morf.capabilities.headless` is `true`. Surfaces are sized and placed as
  a compositor would from `morf.surface` and each window's settings.
- **Time is virtual.** Timers and animations run on a clock that moves only
  when the runner moves it, a frame per 16 ms. Things outside the process --
  a child's output, a D-Bus reply, a file -- still arrive on the wall clock.
- **Input goes through the shell's own paths**, hit-tested against the
  layout the surface was last laid out with.
- **A spec's home is a scratch one.** `run_lua_spec` points
  `XDG_CONFIG_HOME`, `XDG_DATA_HOME`, `XDG_STATE_HOME` and
  `XDG_CACHE_HOME` at a folder under `$TMPDIR`, emptied for each spec file
  and removed after it (`SpecOptions::isolate`, on by default).

## `morf::testing`

| function | what it does |
|----------|--------------|
| `check_file(path, options)`, `check_source(lua, options)` | loads a configuration, makes its IPC `calls` in turn (each followed by a settle of up to five seconds), settles it (`settle_ms`, default 250) and returns a `CheckReport`: `errors` (a load that failed, a call that failed, a Lua error in a callback, binding or handler, a line logged at `error`), `warnings`, the `surfaces` it declared and the `nodes` each holds |
| `render_file_png(path, surface, out, options)` | the same, then draws a surface (`"screen"` for all of them) to a PNG with the GPU renderer |
| `run_lua_spec(path, &SpecOptions)` | runs a `*_spec.lua` file (below) and returns a `SpecReport`: `passed`, `failed`, `skipped`, each failure with the spec, the test's name, the message and the last warnings the configuration logged, and `cases`: every test with whether it passed, why it was skipped and its diagnostics |
| `check_skin(id or dir)` | holds a skin package to `lib.kit.check.skin`: its manifest and chain, the widget contract in each variant, its colours' contrast, its motion verbs |
| `skin_report(id or dir)` | the skin checker's report (`lib.kit.check_report`): a `SkinReport` with each section's undrawn slots, the missing verbs, contrast failures, drawings still made of rectangles, each control's build cost and the timing written inline, and `table`, the same as lines to print |
| `check_kit(name or path)` | loads a kit's configuration (`lib/kit/skins/<name>/check.lua` for `default` and `adwaita`, or any file that installs a kit as `require("kit")`) and holds the kit to the contract, the editor group and every libadwaita row marked done; `notes` give the coverage |
| `write_type_defs(dir)` | writes the LuaLS stubs (`morf.lua`, `morf/ui.lua`, and with the kit `kit.lua` from `lib.kit.luals`) |
| `run_kit_lua(name, lua)`, `run_kit_lua_file(path)` | runs Lua as a function body in a headless host with the kit and the library, and returns the string it returns |

`TestOptions` is a builder: `size`, `skin`, `variant`, `lua_dir`, `args`,
`app_mode` (a windowed application rather than a shell), `signal`, `call`
(an IPC verb and its arguments) and `module` (a native Rust module, as
`App::module` registers it).
`SpecOptions` holds `size`, `scale`, `filter` (test names), `snapshots`,
`lua_dirs`, `no_dbus` and `isolate`.

`App::run_headless(w, h)` and `Shell::run_headless(w, h)` give a
`HeadlessApp` built exactly as `run()` would build it: `settle(ms)`,
`call_ipc(verb, args)`, `errors()`, `surface_labels()` and `render_png`.

## The suites

```sh
cargo test -p morf --test lua_specs          # library/tests/*_spec.lua
cargo test -p morf --test example_specs      # examples/**/tests/*_spec.lua
cargo test -p morf --test skin_checks        # check_skin and check_kit on what ships
cargo test -p morf --test example_programs   # the gallery, editor, settings, skins and chillpill examples, headless
MORF_SPEC_FILTER=gallery_spec cargo test -p morf --test example_specs
```

`examples/skins/tests` holds the example skin packages' specs, each
installing its package in the run's scratch site folder and choosing it:
`probe_spec`, `dusk_spec` (tokens, a slot's surface and a verb over
adwaita's), `lattice_spec` (a shape in WGSL, its layers and where a press
lands on it) and `dial_spec` (a Range written in Lua: its dial, keys and
screen reader).

`MORF_SPEC_FILTER` keeps the spec files whose path contains it. A spec
that calls `test.snapshot` writes its pictures to `tests/snapshots` beside
it when there is a GPU (run under `nixVulkan` or `nixLavapipe` in the
development shell) and skips them otherwise. `oslo make lua-test` runs
`lua_specs`, `example_specs` and `skin_checks`.

`library/tests/skin_slot_sheets_spec.lua` draws every slot of each
shipped skin, light and dark, on three sheets (widgets, windows, shell;
`library/tests/sheets.lua` lays them out in a labelled grid) and holds
each to its baseline in `library/tests/snapshots/sheets`. The baselines
are drawn in the development shell's faces with the test fonts
(`tools/test-fonts.sh`); a skin whose faces resolve otherwise is drawn
but not compared. A drawing that changes a sheet on purpose takes a new
baseline: delete the file and run the spec again.

The `morf_dev` example is the same API from a shell:

```sh
cargo run -p morf --example morf_dev -- types library/types
cargo run -p morf --example morf_dev -- check examples/skins/desk.lua
cargo run -p morf --example morf_dev -- test library/tests/kit_adwaita_spec.lua
cargo run -p morf --example morf_dev -- lua tools/widgets_guide.lua
```

`check` takes `--size WxH`, `--after MS` (the settle, default 250),
`--ipc "VERB ARGS"` (repeatable, its arguments split on spaces) and the
configuration's operands after `--`, prints
`surface LABEL N nodes` for each surface and then each error and warning,
and exits non-zero on an error. `test` prints TAP (`ok N - name`, `not ok N - name` with `#` diagnostics,
`# SKIP` for a skipped test, a `# path` line before each file's tests and
a file that does not load as one failed test), ends with
`# P passed, F failed, S skipped in T s`, and takes `--no-dbus`; `lua`
prints what a file run by `run_kit_lua_file` returns.

## CI

`.github/workflows/tests.yml` runs two jobs on every push to `develop` and
`main` and on every pull request. Both install the Rust that
`rust-toolchain.toml` names; the flake's development shell reads the same
file, so CI and `nix develop` build with one compiler.

- **verify**: `tools/layers.py --strict`, no Rust source over 500 lines
  (`oslo make rust-loc-check`), `cargo fmt --check`, `cargo check`,
  `cargo clippy --all-features -- -Dwarnings`, `cargo test --workspace
  --all-targets` with the default features (which includes `lua_specs`,
  `example_specs`, `skin_checks` and `example_programs`), `cargo test
  -p morf-lua --features jit` for the JIT tier, then the docs check
  (`oslo make docs-check`).
- **gpu**: the tests that draw, on lavapipe, mesa's software Vulkan driver
  (`mesa-vulkan-drivers`, chosen with `VK_DRIVER_FILES`): every
  `morf-render` test, including those ignored as "requires a GPU adapter",
  and `morf`'s own tests, whose `test.frame` and `test.snapshot` calls
  then render instead of skipping.

`oslo make gpu-test` runs the gpu job's tests locally on the same driver:
`nixLavapipe`, from the development shell, runs a command with lavapipe
as the only Vulkan driver.

Ignored tests that neither job runs directly:

| tests | why |
|-------|-----|
| `morf-lua`: `lib_hyprland::live::hyprland_library_reads_the_live_compositor` | needs a running Hyprland |
| `morf-lua`: the twelve `private_bus_*` tests | the test above each one runs them inside `dbus-run-session` |
| `morf-text`: the seven `probe_tests` | diagnostics that print what they measure |
| `morf-image`: `benchmark_capture_preview`; `morf-lua`: `bench_vm`; `morf-paint`: `boxing_a_contour_opens_a_fraction_of_it` | measurements, not checks |

## Writing a spec

A spec file is Lua with `morf.test` in it. It runs in a runtime of its own;
the configuration it loads runs in another, exactly as the shell would run
it. Running the file registers its tests; each is then run on its own, so
one that fails -- an assertion, a Lua error, a configuration that would not
load, a loop that never ends -- fails alone. A test also fails when one of
the configuration's bindings or effects raised an error during it, unless
the spec read past it with `test.clear_logs()`.

```lua
local test = morf.test

test.describe("counter", function()
  test.before_each(function()
    test.stub_run("uname", { stdout = "testbox\n" })
    test.load("counter.lua", { size = { 1280, 720 } })
  end)

  test.it("counts clicks on the button", function()
    test.click { id = "increment" }
    test.click { id = "increment" }
    test.eq(test.get({ id = "count" }).text, "count: 2")
    test.eq(test.ipc("count"), 2)
  end)

  test.it("is ready after a second of its own time", function()
    test.advance(999)
    test.eq(test.get({ id = "status" }).text, "starting")
    test.advance(1)
    test.eq(test.get({ id = "status" }).text, "ready")
  end)
end)
```

### Structure

| call | |
|------|---|
| `test.describe(name, fn)` | a group; its name prefixes its tests' |
| `test.it(name, fn)` | a test |
| `test.skip(name, reason)` | a test written down and not run, counted as skipped |
| `test.before_each(fn)`, `test.after_each(fn)` | run around every test in the enclosing `describe` (and those nested in it) |

### Assertions

Each raises an error at the spec's line when it fails, with both values
shown; `message` is put in front.

| call | passes when |
|------|-------------|
| `test.eq(actual, expected, message)` | equal; tables compared deeply |
| `test.ne(actual, other, message)` | not equal |
| `test.truthy(value, message)`, `test.falsy(value, message)` | |
| `test.near(actual, expected, tolerance, message)` | within `tolerance` (default `1e-6`) |
| `test.contains(haystack, needle, message)` | a string containing a substring, or a table containing a value (compared deeply) |
| `test.matches(text, pattern, message)` | a Lua pattern matches |
| `test.raises(fn, pattern, message)` | `fn` errors, with a message matching `pattern` if given |
| `test.fail(message)` | never |

### Assertions

Each raises an error at the spec's line when it fails, with both values
shown; `message` is put in front.

| call | passes when |
|------|-------------|
| `test.eq(actual, expected, message)` | equal; tables compared deeply |
| `test.ne(actual, other, message)` | not equal |
| `test.truthy(value, message)`, `test.falsy(value, message)` | |
| `test.near(actual, expected, tolerance, message)` | within `tolerance` (default `1e-6`) |
| `test.contains(haystack, needle, message)` | a string containing a substring, or a table containing a value (compared deeply) |
| `test.matches(text, pattern, message)` | a Lua pattern matches |
| `test.raises(fn, pattern, message)` | `fn` errors, with a message matching `pattern` if given |
| `test.fail(message)` | never |

### The configuration under test

| call | |
|------|---|
| `test.load(path, options)` | loads a configuration, replacing the one loaded before (whose children are killed and reaped first). `path` is looked for beside the spec, then from the working directory |
| `test.load { source = [[...]] }`, `test.source(text, options)` | a configuration written in the spec |
| `test.surfaces()` | `{ label, kind, name, width, height, x, y, visible, blend }` for each surface, the primary first; a popup at the default blend shows its parent's |
| `test.reload()`, `test.reload { source = [[...]] }` | reloads the configuration in place, from its file or from that source, through the same worker command and host turn the shell's supervisor drives; returns `true`, or `false` and the error. A failed reload keeps the running configuration, and while the engine's error band is shown it is among the primary surface's nodes (`id = "morf-reload-error"`, its text `"morf-reload-error-text"`) |
| `test.problems()` | what the runner itself found wrong since load: a frame that failed or that the host skipped for its layout, a layout that could not be made, a surface that could not be worked out |

`options`: `size = { w, h }`, `screens = n`, `args = { ... }` (the
configuration's own arguments, what follows `--`: `morf.args`,
`morf.options`, `morf.operands`), and `env = { NAME = "value" }` --
what `morf.env` answers for those names (`false` for unset). `env` is seen
by the configuration only, not by programs it starts. `runtime_path = {
"dir", ... }` adds module roots after the configuration's folder, as
`MORF_RUNTIME_PATH` entries are: what `require` finds there is imported.


### Time

| call | |
|------|---|
| `test.advance(ms)` | moves the virtual clock: a frame every 16 ms (services polled, animations ticked, surfaces laid out) and a stop at every timer deadline in between, so each timer fires at its own time |
| `test.settle(limit_ms)` | steps frames until nothing moves -- no animation running, no layout converging, no service with news -- or `limit_ms` (default 5000) has passed; returns the virtual milliseconds it took |
| `test.wait(predicate, timeout_ms, message)` | for answers from real processes: steps frames while waiting up to `timeout_ms` (default 2000) of **wall** time for `predicate()` to return something true, and returns it |
| `test.now()` | the virtual clock, in milliseconds since load |
| `test.shortcuts_inhibited()` | whether the configuration asks the compositor to hold its shortcuts off it now (`morf.shortcuts.inhibit`) |

Every input call and `test.ipc` is followed by a frame of no time, so the
layout a following `test.find` reads already shows what it did; effects run
as the shell runs them, once per handler.

### Input

Points are surface-local logical pixels on the primary surface unless
`options.surface` names another. Where a
point is taken, a node or a query for one may be given instead, meaning its
centre and its surface. Keys go where a compositor would send them: to the
surface a button was last pressed on (a settings window clicked into), or
the primary before anything was.

| call | |
|------|---|
| `test.click(x, y [, { button, surface }])`, `test.click(query)` | motion, press and release; `button` is `left` (default), `right`, `middle`, `back`, `forward` or a Linux button code |
| `test.touch(phase, id, x, y [, {surface, time_ms}])`, `test.swipe({x,y}, {x,y} [, {duration, steps, surface}])` | touch contacts and timed swipes through the actual touch path; phases are `down`, `move`, `up`, `cancel`; optional `time_ms` replays a wrapping compositor timestamp independently of virtual frame time; swipes default to one sample per 16 ms. A tap a pan could take is delivered 60 ms after its `up` (see "Gestures" in `docs/UI.md`): advance past that, or settle, before reading its click |
| `test.move(x, y)`, `test.press(x, y)`, `test.release(x, y)` | the pieces of a click |
| `test.leave([{ surface }])` | the pointer leaving the surface it is on (or the one named), as a compositor says when it moves off the input region or takes the pointer: `hovered` and every `contains_pointer` there go false, and a press held there ends with no click |
| `test.drag({ x1, y1 }, { x2, y2 }, { steps, button })` | press, move in steps, release |
| `test.wheel(dx, dy [, { x, y, surface }])` | a wheel turn at the pointer (or `x, y`); positive `dy` scrolls down |
| `test.key(name [, modifiers])` | one key pressed and released: an X keysym name (`Return`, `Escape`, `Tab`, `BackSpace`, `Left`, `Page_Down`, `F5`, …) or one character. `modifiers` is a list or a string: `"ctrl+shift"`; `{ phase = "down" }` only presses it and `{ phase = "up" }` only lets it go -- Alt held across another key -- as the third argument |
| `test.type(text)` | each character as a key; `\n` is Return |

### Finding nodes

A node is a table: `handle`, `element` (`"Text"`, `"MouseArea"`, …), `id`,
`text` (for text nodes; for a glyph shape, the glyph its morph is nearer),
`x`, `y`, `width`, `height` (its box on its
surface, through every transform above it), `visible` (it, every ancestor
and its surface shown, and not fully transparent), `opacity` (its own),
`exiting` (it is playing its `exit`: drawn, but out of the layout and
taking no input), `contains_pointer` (the pointer, where the last
`test.move` left it on this surface, is inside the node's box -- what the
node's own `contains_pointer` says once something reads it), `focused` and
`visual_focus` (it has focus, and a keyboard gave it), `depth`, `parent` (a
handle), `surface` (the label) and `surface_kind`. A node's `id` is an
ordinary property every element has and nothing in the engine reads:
`ui.Rect { id = "panel", ... }`.

| call | |
|------|---|
| `test.find(query)` | the first node, in paint order, that matches, or `nil` |
| `test.get(query)` | the same, failing the test when there is none |
| `test.find_all(query)` | every match |
| `test.nodes()` | every node on every surface |
| `test.text_of(node)` | the node's text and its descendants', joined by spaces |

`test.resize_window(surface, width, height)` configures a window (by its
surface label or title) to a new size, as a compositor does when a person
resizes it or a phone fits it to its screen.

`test.prefer(name, value)` says what the desktop prefers, as the settings
portal would: `"color_scheme"` (`"dark"`, `"light"`, `"none"`),
`"contrast"` (`"high"`, `"none"`), `"reduced_motion"`, `"accent_color"`
(a colour's text, or `nil`) or `"scale"`. Every binding that reads
`morf.prefers` follows.

`test.accessible(query)` returns the tree a screen reader would be given,
one row per accessible node, root first: `role`, `name`, `description`,
`value`, `minimum`, `maximum`, `checked`, `expanded`, `selected`,
`disabled`, `focusable`, `focused`, the box, `children` (how many),
`surface`, `id`, `handle` and the accessible `parent`; a query filters the
rows. `test.accessible_action(row, action, value)` does what a screen
reader asks of it (`"click"`, `"focus"`, `"increment"`, `"decrement"`,
`"expand"`, `"collapse"`, `"set_value"`).

A query is a table of fields that must all equal the node's (`{ id =
"count" }`, `{ element = "Text", visible = true }`, `{ text = "add one" }`,
`{ text_contains = "add" }`, `{ surface = "toplevel" }`), a string (an `id`
or an exact `text`), or a function of the node returning true.

### Talking to it

| call | |
|------|---|
| `test.ipc(verb, ...)` | calls a `morf.ipc` handler and returns what it returned |
| `test.ipc_verbs()` | the verbs it registered |
| `test.logs(level)` | `{ level, message }` for each line logged since load (or since `test.clear_logs()`) at `level` (`debug`, `info`, `warn`, `error`) or above |
| `test.clear_logs()` | |
| `test.stub_run(program, result)` | from now on, `morf.process.run` of `program` (its `argv[1]`, or that path's last part) does not start anything: the callback gets `result` -- `{ ok, code, stdout, stderr }`, missing fields filled in (`ok` from `code`), or a string meaning `stdout` -- on a later turn of the loop, as a real run's would come. Stubs outlast `test.load` within a spec file |
| `test.clear_stubs()` | |
| `test.runs()` | the argv of every `morf.process.run` since load, stubbed or not |
| `test.io()` | what the configuration waits on from outside: `pending` socket requests and connects, and `synced`, by path, the last `__morf_test.sync>>` line each connection read |
| `test.drain(serve, predicate, timeout_ms)` | calls `serve` (a fake living in the spec) until nothing is pending and `predicate(test.io())`, if given, holds; fails after `timeout_ms` (default 30000) of wall time |
| `test.resources()` | what the configuration holds open, as the engine counts it: `{ dbus_subscriptions, dbus_calls, timers, processes, connections, file_watches, owned_hooks }` -- compare with a baseline to prove a teardown gave everything back |
| `test.snapshot(name [, { surface, baseline, threshold, tolerance }])` | renders to `name` in `SpecOptions::snapshots` (default `snapshots/` beside the spec, which git ignores); returns `true, path`, or `false, reason` when there is no GPU -- the test goes on. With `baseline = true` the picture is held to `name` in `snapshots/` beside the spec: written there, with a note, when there is none, else compared -- a pixel differs when a channel is more than `threshold` (0 to 255, default 24) off, and more than `tolerance` of them (a share, default 0.0005) fail the test, which names where the new picture went (`morf-snapshots/` in the system's temporary folder) |
| `test.frame([{ surface }])` | renders the surface now (`"screen"` for all of them) and keeps the picture to read back, or returns `nil, reason` when there is no GPU: `frame.width`, `frame.height` in pixels at the runner's scale, `frame.pixel(x, y)` the straight colour there as `"#rrggbbaa"`, and `frame.region { x, y, width, height }` the region summed up -- its `mean` colour and its luma's `luma` (mean), `variance`, `min` and `max`, from 0 to 1 |
| `test.note(text)`, `test.log(...)` | a line kept with the test's result (`run_lua_spec` does not report them; put what a failure should say in its assertion's message) |
| `test.frames()` | the host's frame accounting since the last call (or load), and a new window begun: `{ frames, late, overruns, turns, motion_turns, worst_ms, mean_ms, refresh_ms, stages, owners, summary }`. `stages` is the wall time charged to `services`, `handlers`, `flush`, `motion`, `layout`, `paint` and `waiting` (no stage: between turns), `owners` how many overruns -- frames over 2.4x the refresh interval -- each held the most of, and `summary` a one-line account of it. Times are the wall clock's, not the virtual one's |

## What is not simulated

- No compositor answers anything: screencopy, toplevel lists, the
  clipboard, drag and drop, idle and session-lock requests are accepted and
  go nowhere. A popup is sized but not positioned against its parent the way
  `xdg_positioner` would place it; a floating window has no position.
- Timers are virtual; `morf.time.elapsed`, the text caret's blink and the
  wall-clock time of day (`morf.time.clock`, `os.time`) are not.
- One runtime is driven: a spec loads the configuration for the first
  screen (the rest are in `morf.screens`), where a shell runs one per
  screen.
- Keys are keysyms with the text they type; there is no keymap, so a
  configuration that reads raw keycodes sees none.
