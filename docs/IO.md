# Processes, files and the system in morf

A configuration talks to the rest of the system through child processes
and sockets. Both are event-driven: you start one whenever you like — at
the top level, in a click handler, in a timer, in another callback — and
morf calls you back on the main loop as output arrives. Nothing polls, so
an idle shell costs nothing and a line is seen when it is written.

```lua
local morf = require("morf")   -- require("morf.process") is morf.process
```

## The API by namespace

Every `morf.<namespace>` and what it holds; `require("morf.<namespace>")` is
the same table. This guide covers the system side, [UI.md](UI.md) the screen.

| Namespace | Members | Guide |
|---|---|---|
| `morf` | `app_id`, `appearance`, `args`, `broadcast`, `capabilities`, `channel`, `effect`, `env`, `executable`, `instance_id`, `ipc`, `launch_time_ms`, `list_model`, `module_roots`, `on_reload`, `operands`, `options`, `prefers`, `process_id`, `quit`, `reload`, `reloadable`, `satisfies`, `screens`, `service`, `shared`, `shell_id`, `signal`, `state`, `surface`, `sync_view`, `theme`, `transform_watcher`, `version`, `windows` | both |
| `morf.animation` | `active`, `finish`, `fling`, `impulse`, `pause`, `paused`, `play`, `progress`, `restart`, `resume`, `reverse`, `seek`, `set_enabled`, `stop` | [UI](UI.md) |
| `morf.apps` | `appstream`, `entries` | [IO](IO.md) |
| `morf.audio` | `available`, `default_sink`, `default_source`, `device`, `equalizer_curve`, `monitor`, `move_stream`, `on_changed`, `set_channel_volumes`, `set_default`, `set_mute`, `set_volume`, `spectrum_filter`, `spectrum_resample`, `stream` | [IO](IO.md) |
| `morf.clipboard` | `set`, `supported`, `watch` | [UI](UI.md) |
| `morf.color` | `distinct`, `hct`, `hsv`, `mix`, `oklch`, `random`, `rgb`, `scale`, `tonal_palette` | [UI](UI.md) |
| `morf.dbus` | `call_async`, `list_names`, `name_has_owner`, `name_owner`, `on_name_owner_changed`, `proxy`, `serve` | [UI](UI.md) |
| `morf.drag` | `start` | [UI](UI.md) |
| `morf.easing` | `color`, `curve`, `number`, `point`, `rect`, `value` | [UI](UI.md) |
| `morf.encoding` | `base64_decode`, `base64_encode`, `sha1`, `sha256`, `url_decode`, `url_encode`, `uuid` | [UI](UI.md) |
| `morf.focus` | `clear`, `get`, `next`, `previous`, `set` | [UI](UI.md) |
| `morf.fs` | `copy`, `dir`, `disk`, `exists`, `expand`, `file`, `glob`, `home`, `is_dir`, `is_file`, `join`, `lines`, `list`, `matches`, `mkdir`, `read`, `read_async`, `read_link`, `remove`, `rename`, `stat`, `symlink`, `view`, `watch`, `write` | [IO](IO.md) |
| `morf.geometry` | `arc`, `graph_grid`, `hatch`, `hatch_under`, `lobes`, `polygon`, `regular`, `ruler`, `sector`, `segments`, `shape_curves`, `shape_names`, `shape_path`, `shape_segments`, `star`, `ticks` | [UI](UI.md) |
| `morf.greetd` | `connect`, `converse` | [IO](IO.md) |
| `morf.http` | `get`, `post`, `query`, `request` | [IO](IO.md) |
| `morf.idle` | `inhibit`, `subscribe` | [IO](IO.md) |
| `morf.image` | `annotation_bounds`, `annotation_hit`, `annotation_path`, `annotation_pick`, `compose`, `from_dbus`, `has_icon`, `icon`, `info`, `limits`, `palette`, `pixel`, `preview`, `process`, `release` | [IO](IO.md) |
| `morf.input_method` | `commit`, `delete`, `subscribe` | [UI](UI.md) |
| `morf.json` | `array`, `decode`, `encode`, `null`, `object` | [IO](IO.md) |
| `morf.keys` | every named key's keysym (`Down`, `Return`, `F1`...) | [UI](UI.md) |
| `morf.lock` | `on_locked`, `on_state`, `state`, `surface` | [UI](UI.md) |
| `morf.log` | `debug`, `error`, `info`, `warn` | [UI](UI.md) |
| `morf.output_power` | `set` | [UI](UI.md) |
| `morf.overlay` | `close`, `is_open`, `open`, `track` | [UI](UI.md) |
| `morf.pam` | `authenticate`, `session` | [IO](IO.md) |
| `morf.paths` | `cache`, `session`, `shell`, `state` | [IO](IO.md) |
| `morf.process` | `detach`, `kill`, `open`, `run`, `spawn`, `view` | [IO](IO.md) |
| `morf.screencopy` | `capture`, `capture_window`, `release`, `save` | [IO](IO.md) |
| `morf.shader` | `data`, `define` | [UI](UI.md) |
| `morf.shortcuts` | `inhibit`, `subscribe` | [UI](UI.md) |
| `morf.socket` | `connect`, `open`, `request`, `server` | [IO](IO.md) |
| `morf.status_notifier` | `subscribe` | [IO](IO.md) |
| `morf.terminal` | `listen`, `parse` | [IO](IO.md) |
| `morf.text` | `axes`, `families`, `fuzzy` | [UI](UI.md) |
| `morf.time` | `add`, `clock`, `date`, `days_in_month`, `duration`, `elapsed`, `format`, `hour_clock`, `minute_clock`, `month`, `now`, `now_ms`, `parse`, `start_of`, `time`, `timer`, `weekday` | [UI](UI.md) |
| `morf.toplevels` | `activate`, `close`, `get`, `list`, `on_changed`, `revision`, `set_fullscreen`, `set_maximized`, `set_minimize_target`, `set_minimized` | [UI](UI.md) |
| `morf.udev` | `subscribe` | [UI](UI.md) |
| `morf.ui` | the element constructors (`Item`, `Rect`, `Text`...), `destroy`, `reparent`, `follow`, `spring`, `claims`, `view_extent`, `view_item_start` | [UI](UI.md) |
| `morf.virtual_keyboard` | `key`, `modifiers` | [UI](UI.md) |
| `morf.window` | `density`, `layer`, `menu`, `on_backdrop_click`, `on_keyboard_focus`, `on_primary`, `popup`, `primary`, `region`, `screens_revision`, `toplevel` | [UI](UI.md) |
| `morf.xkb` | `include_paths` | [UI](UI.md) |

## Running a command: `morf.process.run`

For a command that prints something and exits.

```lua
morf.process.run({ "git", "status", "--short" }, { cwd = repo }, function(result)
  if result.ok then show(result.stdout) else warn(result.stderr) end
end)
```

`result` is `{ ok, code, signal, stdout, stderr, timed_out, truncated, error, error_kind }`:

- `ok` — exited with 0, in time.
- `code` — the exit status, `nil` when a signal ended it; `signal` the signal number.
- `stdout`, `stderr` — everything printed, both together capped at
  `max_output` bytes (default 8 MiB); `truncated` says the cap was hit.
- `timed_out` — `timeout_ms` passed: the child got `TERM`, then `KILL`
  two seconds later.
- `error` — only when the program would not start at all (not found, not
  executable, bad `cwd`); `code` is `nil` then. `error_kind` names it:
  `not_found`, `permission_denied` or `process`.

Options (all optional): `env`, `clear_env`, `cwd`, `stdin` (a string written
and then closed), `timeout_ms`, `max_output`. The callback may also be given
without options: `morf.process.run(argv, function(result) end)`. The call returns
the same handle `morf.process.spawn` does, so a run can be killed.

## Streaming a process: `morf.process.spawn`

For a child that lives on and talks: `pactl subscribe`, `nmcli monitor`,
`cava`, or one you write to.

```lua
local child = morf.process.spawn {
  command = { "pactl", "subscribe" },
  on_stdout = function(line) if line:find("sink") then refresh() end end,
  on_exit = function(code, signal, timed_out) restart_later() end,
}
```

| option       | meaning |
|--------------|---------|
| `command`    | the argv, a list of strings. Never a shell: to use one, ask for it — `{ "sh", "-c", line }`. |
| `env`        | `{ NAME = "value" }`, added to what the child inherits. |
| `clear_env`  | start from an empty environment instead. |
| `cwd`        | the working directory. |
| `stdin`      | `nil` (`/dev/null`), a string (written, then end of file), or `"pipe"` (kept open for `:write`). |
| `lines`      | `true` (default): `on_stdout`/`on_stderr` get one line at a time, without its newline. `false`: raw chunks as they are read. |
| `max_line`   | longest line delivered, default 64 KiB; a longer one is cut there and the rest of it dropped. |
| `on_stdout`  | called with each line or chunk. Absent: stdout goes to `/dev/null`. |
| `on_stderr`  | the same for stderr. Absent: it goes where morf's own stderr goes. |
| `on_exit`    | `(code, signal, timed_out)`, after every line has been delivered. |
| `timeout_ms` | `TERM` when it runs longer, `KILL` two seconds after. |
| `max_output` | stdout and stderr past this many bytes are read and dropped. |
| `detached`   | `true`: survives a reload or exit of morf, in its own process group. |

`morf.process.spawn` returns `nil, message` when the program cannot be started.
Otherwise the handle has:

- `:write(data)` — to a `stdin = "pipe"` child; `true`, or `false, why`
  (closed, or more than 4 MiB already waiting).
- `:close_stdin()` — end of file once what is queued has been written.
- `:kill(signal)` — `"TERM"` (default), `"KILL"`, `"INT"`, `"HUP"`, … or a
  number; returns whether it was still running.
- `:pid()`, `:running()`.
- `:close()` — stop listening: no callback runs for it again. The child is
  not killed; it loses its pipes.

A process morf holds no handle for -- one an earlier shell started, say --
is signalled by its id: `morf.process.kill(pid, signal)` (default `TERM`) returns
`true`, or `false` and the reason. Process groups and init are refused.

## Connecting: `morf.socket.connect`

A long-lived connection to a Unix socket (or TCP with `host`, `port`).

```lua
local events
events = morf.socket.connect {
  path = runtime .. "/hypr/" .. signature .. "/.socket2.sock",
  on_connect = function() events:send("subscribe\n") end,
  on_line = function(line) handle(line) end,        -- or on_data = function(chunk)
  on_close = function(reason) morf.time.timer(1000, reconnect, false) end,
}
```

The connect never blocks: `on_connect` runs when it is up, or `on_close`
runs with the reason when it is not (`"timed out"` after
`connect_timeout_ms`, default 5000, or the error). `on_close` gets `"eof"`
when the other side hung up. `on_line` splits on `\n` (bounded by
`max_line`); `on_data` hands over chunks as read. The handle has
`:send(data)` (queued until connected; `false, why` past 4 MiB waiting),
`:connected()` and `:close()`, after which no callback runs.

## Asking a socket: `morf.socket.request`

For request/reply sockets that answer and close — Hyprland's `.socket.sock`,
and anything shaped like it.

```lua
morf.socket.request(path, "j/monitors", function(reply, err)
  if reply then monitors = morf.json.decode(reply) end
end, { timeout_ms = 5000, max_bytes = 8 * 1024 * 1024 })
```

It connects, writes the request, collects until the other side closes, and
calls back once: `(reply, nil)`, or `(nil, err)` on a refused connection,
`"timed out"`, or a reply over `max_bytes`. It returns a handle whose
`:close()` abandons the request.

## Polled handles: `morf.process.view`, `morf.process.open`, `morf.socket.open`

These are pulled rather than pushed (`:next(timeout)`, `:receive(n,
timeout)`), so something has to ask them on a timer. Prefer the calls above.

## Reading off the loop: `morf.fs.read_async`

`morf.fs.read` answers at once, which is right for almost everything. A
few files are not memory but hardware: a hwmon sensor under
`/sys/class/hwmon` asks the firmware, and on a laptop one read can take
tens of milliseconds -- a dozen of them, sampled every few seconds, held
the loop for 120 ms each time, and every animation on screen with it.

```lua
morf.fs.read_async({ a, b, c }, function(ok, contents)
  -- contents[i]: the text of the i-th path, or false where it could not
  -- be read (missing, unreadable, or larger than the limit)
end, limit)
```

The files are read on a worker thread, in order, and the callback runs on
a later turn of the loop -- never inside the call. `paths` is a list (at
most 256) or one path; `limit` is the most bytes a file may have (default
16 MiB) -- a sysfs attribute reports a size of 4096 whatever it holds, so
leave it out there. Returns `true`, or `nil, message` when too much work
is already queued; a call that is wrong (not a path, a bad limit) raises.

## Watching files: `morf.fs.watch`

For a file someone else writes — a settings file another screen saves, a
history, a theme — or a folder whose contents come and go.

```lua
local w = morf.fs.watch(path, function(event)
  -- event.path  the path that changed
  -- event.kind  "changed" | "created" | "deleted" | "moved"
  -- event.name  its name: for a folder's entry, relative to the folder
end, { recursive = false })
w:close()   w:closed()   w:path()
```

- **A file** is followed by name, through its folder, so a file that does
  not exist yet can be watched: it is `created` when it appears. When its
  folder does not exist either, the nearest one that does is watched and
  the watch follows the folders down as they are made. `changed` is a
  write, or the file replaced by a rename (how editors save); `deleted` and
  `moved` are it going.
- **A folder** reports its entries: made (`created`), written (`changed`),
  removed or moved away. The folder itself going is `deleted` or `moved`
  with its own path, after which it is watched as a path that does not
  exist, until it comes back. `recursive = true` takes in every folder
  below it too (at most 4096), and those made later.
- **Bursts are coalesced**: what happened to one path between two turns of
  the loop is one callback — a hundred writes are one `changed`, an editor's
  move-aside-and-write is one `changed`, a file made and removed before the
  loop looked is nothing, one removed and made again is `changed`. At most
  64 callbacks per watch per turn; the rest wait for the next.

It costs nothing while nothing changes. Every watch in the process shares
one inotify descriptor and one thread, asleep in `poll` until the kernel
has news, which then rings the loop the way a child's output does. Nothing
is polled and there is no thread per watch.

A watch lasts as long as its handle: `:close()` ends it (no callback runs
after it, not even one already gathered), and so does the handle being
collected — keep it in a variable that lives as long as the watch should —,
a reload, and the runtime ending. `morf.fs.watch` raises for a call that
is wrong (no path, no function, a bad option, more than the limit), and
returns `nil, message` when the kernel refuses the watch.

The older `morf.fs.file(path):watch()` (`watcher:next(timeout)`) and
`morf.fs.view { watch_changes = true }` still work and sit on the same
shared watcher, pulled rather than pushed; prefer `morf.fs.watch`.

## Where a shell keeps its files: `morf.paths`

```lua
local config = morf.paths.shell("config.json")    -- next to the shell's own files
local history = morf.paths.state("history.json")  -- $XDG_STATE_HOME/morf/<shell id>/
local thumbs = morf.paths.cache("thumbs")         -- $XDG_CACHE_HOME/morf/<shell id>/
```

`morf.paths.shell(rel)`, `state(rel)` and `cache(rel)` are a path under
the shell's directory, its state directory or its cache directory; with no
`rel`, the directory itself. A `rel` that is absolute or climbs out with
`..` is an error. `morf.paths.session()` is the directories a greeter reads
its sessions' desktop entries from: `morf.apps.entries(morf.paths.session())`.

## An application's metainfo: `morf.apps.appstream`

```lua
local xml = morf.fs.read("/usr/share/metainfo/org.example.Notes.metainfo.xml")
local app, err = morf.apps.appstream(xml)            -- or (xml, { "de_DE", "de" })
-- app.id, app.name, app.summary, app.developer_name, app.project_license,
-- app.urls.homepage (by `<url type>`), app.releases[1].version / .date / .description
```

`morf.apps.appstream(xml, languages)` reads an AppStream `<component>`.
Each translated element comes in the best of `languages`, falling back to
the untranslated text. Without `languages` it uses the locale's, read as
gettext reads them (`LANGUAGE`, then `LC_ALL`, `LC_MESSAGES`, `LANG`).
`releases` are in the file's order, newest first by AppStream's rule. A
release's `description` is its markup (`<p>`, `<ul>`, `<ol>`, `<li>`,
`<em>`, `<code>`) in one language. A document that is no component gives
`nil` and a message.

## D-Bus values

`morf.dbus` converts as the bus's types suggest: numbers are numbers,
`s`/`o`/`g` are strings, arrays and structures are lists, dictionaries are
tables, a variant is its value.

**Byte arrays (`ay`) are strings.** An image's pixels, an SSID, a path sent
NUL-terminated arrive as one Lua string of those bytes — `#data`,
`data:byte(i)`, `data:sub(a, b)` — not a list of numbers (which is what
they were before, one table slot per byte). `morf.image.from_dbus` takes
the string as it comes. When sending, an `ay`
takes a string or a list of byte values:

```lua
proxy:call_with("AddConnection", {
  { signature = "a{sa{sv}}", value = {
      ["802-11-wireless"] = { ssid = { signature = "ay", value = "cafe" } },
  } },
})
```

A string that is not valid UTF-8 given where no signature says otherwise
goes as `ay`; given for an `s`, it is made valid, as always.

## System services: `morf.service`

```lua
local power = morf.service("power")
local media = morf.service("media", { owner = panel })
ui.Text { text = function() return media.state.active.title end }
```

`morf.service(name, options)` binds a system service the library's registry
(`lib.services.registry`) describes and returns its binding: `binding.state`
is ordinary reactive state, read from a binding like any `morf.state` table,
beside the service's own methods. Two are registered:

| name | service | state and methods |
|---|---|---|
| `power` | UPower and power-profiles-daemon (`lib.services.upower`) | `available`, `on_battery`, `lid_is_closed`, `lid_is_present`, `display`, `devices`, `peripherals`, `profiles` (`available`, `service`, `active`, `degraded`, `list`); `set_profile(name)`, `devices()` |
| `media` | MPRIS players (`lib.services.mpris`) | `available`, `count`, `players`, `active`; `play_pause()`, `next()`, `previous()`, `seek(s)`, `set_position(s)`, `set_volume(v)`, `set_active(name)`, `position()`, `players()` |

Options, all optional: `owner`, a node whose removal closes the binding
(after the node's own `on_destroyed`); `bus` and `service`, another bus or
bus name; `debounce_ms`; `interfaces` and `objects`, partial overrides of the
descriptor by alias; `dbus`, a stand-in for `morf.dbus` (the test seam); and
what the service's module reads itself (`media`: `tick_ms`, `clock`,
`timeout_ms`). `require("lib.services.upower").connect()` and
`require("lib.services.mpris").connect()` bind the same services, with the
options they always took.

- An unknown name raises ``unknown service `x` (registered: media, power)``;
  `registry.names()` is the list. The names come from one data file,
  `lib/services/catalog.lua` (each service's module and what it holds),
  and are the capability vocabulary a module's permissions manifest lists
  (`services = { "media", "power" }`).
- While an imported module with no approval runs its top level,
  `morf.service` refuses with `nil` and a reason, as `morf.process.run` does (the
  `services` permission group).
- `binding.close()` ends every subscription and timer the binding holds:
  true the first time, false after. A binding with no `owner` lives as long
  as its runtime and goes with it, at a reload or at exit.
  `binding.refresh()` re-reads everything before it returns.
- Binding starts nothing: a name nobody owns is read as absent, never
  activated.

### Describing a service

A descriptor is data, given to `registry.define` when the module holding it
is required. It says which objects are read, which signals change what,
and how each raw property becomes a field:

```lua
local registry = require("lib.services.registry")
registry.define {
  name = "power", bus = "system", service = "org.freedesktop.UPower", debounce_ms = 60,
  interfaces = {
    root = { path = "/org/freedesktop/UPower", interface = "org.freedesktop.UPower" },
    device = { set = "devices", interface = "org.freedesktop.UPower.Device" },
    profiles = { any_of = {
      { service = "net.hadess.PowerProfiles", path = "/net/hadess/PowerProfiles",
        interface = "net.hadess.PowerProfiles" },
    } },
  },
  objects = {
    devices = { list = { from = "root", method = "EnumerateDevices" }, from = "device", fields = {
      path = { meta = "key" },
      percentage = { prop = "Percentage", as = "percent" },
    } },
  },
  signals = {
    { from = "root", member = "DeviceAdded", adds = "devices" },
    { from = "root", member = "DeviceRemoved", removes = "devices" },
  },
  fields = {
    available = { from = "root", meta = "available" },
    on_battery = { from = "root", prop = "OnBattery", as = "bool" },
    devices = { from = "devices" },
    profile = { from = "profiles", prop = "ActiveProfile", as = "string" },
  },
  actions = {
    set_profile = { write = "ActiveProfile", on = "profiles", as = "string" },
  },
}
```

- `interfaces` names the sources fields read. A fixed source is one object:
  `path`, `interface`, and `service` when it is not the descriptor's;
  `any_of` lists such alternatives, and the first whose name is owned
  answers. A source with `set = "x"` is that interface on each member of
  set `x`. `changes = "reread"` re-reads a source on `PropertiesChanged`
  rather than merging what the signal carried; `optional = true` lets a
  member exist without it.
- `objects` names the sets: members a method lists (`list = { from, method
  }`, object paths, kept current by the `adds` and `removes` signals), or
  every bus name under a prefix (`names = { prefix, ignore }`, kept current
  by `NameOwnerChanged`). Each member has subscriptions of its own, closed
  when it leaves. A set's `fields` is a member's reading; one of them is
  `meta = "key"`, the member's path or bus name.
- `signals`: on a fixed source, `adds` or `removes` the member the signal's
  first argument names, and otherwise re-reads the source; on a set's
  source, re-reads that member. `PropertiesChanged` needs no entry: every
  source is subscribed, a change is merged in place, and a property it
  invalidates is re-read, debounced by `debounce_ms`. A name that changes
  owner is read afresh at once, and what it said before is forgotten.
- `fields` is the state's shape. A field reads `prop` (a name, or a path
  into a dictionary such as `{ "Metadata", "xesam:title" }`) from its
  source `from`, coerced by `as`, with `default` when absent. A field with
  `fields` is a nested table with the same `from`. A field `from` a set is a
  list of the members' readings sorted by key, filtered by `where = { field
  = value }` (or `{ except = value }`) and cut to `only = { columns }`. A
  `meta` field is the binder's own fact: `available` (the source answered,
  or the set is not empty), `service` (the bus name that answered), `count`.
  Every field falls back to its coerced default when its source goes.
- `as` names a coercion the registry provides (`registry.coerce`): `raw`,
  `bool`, `number`, `percent` (clamped to 0-100), `divide` (by `by`),
  `string`, `lower`, `enum` (`values[raw]`), `one_of` (raw is among
  `values`), `list_text` ("a, b"), `object_paths`, and `records` (a list of
  dictionaries as rows of `fields`, keyed by `key`).
- `actions` adds methods: `write = "Property", on = source, as = coercion`
  sets the property on whichever name answered and re-reads it, answering
  true or nil and why (`missing` when no name answers); `rows = "field"`
  answers a list field's rows as plain tables.
- `state` adds fields the descriptor does not read, for `bind` to write.

### What the format cannot say: `bind`

One function in the descriptor, `bind = function(binding) end`, runs once
before the first read for whatever the data cannot express. `media` keeps
its active-player choice, position clock and buttons there. It works
through the binding, so the binder still owns teardown:

- `binding.on_read(set, fn)`: `fn(key, reading, previous)` amends a member's
  reading before it is published;
- `binding.on_publish(fn)`: runs after each change is published;
- `binding.timer(ms, fn, repeat)` and `binding.cancel(timer)`: timers that
  end with the binding;
- `binding.own(fn)`: runs when the binding closes;
- `binding.reread(set, key)`: re-reads one member, debounced;
- `binding.members(set)`, `binding.rows(field)`, `binding.client` (the
  `dbus_client`), `binding.descriptor` (with the options' overrides
  applied), `binding.options`.

`bind` may add methods; replacing one of the binder's own (`close`,
`refresh`, `state`...) is an error, and so is any error it raises: the
binding is closed and the error is raised from `morf.service`.

## What is bounded, and what is cleaned up

- A runtime runs at most 64 children and holds at most 64 connections;
  a call past that raises.
- A runtime holds at most 256 file watches (`MORF_LIMITS=watches=N`); a
  call past that raises. Closed watches do not count.
- Each handle has at most 64 callbacks run per turn of the loop; the rest
  wait for the next turn, so one chatty child cannot starve the rest.
- A child that prints faster than its callbacks keep up with is not read
  until they catch up (past 1 MiB undelivered): it waits on its pipe, and
  memory stays flat.
- `LD_LIBRARY_PATH` is never passed to a child unless `env` names it. morf
  may be started through a wrapper (nixGL and the like) that points it at
  libraries a system binary must not load.
- Every child is reaped. On a reload, or when morf exits, each child the
  configuration started is killed and reaped, except `detached` ones, and
  every connection is closed and every watch dropped; nothing from the old
  configuration calls into the new one.
- A `morf.service` binding gives back its subscriptions and timers when it
  is closed, when its `owner` node is removed, or with its runtime.
- morf's own reload-on-save follows the configuration's `.lua` files
  through the same shared watcher: it sleeps until one is written, waits
  for 50 ms of quiet, and reloads when the files' sizes or times actually
  differ — never by looking at every file on a timer.

## Devices and streams: `morf.audio`

`morf.audio.sinks`, `.sources` and `.streams` are list models (for a
`Repeater`, or `:len()` and `:get(i)`); `default_sink()`,
`default_source()`, `device(id)` and `stream(id)` answer one row. A device
row has `id`, `name`, `description`, `kind`, `volume` (as a mixer shows it,
0 to 1.5), `volumes` (the same per channel, in the device's order),
`channels`, `muted`, `default` and `icon_name`; a stream row has `id`,
`app_name`, `app_id`, `binary`, `icon_name`, `media_name`, `direction`,
`device` (where it plays or records), `volume`, `muted`, `channels` and
`pid`. Bindings that read them follow the server.

- `set_volume(id, v)` sets a device's or stream's volume, keeping its
  balance.
- `set_channel_volumes(id, { v1, v2, ... })` sets each channel's own, in
  channel order: the balance, or one channel alone. Fewer values than
  channels leave the rest as they are.
- `set_mute(id, muted)`, `set_default(id)` (a device), and
  `move_stream(stream, device)` (playback to a sink, recording to a
  source).

Each answers false for an unknown id, and sends nothing then.

## Levels, bands and beats: `morf.audio.monitor`

A monitor listens to a device — the default sink when `device` is `nil`,
so what is playing — on the sound server's own thread, and hands the
configuration what it measured, between frames:

```lua
local meter = morf.audio.monitor {
  device = nil, rate_hz = 30, bands = 24, delay = "device",
  on_level = function(left, right, bands) end,   -- peaks 0..1, and band energies 0..1
  beat = true,
  on_beat = function(strength) pulse:set(strength) end,
  on_tempo = function(bpm, confidence) end,
}
meter.bpm, meter.confidence   -- the latest tempo estimate, or nil before there is one
meter:stop()
```

`on_level` runs at most once a frame with the loudest peak since the last
one. `delay` holds what the monitor measured back before handing it on:
milliseconds, or `"device"` for as long as the device takes to play what it
is given -- a Bluetooth headset's quarter of a second -- so a picture of the
music lands when the music is heard, and follows the default output as it
changes. With `beat = true` the monitor also listens for beats (then
`on_level` may be left out): `on_beat(strength)` runs for every beat, as
soon as the loop wakes for it, `strength` being 0 to 1 against the beats
of the last few seconds; `on_tempo(bpm, confidence)` runs when the tempo
estimate moves, and `meter.bpm` reads the latest. `on_beat` and
`on_tempo` without `beat = true` are an error; without it the audio thread
does exactly what it did before.

Beats are onsets: the spectrum of every 10 ms or so is compared with the
last, and a rise across it that is a local peak and clears a threshold
following the last half second (its mean, plus twice its spread, and at
least half again the mean) is a beat — a kick, a snare, a strummed chord;
steady sound, a drone or noise, makes none. The tempo is where the same
rises repeat over the last six seconds, 60 to 200 BPM: it takes two or
three seconds to appear, drifts to follow a slow change, and jumps only
after a new tempo has been heard for about a second and a half. The
confidence says how regular the beats are at that tempo, 0 to 1 — a click
track is near 1, speech near 0. It costs a fraction of a percent of one
core. An octave is ambiguous by nature: music with a strong half-time feel
may read at half the tempo a dancer would clap.

A `channel` (`morf.channel`, see UI.md) takes every reading's bands
instead, written in Rust as they come -- through the filter
`spectrum = { bars = 56, ... }` describes (the options of `morf.audio.spectrum_filter`), when
there is one -- so a spectrum drawn from the channel runs no Lua per frame;
`on_level` may then be left out:

```lua
local bars = morf.channel { size = 56, mode = "frame" }
morf.audio.monitor { rate_hz = 60, bands = 48, channel = bars, spectrum = { bars = 56 } }
ui.Path { series = bars.id, plot = { kind = "bars", gap = 2 } }
```

`morf.audio.spectrum_resample(bands, count)` maps numeric bands to 1–512 bars.
`morf.audio.spectrum_filter(options)` returns `step(bands, dt)` and `gain()`.
It performs noise filtering, automatic sensitivity, smoothing, gravity and
neighbour spread without depending on an audio service or distribution.
Its options are `bars`, `rate_hz`, `noise`, `smoothing`, `gravity`, `spread`,
`attack`, `release` and `sensitivity`.

## A program on a terminal: `ui.Terminal`

A program that wants a terminal rather than pipes — anything that draws a
screen, asks for its size, or reads keys one at a time — runs in a
`ui.Terminal` node instead: a pseudo-terminal, watched by the same kind of
reactor, with an emulator drawing its screen. It is described with the
other nodes, in [UI.md](UI.md#terminal).

## Idle: `morf.idle`

```lua
local sub = morf.idle.subscribe(300000, function(idle) end)   -- after 5 minutes without input
morf.idle.subscribe(60000, fn, true)   -- input only: counts even while something keeps the session awake
sub:cancel()
morf.idle.inhibit(true)                -- keep the session awake (a film, a presentation)
```

`subscribe` calls back with `true` when the session has been idle that
long and `false` when input comes back. `inhibit` holds an idle inhibitor
on the shell's surface; whether the compositor has one to hold is
`morf.capabilities.idle_inhibit`, so a "keep awake" switch can tell "off"
from "cannot here".

## Colours from the desk's colour tool: `morf.terminal`

Colour tools (pywal, wallust, lule) re-theme every open terminal by
writing escape sequences to each `/dev/pts/*`: OSC 4 for the palette,
OSC 10/11/12 for foreground, background and cursor. `morf.terminal.listen`
opens a terminal of the shell's own that is one of those, so the tool's
loop writes to it too and the shell hears the new colours as they are set.

```lua
local tty = morf.terminal.listen(function(palette, changed)
  -- palette.colors[1..256] (colour 0 is [1]), palette.background,
  -- palette.foreground, palette.cursor: morf.color values, nil until set.
  -- changed: what this burst set (0..255, "background", ...).
end)
tty.path    -- "/dev/pts/7"
tty:stop()
morf.terminal.parse(text)   -- the same palette from a file of sequences (pywal's)
```

The palette gathers everything heard, so each call has the whole of it.
A runtime keeps at most 8 listeners.

## Image processing

`morf.image.compose { width=..., height=..., background="#000000", output=path,
ops={...}, on_done=... }` starts with native RGBA pixels rather than an input
file. It shares `process`'s operations, formats, limits, worker queue and callback
contract. Background defaults to opaque black; alpha is supported.

`morf.image.process { source=path_or_inline_svg, output=path, ops={...},
on_done=function(ok, result) ... end }` queues an edit on image workers.
It returns true when queued, or nil/error when the queue is full; malformed
arguments raise. PNG, JPEG and WebP are output formats. Operations run in
order, up to 256 per request. Alongside crop/resize/rotate/flip/blur/grayscale:

```lua
ops = {
  {"overlay", svg_or_image, 0, 0}, -- alpha composite; offsets default to zero
  {"annotations", marks, offset_x, offset_y}, -- typed vectors; offsets default to zero
  {"blur_region", x, y, width, height, 24},
  {"pixelate", x, y, width, height, 14},
  {"zoom_region", x, y, width, height, 2},
  {"crop", x, y, width, height},
}
```

Regions clamp to the image and leave pixels outside unchanged. Blur strength
is greater than zero and at most 100; pixel size is an integer from 1 to 256;
zoom factor is 1 to 10. SVG text uses a shared, lazily discovered system font
database. Re-encoding drops source metadata. Decoded preview caches are bounded
by both image count and memory; textures currently being drawn remain usable.

For repeated edits of an immutable source, `morf.image.preview(source)` returns
a native session with `render(ops, on_done)` and `close()`. Rendering uses the
same worker pool and callback shape as `process`, but `result.path` is a
`memory:` image source for `ui.Image`. The source is decoded once; each delivered
frame replaces the previous one without a PNG encode, file write or UI decode.
Close releases the source and displayed frame immediately, and late results
cannot publish images. Runtime teardown releases the session automatically.
There may be four open sessions per runtime, with a 128 MiB limit per source or
frame and a shared 256 MiB budget for retained preview pixels across the process.
Temporary worker buffers and GPU textures have their own lifetimes and budgets.

An annotation has `type`, `points={{x=..., y=...}, ...}`, `color="#RRGGBB"`,
`width=1..128`, and optional `filled`, `text`, `font` and `number`. Vector tools
are rect, ellipse, line, arrow, pen, marker, text, step and zoom's outline;
regional effects remain separate operations so their compositing order stays
explicit. At most 129 marks per request and 4096 points per mark are accepted.
Geometric tools rasterize bounded tiles directly in Rust; text alone needs font
shaping through SVG. `morf.image.annotation_path(mark)` returns `stroke` and
`fill` path data for native `ui.Path` nodes, letting live drags use the same
geometry as exports without constructing or parsing SVG documents in Lua.

`morf.image.annotation_bounds(mark)` returns `{x,y,w,h}`.
`annotation_hit(mark, x, y, tolerance)` tests a mark; `annotation_pick(marks,
x, y, tolerance)` returns the last hit's 1-based index or nil. Tolerance defaults
to 6 pixels. These native queries also accept blur and pixelate rectangles for
editing; rendering their effects uses the regional operations above.

## Which engine a shell needs: `morf.lua`

A shell says which morf it is written for in `morf.lua`, beside its
configuration or one folder up (at the root of a shell whose `shell/`,
`lock/` and `greet/` each have a folder):

```lua
return {
  name = "eva",
  version = "0.1.0",
  morf = ">=0.3.0",   -- the engines it runs on
  tested = "0.3",     -- the release line it was last tested on
}
```

It is read as data, in an empty environment, before any of the shell or its
plugins runs, so an engine too old for the shell still says why: `morf`,
`morf check` and `morf test` refuse it with `eva 0.1.0 needs morf >=0.4.0;
this is morf 0.3.0`, and `morf check` exits non-zero. An engine past the
`tested` line runs the shell and logs a warning instead. Every field is
optional; a shell without the file runs as it is.

A requirement is comparators joined by commas: `>=0.3`, `>=0.3, <0.5`,
`=0.3` (any 0.3). A version on its own is a minimum; a missing part counts
as zero. `morf.satisfies(">=0.4")` asks the same of the running engine from
Lua, for a theme or a plugin that needs a newer one than the shell around
it; `morf.version` is the engine's version. `morf.module_roots()` is the
folders `require` looks in, in order: lib.kit.skin_package finds skin
packages there. A Rust program that embeds morf hands its own module
folders (`App::lua_dir`), the embedded library and their font folders to
the engine directly, never through the environment. `morf.appearance` is
what that program fixed of the look, `skin` and `variant` (`App::skin`,
`App::variant`, and `Shell`'s), and is empty otherwise;
`lib.kit.appearance` takes it as this process's override.

## Imported modules: declare, approve, hold

Everything on this page runs with the user's privileges, and a
configuration is trusted code: opening it is the user's decision, like
running a script. Code it pulls from elsewhere is not. A module is

- **config-local** when `require` finds it in the configuration's own
  folder tree: the folder the configuration really is in, a symlink its
  author keeps inside it included, with the most specific root winning --
  a configuration at `~/shell.lua` does not own `~/.local/share/morf/site`;
- **first-party** when it is the library installed with the running
  `morf` (`../share/morf/library` beside the binary, or a checkout's
  `library/`), or a byte-identical copy of one of its files;
- **imported** otherwise: the site folder, `MORF_RUNTIME_PATH` roots, a
  plugin script outside the configuration (`plugin/` and `after/plugin/`
  under a runtime root), an edited copy of a library file -- and the
  library's own `lib/integrations`, the code morf ships that talks to
  third-party programs and services.

### Manifests

An imported module says what it will touch in a manifest beside its entry
point: `name.permissions.lua` beside a single-file module or plugin
`name.lua`, `permissions.lua` inside a directory module (`name/init.lua`).
Siblings in one folder each have their own. The file returns a table of
groups:

```lua
-- weather.permissions.lua
return {
  http = { "api.open-meteo.com", "wttr.in" },
  fs = { "$XDG_CACHE_HOME/morf" },
  run = false,
}
```

A group is `true` (anything in it), a list of names (programs, hosts, bus
names, paths, services; one name may be a plain string), or `false` /
absent (nothing). The gated groups are `run` (also spelled `process`),
`fs`, `dbus`, `http`, `socket`, `pam` and `greetd`; `services`, `system`,
`desktop`, `media` and `io` are declared for the reader. A manifest is
read as data, once per load: it runs in an empty environment -- no
`morf`, no `require`, no globals -- with a small instruction budget, so
reading one can only ever produce a value. One that does not return such a
table is reported, and its module loads as undeclared.

The names a `services` list may hold are the ones `morf.service` binds,
read from the same catalog (`lib/services/catalog.lua`) the service
registry binds from: `morf check` and `morf approve` say what each one
holds, and a name the catalog does not have is an error in `morf check`,
worded as the registry refuses it.

A grant of `run = true`, or a `run` list naming a program that runs
whatever it is handed -- a shell (`sh`, `bash`, `zsh`, ...), an
interpreter (`python3`, `node`, `lua`, `perl`, ...) or a launcher that
execs its arguments (`env`, `xargs`, `sudo`, `systemd-run`, a terminal,
...) -- is shown everywhere as "runs anything it is told: this asks for
everything."

### The gate

While an unapproved imported module's top level runs, every gated API
called -- by it, by a function or module it calls, a chunk it `load`s, a
coroutine it resumes, a metamethod it triggers, a configuration module it
`require`s first -- returns `nil, "permission: ..."` naming the module and
the group, and logs that line once at `warn`. The shell keeps running. A
directory module may still write inside its own folder; a single-file
module or plugin has none. The gated APIs are `morf.process.run`, `morf.process.spawn`,
`morf.process.kill`, `morf.process.open`, `morf.process.view` (and a view's `start`,
`write`, `kill`, `signal`), `morf.process.detach`,
`ui.Terminal`, a desktop entry's `launch`/`launch_action`, `morf.socket.connect`,
`morf.socket.request`, `morf.socket.open`, `morf.socket.server` (and a
socket's `send`, `set_connected`, a server's `accept`, `set_active`),
`morf.broadcast`, `morf.http.request`/`get`/`post`, all of `morf.dbus`
(proxies and their methods, `call_async`, `serve` and a service's
methods, the name queries), `morf.status_notifier.subscribe`,
`morf.pam.*`, `morf.greetd.*`, the writing half of `morf.fs` (`write`,
`mkdir`, `remove`, `rename`, `copy`, `symlink`), a `morf.fs.file`
handle's `write`, a `morf.fs.view`'s `set_text`/`set_data`,
`morf.image.process`/`compose` and
`morf.screencopy.save`.

The gate holds a module only while its top level runs. What it leaves
behind -- a timer, a handler, a binding, a closure, a native it hands out
-- runs afterwards as freely as the configuration's own code: the engine
cannot tell, when such a call is made, who arranged it. Approve a module
only when you would run its code yourself.

### Approving: `morf approve`

```sh
morf approve [--yes] <shell.lua>
morf approve [--yes] -c <name>
```

reads the configuration with every gated API refused and no bus or display
reachable, so nothing it asks about has run privileged first. It lists
each imported module and plugin -- those that loaded, and those its
sources `require` by a literal name, marked "found in a source" -- in
plain words, asks about each one not already approved (`y` approves), and
writes the answers to `permissions-approvals.json` in the shell's state
folder (`$XDG_STATE_HOME/morf/<shell>/`, keyed by the configuration's
canonical folder, so every spelling of its path shares one). An approval is
pinned to an FNV-1a fingerprint of the module's files -- a directory
module's whole folder, a single file and its manifest -- and its
declaration: any edit to either lapses it, and the next `morf approve`
asks again. A module required under a computed name is found only when it
runs. `--yes` approves everything without asking, for scripts that have
decided already. The exit status is 0 when every imported module stands
approved, 1 when one was not, and 2 when the configuration could not be
read or stopped loading before it named any imported module. A
configuration that stops part way -- something it expected from a refused
call was not there -- is walked as far as it got, and says so.

`morf check` prints the same words for each imported module it loaded,
with where it stands; it holds every imported module, approved or not, and
reaches no bus unless given `--private-bus`. `--strict` fails an imported
integration that ships no manifest, and an unreadable manifest is always an
error. `morf test` keeps approvals in its scratch state, where
`test.approve(name)` adds one.
