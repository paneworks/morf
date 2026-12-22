# Writing UI in morf

How a configuration puts things on screen: the node kinds, how they are
sized and placed, how state reaches them, and what makes a frame. Every
section has a snippet you can paste into a config and run.

Four questions have four separate answers, and every feature here
belongs to exactly one of them:

- **Where does a node go?** Layout. Decided by the node's *parent*, and by
  only one kind of parent at a time.
- **Where does a property's value come from?** State. Decided per property:
  a literal, a binding, or a state block.
- **How is a piece of UI organised?** Structure: a function returning a
  node, a component with a model, a list with a delegate.
- **What does a node look like?** Appearance. Numbers and colours on the
  node itself, every one of which animates by existing.

Layout kinds compete with each other for one node's placement. Value
sources compete with each other for one property. Everything else nests.

A configuration can be checked, drawn and tested without a compositor --
`morf check`, `morf render`, `morf test` -- as [TESTING.md](TESTING.md)
describes; give a node an `id` to find it from a test. Every `morf.<namespace>`
and its members are listed in [IO.md](IO.md#the-api-by-namespace).

## 1. Nodes

`local ui = require("morf.ui")`. A node is a table constructor: named keys
are properties, the array part is the children.

```lua
ui.Rect {
  width = 200, height = 40, radius = 8, color = "#1b2128",
  ui.Text { x = 12, y = 10, text = "hello", color = "#ffffff" },
}
```

| group | kinds |
|---|---|
| containers | `Item`, `Inset`, `Flickable`, `Loader`, `Layout` |
| painting | `Rect`, `ClipRect`, `Text`, `Image`, `Icon`, `Path`, `Sdf`, `SdfShape` |
| input | `MouseArea`, `TextInput` and `Terminal` (the kinds the pointer can hit), `DropArea` (the only kind a drag can) |
| positioners | `Row`, `Column`, `Grid` with `columns` |
| layouts | `Flex`, `Grid` with tracks |
| lists | `Repeater`, `ListView`, `GridView`, `each` |
| other | `Timer`; `reparent`, `spring`, `smoothed` |

Every property of every kind is in one schema
(`crates/morf-scene/src/schema.rs`); an unknown name is an error at
construction, with the kind and the name in it.

A node without a parent is a root, and a surface draws its roots. A child
of a node is drawn inside it, after it. Paint order among siblings is tree
order, then `z`: a higher `z` paints over, and is hit before, its siblings
whatever its place in the tree.

## 2. Sizes

A node's requested size is, in order: its own `width`/`height` when
positive; `layout.width`/`layout.height`; its
`implicit_width`/`implicit_height` when positive; else its measured
implicit size. Then it is clamped by `layout.minimum_*` and `maximum_*`.

Implicit sizes: text is shaped (at its own width when it has one, else
unconstrained, then again at the width its parent gave it if it wraps or
elides); an image is its pixel size, overridable by `source_width` and
`source_height`; a positioner is the sum or max of its children; anything
else is the bounding box of its children's `x + width` and `y + height`.

`width = 0` and no width are the same thing. A node cannot ask to be zero
wide; it can be `visible = false`.

What the frame actually gave a node is readable as `node.layout_x`,
`layout_y`, `layout_width`, `layout_height`. A binding that reads one is
re-run when a frame changes it: one that reads the size, when the node is
resized; one that reads the position, when it moves. (A label inside a
panel that slides or grows moves on every frame and keeps its size; a
binding on its size stays still.)

```lua
local box = ui.Item { anchors = { fill = true } }
ui.Rect { height = 10, width = function() return (box.layout_width or 0) / 2 end }
```

Text: `wrap`, `elide = "left" | "middle" | "right"` for a single line,
`max_lines` for wrapped text (it keeps that many lines and elides the
last), `horizontal_alignment`, `vertical_alignment`. `max_lines` without
`wrap`, or `elide` with it, is an error rather than nothing.

## 3. Placement

Each container kind owns the placement of its direct children, and reads
particular keys on them. The wrong kind's keys are errors.

| parent kind | what places the child | child-side keys |
|---|---|---|
| `Item`, `Rect`, any plain node | the child's own `x`, `y`, `anchors` | `anchors` |
| `Row`, `Column`, `Grid` (fixed `columns`) | packing order, `gap`, `align`, `justify` | `layout.align_self` |
| `Flex`, `Grid` with `template_columns/rows` | flexbox, grid tracks | `layout.grow`, `shrink`, `basis`, `align_self`, `margin`, `width`, `height`, `minimum_*`, `maximum_*`, `column`, `row`, `column_span`, `row_span` |
| `Inset` | margins around its one child | — |
| `Layout { measure, place }` | your two functions | whatever they read |

### Anchors

Relative to the parent only: `fill`, `center_in`, `left`, `right`, `top`,
`bottom` as booleans, `margins` and `left_margin` etc. as numbers.
`left` and `right` together stretch the width; likewise `top`/`bottom`.

```lua
ui.Rect { anchors = { left = true, right = true, top = true, margins = 8 }, height = 30 }
```

Anchors inside a positioner on the axis it packs, or anywhere inside a
`Flex` or a track `Grid`, are errors: one kind places a node.

### One vocabulary

Every container that packs children reads the same three words. `gap` is
the space between children. `align` places them across the packed axis:
`start`, `center`, `end`, `stretch`. `justify` distributes leftover room
along it: `start`, `center`, `end`, `space_between`, `space_around`,
`space_evenly`. A child overrides `align` with `layout = { align_self =
"end" }`, and asks for leftover room with `layout = { grow = 1 }`.

### Positioners

`Row` and `Column` pack children at their own sizes: `gap` between,
`align` across, `justify` along. They never resize a child (`align =
"stretch"` is the one exception). `Grid` with a numeric `columns` fills
row-major; tracks are as wide as their widest cell. A child with `visible
= false` takes no room, no gap and no grid cell, as in a `Flex`: hide a
card and the ones after it close up, and the container shrinks to what it
shows. To keep a hidden child's place, fade it with `opacity = 0` instead.

```lua
ui.Row {
  gap = 10, align = "center", justify = "space_between",
  ui.Text { text = "Password:", width = 90 },
  ui.Rect { width = 300, height = 30, radius = 6 },
}
```

Reach for `Flex` the moment a child should take leftover space.

### Flex and track grids

`ui.Flex` is flexbox: `direction = "row" | "column" | "row_reverse" |
"column_reverse"`, `wrap`, `gap`, `padding`, `align` (across the
direction: `start`, `center`, `end`, `stretch`, `baseline`), `justify`
(along it: those plus `space_between`, `space_around`, `space_evenly`),
`align_content` for wrapped lines.

```lua
ui.Flex {
  direction = "row", gap = 8, align = "center", justify = "space_between",
  anchors = { fill = true },
  ui.Text { text = function() return morf.time.clock:get() end },
  ui.Rect { layout = { grow = 1, minimum_width = 0 }, height = 4, color = "#333" },
  ui.Image { source = "battery.svg", width = 16, height = 16 },
}
```

`ui.Grid` with `template_columns` or `template_rows` is a CSS grid. A
track is `"1fr"`, `"auto"`, a number, `"min_content"`, `"max_content"`,
`{ min = 40, max = "1fr" }`, or `"repeat(3, 1fr)"`. Children place
themselves with `layout = { column = 2, row = 1, column_span = 2 }`;
without placement they flow in order. `gap`, or `column_gap` and
`row_gap`, are the gaps. Sizes in the child's `layout` may be a number, a percent string
or `"auto"`.

```lua
ui.Grid {
  template_columns = { "repeat(3, 1fr)" }, gap = 20,
  cell(), cell(), cell(), cell(), cell(),
}
```

A layout stretches children across its axis by default, as CSS does; a
positioner does not. A flex item never shrinks below its content unless
it says `layout = { minimum_width = 0 }`, also as CSS does.

Everything under a `Flex` or track `Grid` that is itself one is laid out
in the same pass; anything else is a leaf, sized by the rules above, whose
own children then follow the ordinary rules. A card in a grid cell still
anchors its label.


### Your own container

`ui.Layout` takes two functions. `measure(available, children)` returns
width and height; `place(bounds, children)` returns one `{ x, y, width,
height }` per child (width and height optional). `available` and `bounds`
are `{ width, height }` (`available` may be `math.huge`), `children` a
list of measured `{ width, height }` in tree order. A child is measured
once, before either is asked. The functions get numbers and return
numbers. A node read from inside one gives what it holds, its `layout_*`
as the last frame left them; writing to a node from inside one is
refused. What they read is followed, as a binding's reads are: when one
of those properties changes -- a write from Lua, `contains_pointer` as
the pointer comes and goes, a `layout_*` a frame moved -- the container
is measured and placed again on the next frame. Only what the last run of
each function read counts.

```lua
ui.Layout {
  anchors = { fill = true },
  measure = function(available, children)
    local w, h = 0, 0
    for _, c in ipairs(children) do w, h = w + c.width, math.max(h, c.height) end
    return available.width < math.huge and available.width or w, h
  end,
  place = function(bounds, children)
    local out = {}
    for i, c in ipairs(children) do
      local x = i == 1 and 0 or i == #children and bounds.width - c.width
        or (bounds.width - c.width) / 2
      out[i] = { x = x, y = (bounds.height - c.height) / 2 }
    end
    return out
  end,
  left, middle, right,
}
```

`examples/demos/desktop/tray.lua` builds exactly that bar.

## 4. Lists

`morf.list_model(rows)` holds rows with stable identity. `model:replace(rows,
"id")` matches by that field, so rows that stayed keep their nodes; without
a key it matches by value. `insert`, `remove`, `move`, `set`, `get`, `len`
as expected; `#model` and `model[i]` (so `ipairs(model)`) read like `len`
and `get`.

A binding that reads a model -- `len`, `get`, `index_of`, `#`, an index --
depends on it, and runs again when any change lands on it:

```lua
local items = morf.list_model({})
ui.Text { text = function() return items:len() .. " items" end }
```

`ui.Repeater { model, delegate }` builds one node per row and follows the
model: rows that go are destroyed, rows that come are built, rows that
move are moved, and the children's order is the model's. A delegate may
return a second value, an updater `function(row, index)`, in which case a
changed row is patched in place rather than rebuilt: a caption changes, a
thumbnail stays. `as = "row" | "column" | "grid" | "flex"` lays the delegates
out as that container, with its properties.

```lua
local windows = morf.list_model({})
ui.Repeater {
  as = "grid", columns = 3, gap = 20,
  model = windows,
  delegate = function(window)
    local caption = ui.Text { text = window.title }
    return ui.Item { width = 320, height = 200, caption },
      function(next) caption.text = next.title end
  end,
}
-- later
windows:replace(rows, "identifier")
```

The compositor's own windows come ready-made: `morf.toplevels.model` is a
list model keyed by `identifier` that the engine keeps current, so a dock
is a Repeater over it with no timer. `morf.toplevels.list()`, `.get(id)`
and `.revision()` are tracked reads (a binding that calls one re-runs when
a window opens, closes, or changes title, app id or state), and
`morf.toplevels.on_changed(function(change) end)` hears
`{ opened, closed, changed }` identifier lists. `morf.windows` is still
the plain snapshot table.

A row is `{ identifier, title, app_id, activated, maximized, minimized,
fullscreen, controllable, outputs, output, parent }`. The state flags,
`outputs` (the names of the screens the window is on, as `morf.screens`
names them, in the order it entered them), `output` (the first of them)
and `parent` (the identifier of the window a dialog belongs to) come from
`wlr-foreign-toplevel-management`; on a compositor without it they are
false, empty and absent, and `controllable` is false. A window moving to
another screen is a change like a retitle, so a dock per screen is a
filter:

```lua
local here = morf.screens[1] and morf.screens[1].name   -- the screen this instance drives
ui.Text { text = function()
  local n = 0
  for _, w in ipairs(morf.toplevels.list()) do if w.output == here then n = n + 1 end end
  return n .. " windows here"
end }
```

The outputs are `morf.screens`, index 1 the one this instance drives, a
table kept current in place. `morf.window.screens_revision()` is its tracked
read: a binding or an effect that calls it runs again when an output is
plugged or unplugged, moves, resizes, rescales or rotates -- and not when
the compositor merely repeats the same list -- so nothing has to compare
lists on a timer:

```lua
morf.effect("follow screens", function()
  morf.window.screens_revision()
  rebuild_for(#morf.screens)
end)
```

With no output at all -- every screen switched off, the dock unplugged, a
compositor that removes an output on DPMS -- there is nothing to draw on,
and by default nothing runs until an output comes back. A configuration
that has work to do then says so:

```lua
morf.surface.outputless = true
if #morf.screens == 0 then
  -- Only what makes sense with no screen: a timer, an IPC verb, a D-Bus
  -- service, a process -- here, lighting a screen again.
  morf.ipc["screen.on"] = function() morf.process.spawn { command = { "wlr-randr", "--output", "DP-1", "--on" } } end
  return
end
-- ... the shell as usual ...
```

While the compositor offers no output, the shell runs the file once more, in
one runtime of its own: `morf.screens` is empty, `morf.capabilities.outputless`
is `true`, and every surface, window and layer it declares stays unmapped
(no root is needed). Timers, `morf ipc`, D-Bus, file watches, processes, the
idle notifications, clipboard and output power all work, and
`morf.window.screens_revision()` moves as ever. When an output appears that
runtime is stopped and the per-output ones start from scratch, as on any
hotplug; values kept with `morf.reloadable(name, default)` go across in
both directions (a counter bumped with every screen off is where it was
when the screens come back), and anything longer-lived belongs in a file.
A shell started with every screen already off runs the file with no output
once to hear whether it asks for this; one that does not is stopped at once
and the shell waits for an output, as before. `morf check --screens 0` and
`test.load(path, { screens = 0 })` load a configuration this way.

Some duties belong to the shell, not to a screen: a bus name only one
connection can own (a notification server, a tray watcher), a history only
one writer should keep. Exactly one of the runtimes is the primary one, and
`morf.window.primary()` says whether it is this one -- a tracked read, so a
binding or an effect runs again when the duty moves -- and
`morf.window.on_primary(function(is_primary) end)` hears each change (not the
value it starts with, which `morf.window.primary()` already gives from the first
line):

```lua
local server
local function follow(primary)
  if primary and not server then server = start_notification_server() end
  if not primary and server then server.close() server = nil end
end
follow(morf.window.primary())
morf.window.on_primary(follow)
```

Which one, and when it moves:

- the output the compositor announced first is primary (the lowest
  `wl_output` global); with no output, the outputless runtime; a runtime
  alone in its process (`morf test`, `morf check`) always is;
- it stays primary while other outputs are plugged, unplugged, moved or
  rescaled, and across a reload -- the new runtime starts as primary;
- only when its own runtime ends -- its output unplugged or switched off,
  every output gone -- does the duty move, to the first-announced output
  still lit (or to the outputless runtime, or to the first output that
  comes back);
- a runtime gives back every bus name `morf.dbus.serve` took when it ends,
  and the next primary is told only after that: the name it asks for is
  free, `"owned"` rather than `"taken"`. A reload gives the old runtime's
  names back before the new file runs, so it finds them free too (a file
  that fails to load leaves the shell without them until the next reload).

A reload that fails -- a syntax error, an error while the new file runs --
keeps the configuration that was running, and the failure is always shown.
`morf.on_reload(function(ok, err) end)` hears it, and every reload that
worked with `ok` true. When no
handler takes it -- returns true without raising an error -- the engine shows a
band across the top of the shell's own surface instead: the file, the line
when the error names one, and the error, wrapped to the surface's width
and capped in height. The band is the engine's, outside the
configuration's tree and layout, so no root, view or clip can move or
remove it. It goes on the next reload that works, on any press on that
surface (a press on the band itself goes no further), or when a handler
registered later is given the error. `test.reload` in a spec reloads the
same way ([TESTING.md](TESTING.md)).

`morf.reload()` reloads every output's runtime, `morf.reload(true)` makes
their surfaces again as well, and `morf.reload { output = true }` (with
`hard` if wanted) reloads only the runtime of the output that asked: what
a screen turned between portrait and landscape needs, leaving the other
screens as they are. When an output turns, its shell's own surface holds
the frame it showed last, still where it stood on the panel, until the
configuration has laid itself out the new way up -- a reload it asked for
as the screens changed, or at once -- and then turns that frame upright
and fades it into the new one. `morf.window.snapshot(name)` holds the
configuration's own surface's frame the same way, as the image
`gpu:<name>` taken before the next paint, and `win:snapshot(name)` a
window's; each returns whether it was asked, and `false` after the name
lets the picture go. Without a GPU there is no picture, and an image of
it never turns `ready`.

Work the primary does for every screen hands its answer over with
`morf.shared(name, initial)`: a signal like `morf.signal`'s (`get`, `set`,
read by bindings), whose writes reach the signal of the same name in every
other runtime of the process on their next turn, waking them for it. A
runtime that asks for the name after a write -- a screen plugged in later,
the copy after a reload -- starts from that write rather than `initial`.
Values are what a signal holds: nil, booleans, numbers, strings, colours
and tables of them; a function cannot cross. Three screens then cost one
sample, not three:

```lua
local load = morf.shared("cpu.load", 0)
if morf.window.primary() then
  morf.time.timer(2000, function() load:set(read_load()) end, true)
end
ui.Text { text = function() return ("%d%%"):format(load:get()) end }
```

`lib.util.poll` sources take `shared = true` for this (`lib.services.sysinfo` uses it):
the primary samples, the others read its samples, and a read on any screen
keeps the primary sampling.

`ui.ListView` and `ui.GridView` virtualise long lists; scroll them with
`morf.sync_view(node, offset)`. `ui.each(list, delegate, options)` is a
Repeater over a `morf.state` list (below).

## 5. State

### Bindings

Any property given a function is a binding. It runs once at construction
and again whenever something it read changes: a signal, a `morf.state`
field, another node's property (`other.width`, or `other.width_target`
for the animation's destination), `layout_*`, `morf.time.clock`. It returns a
value: a number, a string, a colour, or a table for the properties that
take one (a gradient, a decoration). It never runs per frame.

A function assigned to a property later is a binding too, made then:
`node.opacity = function() return shown:get() and 1 or 0 end` runs at
once and follows what it reads, and takes the place of any binding the
property had. A plain value written over a bound property is what it
shows until the binding next runs.

The time comes in three grains: `morf.time.clock` ("HH:MM:SS"),
`morf.time.minute_clock` ("HH:MM") and `morf.time.hour_clock` ("HH"). Read the
coarsest one that shows what you need: the shell wakes every second only
while some binding reads `morf.time.clock`, every minute while one reads the
minute clock, and not at all for the time when nothing does.
`lib.util.clock.format(pattern)` reads the grain its pattern shows --
`clock.format("%H:%M")` is a minute binding, `clock.format("%A")` an
hour one.

A binding or `morf.effect` may itself build nodes with bindings (or make
another effect): those are registered when the running flush ends and get
their first run straight after, before the caller sees the result.

`morf.effect(name, fn, options)` is a binding with no property: it runs
for what it does, and again whenever what it read changes. It returns a
handle; `handle:dispose()` takes it out of the graph for good, and
`handle:alive()` says whether it still is. `options.owner = node` ties it
to a node: removing the node disposes it, so an effect made while building
a panel goes with the panel. If its first run fails, `morf.effect` returns
`false, message, handle`.

```lua
local panel = ui.Item {}
morf.effect("panel.follow", function() panel.visible = open:get() end, { owner = panel })
```

What an effect reads between `morf.untrack_begin()` and
`morf.untrack_end()` is not kept as its dependencies: a change to it does
not run the effect again. The two pair up and may nest; `untrack_end`
returns false when no span was open. Outside an effect they do nothing.

```lua
local count, theme = morf.signal("rows.count", 3), morf.signal("rows.theme", "light")
local made = {}
morf.effect("rows.rebuild", function()
  local n = count:get()                                  -- followed
  morf.untrack_begin()
  made[#made + 1] = n .. " rows, " .. theme:get()        -- not followed
  morf.untrack_end()
end)
```

`morf.computed(name, fn, options)` (or `morf.computed(fn, options)`, named
for you) is a read-only signal holding what `fn` returns, run again
whenever what it read changes; `options.owner = node` ties it to a node as
an effect's does. `morf.batch(fn)` runs `fn` and holds back the bindings
and effects its writes wake until it returns, so each runs once; it
returns what `fn` returns, and a batch inside another waits for the
outermost.

```lua
local first, last = morf.signal("person.first", "Ada"), morf.signal("person.last", "Lovelace")
local full = morf.computed("person.full", function() return first:get() .. " " .. last:get() end)
morf.batch(function() first:set("Grace") last:set("Hopper") end)   -- full follows once
```

### Signals and state tables

`morf.signal(name, value)` holds one value with `get`/`set`: a scalar, a
colour, or a JSON-like table (string keys or a dense array, of those, at
most 16 deep). A table is copied in on `set` and out on `get`, so changing
what `get` returned changes nothing until it is `set`, and an equal table
is no change: nothing re-runs. Over `morf ipc` a table is its JSON text.

```lua
local player = morf.signal("player", { title = "", artists = {} })
player:set({ title = "Song", artists = { "A" } })
ui.Text { text = function() return player:get().title end }
```

Signals and state tables may be made anywhere, a binding included: a
module that holds state can be `require`d for the first time from inside
one, and its signals join the flush that is running.

`morf.state(table)` keeps a shape: each named field is a signal read and
written through the proxy, a nested table is nested, an array is a list
model. Fields are fixed at creation; an unknown name is an error.
`morf.state(table, { reloadable = "name" })` keeps the scalar fields
across a configuration reload under that name, like `morf.reloadable`.

```lua
local model = morf.state { screen = "list", typed = 0, user = { name = "" }, rows = {} }
ui.Text { text = function() return model.user.name end }
model.screen = "prompt"          -- one field
model.rows = { { id = "a" } }    -- a list, replaced whole (by value)
model.rows:replace(rows, "id")   -- or by key
```

### One flush per handler

Every handler the host runs -- a click, a key, a timer, an IPC verb, a
D-Bus call, a capture -- is one flush: write as many signals, fields and
node properties as you like, and the bindings that depend on them run
once, when the handler returns. A bare `node.text = "x"` in a handler
reaches its readers before the next frame. Top-level configuration code
flushes on each write, as it always did.

### System services

`morf.service(name, options)` binds a system service by its capability name
-- `power` (batteries, power profiles) or `media` (players) -- and returns
reactive state: a binding reading `binding.state` follows the service, and
`owner = node` closes the binding when the node goes. What each service
holds, and how a service is described, is in [IO.md](IO.md), *System
services*.

```lua
local ui = require("morf.ui")
morf.surface.namespace = "docs-services"
morf.surface.width = 320
morf.surface.height = 32

local bar = ui.Rect { width = 320, height = 32, color = "#1b2128" }
-- Both close when `bar` is destroyed.
local power = assert(morf.service("power", { owner = bar }))
local media = assert(morf.service("media", { owner = bar }))

ui.reparent(ui.Text {
  x = 10, y = 8, color = "#ffffff",
  text = function()
    local battery = "no battery"
    if power.state.available then
      battery = ("%d%%"):format(power.state.display.percentage)
    end
    local title = media.state.active.title
    if title == "" then return battery end
    return battery .. "  " .. title
  end,
}, bar)
```

### Components

`examples/demos/desktop/polkit.lua` gives Elm's shape on these pieces: `init(args)`
returns the model's table, `view(model, send)` runs once and returns a
tree of bindings on the model, and `update(model, msg, send)` is the one
place the model changes. `send(msg)` returns a handler; `send_with(fn)`
builds the message from the handler's arguments; `dispatch(msg)` delivers
one from code that is not a handler. A message that is a function runs
and its return is the message.

### States

A node's `states` are named tables of `property_changes`,
`anchor_changes` and `parent_change`; `transitions` say how to animate
between them. Select a state by writing `state = "name"`, by a `state`
binding, or let states choose themselves with `when`:

```lua
ui.Rect {
  color = "#222",
  states = {
    default = { property_changes = { color = "#222" } },
    hovered = { when = function() return hover:get() end, property_changes = { color = "#333" } },
    pressed = { when = function() return down:get() end, property_changes = { color = "#444", scale = 0.97 } },
  },
  transitions = { { from = "*", to = "*", duration = 120, easing = "out_quad" } },
}
```

States with `when` are asked by `order` (lowest first, ties by name); the
first true wins; none true selects `default` if there is one, else the
node stays as it is.

### Animation

A `behavior = { property = { duration = 200, easing = "out_quad" } }`
makes writes to that property animate; `ui.spring { stiffness = 300 }`
and `ui.smoothed { velocity = 1000 }` are the other kinds. A spring takes
`mass` (1), `stiffness` (180), `epsilon` (0.001) and either `damping` (18)
or `damping_ratio` (1 is critical, `damping = ratio * 2 * sqrt(mass *
stiffness)`), and follows the closed-form path of that damped oscillator,
libadwaita's `AdwSpringAnimation` too. Behaviors are
installed after construction, so nothing animates its own creation;
`enter` (section 6) says where a first frame starts instead.
Animated *current* values do not re-run bindings; read `_target` for the
destination, or use a `morf.transform_watcher` for the moving value.
A write while the property is still moving goes on from where it is, over
the whole duration again, carrying its speed into the new path;
`retarget = "restart"` drops the speed and runs the whole easing curve
again from there, which is what Qt's `Behavior { NumberAnimation {} }`
does. On the display, an animation starts on the first frame after it was
asked for: a frame that came late -- the turn that asked also built a
panel -- is not charged to it, so its first frame is its first value
rather than a jump part of the way.
`morf.animation.fling` coasts a property. `morf.animation.ticker(fn)`
calls `fn(ms)` on every frame the motion clock runs, with the
milliseconds it moved (none while motion is off), and keeps frames coming
while it runs; its handle has `:stop()` and `:active()`.
`morf.animation.speed(factor)` sets how fast the motion clock runs for
this process -- 2 covers every behavior, spring, sequence and ticker in
half its time, 0 lands each where it goes at once -- and with no
argument gives it (1 by default). It is over the system's reduced
motion, which stops the clock whatever the speed; lib.kit.motion sets it
from the appearance (section 7, "Motion verbs").

When several states want the same property -- a panel open, peeked at,
or at rest -- `ui.claims(node, { ... })` says who owns it instead of
chaining conditionals in a binding:

```lua
local morf = require("morf")
local ui = require("morf.ui")
morf.surface.namespace = "claims"
morf.surface.width = 320
morf.surface.height = 200

local opened = morf.signal("panel.opened", false)
local panel = ui.Rect { width = 288, height = 200, color = "#20242c" }
local claims = ui.claims(panel, {
  motion = { duration = 200, easing = "out_cubic" },
  open = { when = opened, motion = ui.spring { stiffness = 260, damping = 32 },
           set = { x = 0, opacity = 1 } },
  peek = { class = "asked", set = { x = -248, opacity = 1 } },
  rest = { set = { x = -288, opacity = 0 } },
})
-- A scrim behind the panel, as dark as `open` is in charge.
local scrim = ui.Rect { width = 320, height = 200, color = "#000000",
  opacity = function() return claims.open.presence:get() * 0.4 end }
ui.Item { width = 320, height = 200, scrim, panel }

morf.ipc["toggle"] = function() opened:set(not opened:get()) end
morf.ipc["peek"] = function() claims.peek.ask() end
morf.ipc["unpeek"] = function() claims.peek.release() end
```

Each named entry claims the properties in its `set` while it is active;
for each property the active claim of the highest class wins: `state`
over `asked` over `reflex` over `posture` over `ambient`. Two active
claims of one class on one property go to the one declared first:
claims from an earlier `ui.claims` call before a later one, and inside
one call, by their names in byte order (`beta` before `zeta`). A claim
is active while its `when` holds -- a function read like a binding, a
signal, or a boolean, true by Lua's truth (`0` and `""` hold). With no
`when` a claim always holds, except an `asked` one: it holds from
`claims.peek.ask()` until `claims.peek.release()`, which only asked
claims have. `class` is `state` by default for a claim with a `when`,
`ambient` for one without.

A target is a value, a signal or a function; one that changes aims the
property again. `motion` is a behaviour table (`{ duration, easing }`,
`ui.spring { ... }`, `ui.smoothed { ... }`) for the whole set or one
claim, and a property with neither moves by its own `behavior`. When a
property's winner or its target changes, the property's animation is
aimed at the new target by the winner's motion: it goes on from where
it is with the speed it has, whether a spring takes over from a tween or
the other way round. The claims that win when `ui.claims` is called set
their properties at once, as a constructor would.

`claims.open.presence` is a read-only signal, 0 while the claim yields
and 1 while it owns every property it sets, moved by the motion moving
its first property -- along the same easing curve, or the same spring
-- so binding a shade, a radius or an outline to it paints according to
who is in charge. A claimed property is the claims' alone: writing it,
binding it, playing or flinging it, following another node with it is
refused, and claiming a property that already has a binding, a `loop`,
a follow or a `states` change is refused too, the whole `ui.claims`
call with it. While its node leaves, the properties its `exit` moves are
the exit's; taken back, they go where their claims say. `claims.open.remove()`
takes a claim out, and a node's claims go with it.

An `easing` is a name -- `linear`, `in_`, `out_` and `in_out_` each of
`quad`, `cubic`, `quart`, `quint`, `sine`, `expo`, `circ`, `elastic`,
`back` and `bounce`, and CSS's `ease`, `ease_in`, `ease_out` and
`ease_in_out` --, a spring's path from 0 to 1, `{ spring = { mass,
stiffness, damping | damping_ratio, velocity, epsilon, clamp } }`, whose
step or behaviour lasts as long as the spring takes to settle unless given
a `duration` (one that never settles, a minute), a cubic Bézier `{ x1, y1, x2, y2 }` (four numbers in order, or those named fields),
`"steps(n)"` (`"steps(n, start)"`, or `{ steps = n, jump = "start" }`), which
holds the value through `n` equal intervals and jumps between them as CSS's
`steps()` does, or a spline of several: `{ spline = { x1, y1, x2, y2, x, y, ... } }`, each
six numbers a segment's two control points and its end, from `(0, 0)` to a
last end of `(1, 1)` — Qt's `BezierSpline`. `x` is time and keeps moving
forwards; `y` is free, which is how a curve overshoots and settles in more
than one step. It is accepted wherever an easing is: behaviors, `enter`,
transitions, `morf.animation.play`, loops, `morf.easing.*`, and a theme
token holding one (`morf.theme { emphasized = { spline = { ... } } }`).

```lua
local settle = { spline = { 0.05, 0.7, 0.1, 1.04, 0.62, 1.03, 0.78, 1.01, 0.9, 1.0, 1, 1 } }
ui.Item { behavior = { translate_y = { duration = 460, easing = settle } } }
```

`morf.easing.curve(easing)` reads one: `curve:value_at(t)` is its value
`t` (0 to 1) of the way, `curve:interpolate(t, from, to)` carries two
numbers, points `{ x, y }` or boxes `{ x, y, width, height }` that far,
and `curve:duration()` is how long a spring's path takes to settle, in
milliseconds (nil for any other curve, which lasts as long as it is given):

```lua
local spring = morf.easing.curve { spring = { stiffness = 380, damping_ratio = 0.72 } }
local settled = morf.time.timer(math.ceil(spring:duration()), function() morf.log("info", "landed") end, false)
```

`stretch = { stiffness, damping, scale, max }` (or `stretch = true`) makes
any node squash and stretch with its own motion. The engine measures where
the node is drawn from frame to frame — whatever moves it: a behavior, a
spring, a parent, a layout change — and a damped spring pulls a deformation
towards one set by that velocity: `scale` longer along the motion per 1000
px/s (0.12), and narrower across it so the area stays, never more than
`max` (0.35). When the motion stops the spring overshoots and settles back
to square; `stiffness` (260) and `damping` (16) are the spring's, critical
damping being `2 * sqrt(stiffness)`. The deformation is a symmetric 2×2
matrix about the node's centre on its rendered transform, so the children
bend with it, a pointer is mapped through it, and an `SdfShape` tracking
the node (below) bends the same way. It is nothing per frame to set up and
nothing at all at rest: a spring that has settled asks for no frames, and
one hidden while it settles is square at once. `node.stretch = false`
takes it away. A jump — a node that was somewhere
else a tenth of a second ago — is not speed and does not stretch.

`transform_matrix = { a, b, c, d, tx, ty }` (or just `{ a, b, c, d }`) on
any node is an affine map applied about `transform_origin`, inside
`scale`, `rotation` and `skew` (a stylesheet's `transform` read right to
left): `x' = a·x + c·y + tx`, `y' = b·x + d·y + ty`. Children and hit
testing follow it; it animates like any list of numbers.

`morf.animation.play { ... }` runs a group: its array part is a sequence of
steps, each `{ node, property, to, from, duration, easing, delay }`, a
`{ pause = ms }`, a `{ keyframes = { { at, value, easing }, ... } }` track,
or a nested `{ sequence = { ... } }` / `{ parallel = { ... } }`. On the group
itself, `loops = n | "forever"` repeats the whole schedule, `alternate =
true` runs every other pass backwards (the last step first, each from its
target back to where it set out), and `delay` waits once before the first
pass. It returns a handle with `:stop()`, `:finish()`, `:pause()`,
`:resume()` and `:active()`; `on_finished(reason)` hears `"completed"`,
`"stopped"`, or `"canceled"` when a node it moves is removed, and may start
the next group.

```lua
morf.animation.play {
  delay = 120, loops = 3, alternate = true,
  { node = face, property = "translate_y", to = -6, duration = 400, easing = "out_quad" },
  { node = face, property = "scale_y", to = 0.9, duration = 120 },
  on_finished = function() morf.animation.play { { node = face, property = "opacity", to = 0, duration = 200 } } end,
}
```

Motion a node keeps up on its own — a bob, a spin, a pulse — is `loop`,
keyed by property like `behavior`: `from` (default: where it is), `to`,
`duration`, `easing`, `alternate`, `loops` (default forever) and `delay`.
It runs in Rust between frames and ends with the node. `loop` may be a
binding: returning another table restarts what changed, returning nil ends
the loops, and a property whose loop ends goes back to its `from` (through
its `behavior`, if it has one) — unless the loop says `hold = true`, when
it stays wherever the motion had it, and a loop started on it again (with
no `from`) goes on from there: a spinner that stops keeps its angle. A write
to a looping property takes it over, as any write takes over an animation.

```lua
ui.Item {
  loop = function()
    if not busy:get() then return nil end
    return { rotation = { to = 360, duration = 900, hold = true } }
  end,
}
```

```lua
ui.Item {
  loop = function()
    if pets.mood() == "asleep" then return nil end
    return { translate_y = { from = 0, to = -4, duration = 1400, easing = "in_out_sine", alternate = true } }
  end,
  face,
}
```

### Loader

`ui.Loader { active = ..., source = function() return node end }` builds
its item by calling `source` when `active` turns true, and destroys it when
`active` turns false. Two properties change when that work happens:

- `keep = true`: let go, the item is hidden (its `visible` set false) rather
  than destroyed, and shown again as it was the next time `active` turns
  true. Its bindings keep running while it is hidden.
- `preload = true`: while `active` is false, the item is built ahead of
  time -- one Loader per turn, only while nothing animates (or once it has
  waited 1.5 s for that) -- and held hidden. Turning `active` true shows it
  without calling `source`. Without `keep` it is still destroyed when let
  go, and the next one is built ahead the same way, so each opening gets a
  fresh item and pays nothing for it. A `source` that fails while
  preloading turns `preload` off and is left to fail where it is asked for.

A preloaded or kept item's root `visible` belongs to the Loader. It is laid
out while hidden, so its text is shaped, and the renderer makes its glyphs
while the shell is idle: the frame that shows it has nothing left to do but
draw.

### Destruction

A node is destroyed when a `Loader` lets it go, when its `Repeater` row
leaves the model, when `ui.destroy(node)` is called, or when any of its
ancestors goes the same way -- after its `exit` animation, if it declared
one (see *Leaving*, section 6). `on_destroyed = function() end` on any node
runs once then, deepest node first, so what the node's Lua made for it —
a `morf.clipboard.watch`, a service subscription, a timer outside the tree
— can be let go of. It runs as a handler once nothing else is running (never
in the middle of a flush), with a handler's fuel; its writes flush when it
returns, and an error in it is logged. A `morf.service` binding made with
`owner = node` closes the same way, after the node's `on_destroyed`. Groups, loops, bindings and handlers
that belong to a destroyed node end with it.

<!-- morf-check: skip: elided with ...; shows the on_destroyed shape only -->
```lua
local function clock_face()
  local unsubscribe = services.time.subscribe(function(t) ... end)
  return ui.Item { on_destroyed = unsubscribe, ... }
end
```

## 6. Appearance

One rule covers every property in this section: it is a number, a colour,
or a table of those, and a `behavior` on it animates it. Nothing here has
a second mechanism.

### Colour values

`morf.color(x)` reads any notation: hex, `rgb()`, `hsl()`, `hwb()`,
`lab()`, `oklch()`, a named colour, `transparent`, a `/ alpha` at the end
of any of them. Every property that takes a colour takes a string or a
value, and reads back as a value. A value has fields `r g b a h s l`, and
methods for nearly everything a colour can do:

```lua
local accent = morf.color "#3366cc"
accent:lighten(0.1)  accent:darken(0.1)  accent:saturate(0.2)  accent:rotate(30)
accent:alpha(0.5)    accent:complement() accent:gray()         accent:invert()
accent:mix(other, 0.5, "oklch")          accent:composite(over)
accent:luminance()   accent:is_light()   accent:contrast(paper)  accent:text_color()
accent:distance(other, "ciede2000")      accent:blind("deuteranopia")
accent:with { l = accent.l - 0.1, space = "oklch" }
accent:hex()  accent:oklch_string()  accent:rgb8()  accent:nearest_name()
```

Constructors live beside it: `morf.color.rgb`, `hsl`, `hsv`, `lab`,
`oklab`, `lch`, `oklch`, `xyz`, `cmyk`, `gray`, `named`, `random("vivid")`,
`mix(a, b, t, space)`, `scale { stops }:sample(t)`, and
`distinct(n, { fixed, metric, iterations })` for a palette whose members
stay apart. `c:ansi_style { bold = true }` and `c:paint(text)` colour a
terminal.

`morf.color.hct(hue, chroma, tone)` makes a colour in HCT, the space
Material Design's schemes are built in: hue and chroma are CAM16's, tone
is L\* (0 black to 100 white), so two colours of the same tone have the
same contrast against a third whatever their hues. A chroma sRGB cannot
show at that hue and tone is given up and the hue and tone kept, which is
what makes "tone 40 of this hue" always a usable colour. `c:hct()` gives
back `hue, chroma, tone`; `c:with { t = 30 }` changes the tone alone, and
`{ h, c, t }` is a colour table like the others.
`morf.color.tonal_palette(hue, chroma)` — or `tonal_palette(colour)`, for
that colour's hue and chroma — is the colour at every tone: `p(40)`,
`p[90]` and `p:tone(99)` are colours, `p.hue` and `p.chroma` what it was
made from. The colour science is a port of Google's Material Color
Utilities (Apache-2.0) and gives its published values.

```lua
local primary = morf.color.tonal_palette(morf.color "#6750a4")
local theme = { primary = primary(40), on_primary = primary(100), container = primary(90) }
```

A colour animates in a space. The default is OkLab, which is what a
crossfade between two saturated colours should look like; `space` and
`hue` on the behavior choose otherwise:

```lua
ui.Rect { color = accent, behavior = { color = { duration = 300, space = "oklch", hue = "longer" } } }
```

### Blending

A translucent colour is mixed with what is under it in linear light, which
is how light mixes and what morf does unless told otherwise. Browsers, Qt
and GTK mix the sRGB-encoded values instead, and the two disagree on every
translucent pixel: 50% white over black is `#bcbcbc` here and `#808080`
there, and a 3.5% white hairline that is a hint in a browser is a visible
line here. A design made in one of those, or ported from one, looks right
only when mixed the same way:

```lua
morf.surface.blend = "srgb"              -- the shell's own surface
local pop = morf.window.popup { root = menu, blend = "srgb" }   -- or any window surface
pop.blend = "linear"                     -- read and set on a popup, a toplevel or a layer
```

It is per surface, `"linear"` by default, and may change at any time; the
surface rebuilds its pipelines when it does. A popup left at `"linear"`
draws in its parent's space, and follows the parent when that changes.
`morf.window.list()` returns every window not yet destroyed, oldest
first. `lib.kit.live` sets the shell's own surface and every open window
to the active skin's `blend` when it starts and on each skin switch, so
switching from pixel (`"srgb"`) to base (`"linear"`) changes every open
surface; a window that keeps its own space sets it again in
`live.on_switch`. Opaque colours, images and
gradients' stops land on the same pixels either way — only the mixing
differs, text's antialiasing included. `examples/demos/sdf/blend-compare.lua` draws
one design both ways.

### Gradients

`gradient` on a `Rect` or an `Sdf` is one table: a `kind` (`linear`,
`radial`, `conic`), an `angle` (0 points up, 90 right, as a stylesheet's
does), a centre `at = { x, y }` in fractions, a `radius` for radial, the
`space` neighbouring stops mix in, and up to sixteen `stops`. A stop is a
colour, a `{ color, position }` pair, or a `{ color = , position = }`
table; a bare list spreads evenly, a missing position sits between its
neighbours, and two stops at one position are a hard edge.

```lua
ui.Rect {
  gradient = { angle = 135, space = "oklch", stops = { "#e6f7fa", { accent, 0.5 }, "#5fa8d3" } },
  behavior = { gradient = { duration = 400 } },  -- every stop moves
}
```

The whole table is one property: a binding may return it, and a behavior
on it moves every stop's colour and position at once.

### Glass

`backdrop_blur` on a `Rect` or `ClipRect` takes a radius, in logical
pixels: whatever the same surface drew beneath the shape — a wallpaper
drawn inline, the panels under a popover — is blurred and drawn back
inside it, corners and all, with the rect's own `color` over it as the
tint. It needs nothing from the compositor, so it looks the same under
cage, GNOME or a compositor with no blur at all. `backdrop_saturation`
(1 by default) greys the backdrop towards 0 or deepens it above 1, and
`backdrop_tint` washes a colour over the result by the colour's alpha,
for glass that should carry the theme's hue rather than only its fill.

```lua
ui.Rect {
  radius = 22,
  color = morf.color("#1a1a1e"):alpha(0.55),  -- the tint over the blur
  backdrop_blur = 24,
  backdrop_saturation = 1.4,
  backdrop_tint = "#3366cc33",
}
```

The radius is a Gaussian's standard deviation, as in a stylesheet's
`blur()`, and stops at 96. The blur reads twice the radius past the edge,
so the rim pulls in what lies beside the glass rather than darkening. It
is done at half resolution and below, and kept: a panel blurs again only
when something drawn beneath it within that reach changes, so a desk whose
clocks tick on top of its panels blurs nothing after the first frame. A
change under the glass repaints the whole panel.

The rest of the glass is three more properties, each an ordinary property
a behavior, a spring or a binding drives:

- `glass_refraction` bends what is behind like a lens with a rounded rim,
  in logical pixels: the backdrop at the very edge is drawn from that far
  in, the bend fading to nothing a quarter of the shorter side in from
  the edge. Negative bends it the other way, drawing in what lies beyond
  the edge.
- `glass_frost` is how much of the blur shows over the backdrop as drawn:
  1 (the default) is frosted, 0 clear, anything between a mix. `"auto"`
  judges by what is behind, point by point: where the backdrop differs
  from its own blur by more than a quiet ground does -- text, stripes, a
  busy wallpaper -- it frosts, and where it is calm it stays clear. With
  no `backdrop_blur` of its own a frosted glass blurs at 16.
- `glass_rim` lights the edge, 0 to 1, brightest along the top and left
  where the light falls.

`glass` sets the material in one table -- `refraction`, `frost`, `rim`,
`tint`, `blur` and `saturation` are `glass_refraction`, `glass_frost`,
`glass_rim`, `backdrop_tint`, `backdrop_blur` and `backdrop_saturation` --
and what it leaves out keeps its value. A behavior on any of those moves
it when the table changes.

```lua
local pane = ui.Rect {
  radius = 22,
  color = "#ffffff00",
  glass = { refraction = 18, frost = 0, rim = 0.6 },   -- clear, a lens and a lit rim
  behavior = { glass_frost = { duration = 250 } },
}
pane.glass = { frost = "auto" }   -- frosted where what is behind is busy
```

Refraction, frost and rim change nothing beneath the glass, so moving
them never blurs again; `blur` does.

It only sees this surface. Over a separate wallpaper layer, or over other
windows, the shape has nothing beneath it to blur; for that, `backdrop_blur
= true` asks the compositor to blur behind the node instead, where it can
(`morf.capabilities.backdrop_blur` says whether it can). One node takes one or
the other; wrap it in an `Item` with `backdrop_blur = true` for both.

### Masks

`mask` on any node multiplies the alpha of everything the node and its
subtree draw by the alpha of something else at the same point: what Qt's
`MultiEffect` does with a `maskSource`, or an `OpacityMask`. It is one of
two things.

- **A node**, whose drawing is the mask: a rounded `Rect`, an `Sdf` of
  shapes, a `Text` or an `Icon`, or any subtree. It is moved under the
  node it masks and laid out in that node's box -- filling it when it asks
  for no size and no anchors, otherwise placed by its own `x`, `y`, size
  and anchors as a child of a plain `Item` is, whatever kind of container
  the owner is. It moves, scales and animates with the owner, but it is
  never drawn on its own and takes no input, and a positioner gives it no
  place; a `Flickable`'s mask does not scroll. Colour does not matter,
  only alpha: an opaque white rect keeps everything it covers. `mask =
  nil` (or a table) takes it away and removes it; a hidden mask
  (`visible = false`) masks nothing.
- **A table with a `gradient`**, the same gradient a `Rect` takes (see
  above), across the node's own box. Only the stops' alpha counts, and a
  stop may be a bare number, which is that alpha: `stops = { 0, { 1, 0.1
  }, { 1, 0.9 }, 0 }` fades in over the first tenth and out over the last.

`mask_invert = true` keeps what the mask does not cover and cuts out what
it does.

```lua
-- A list that fades out at its top and bottom edges, whatever it scrolls.
ui.Flickable {
  width = 320, height = 400,
  mask = { gradient = { stops = { 0, { 1, 0.08 }, { 1, 0.92 }, 0 } } },
  list,
}

-- An avatar cut to a circle, and a badge punched out of it.
ui.Image {
  source = avatar, width = 64, height = 64,
  mask = ui.Sdf {
    ui.SdfShape { shape = "circle", anchors = { fill = true } },
    ui.SdfShape { shape = "circle", x = 44, y = 44, width = 24, height = 24,
                  operation = "subtract" },
  },
}

-- Text as a stencil over a gradient.
ui.Rect {
  width = 300, height = 80,
  gradient = { angle = 90, stops = { "#ff5f6d", "#ffc371" } },
  mask = ui.Text { text = "morf", font_size = 64, anchors = { center_in = true } },
}
```

The masked subtree is drawn into an offscreen layer, and the mask into a
second one covering exactly the same pixels; both are sized to what the
frame's damage reads of the node, never the whole surface, and share their
atlases and passes with the frame's other layers. A node with no mask
costs nothing. The mask composes with the node's `opacity`, transforms,
rounded clip and `layer` settings: a `layer.shadow_color` or an effect
shader on a masked node is masked with it. Animating the mask repaints
where it changed; toggling `mask_invert` repaints the node.

### Themes and preferences

`morf.theme(tokens, options)` is a `morf.state` for appearance. A string
that names a colour becomes one. A function field is derived: read
inside a binding, whatever it touches is what the binding follows, so
`hover` below re-derives when `accent` changes with no wiring. A `source`
is a JSON file whose leaf keys are tokens -- the file a palette generator
writes -- read now and again whenever it is rewritten.

```lua
local theme = morf.theme({
  accent = "#3366cc", paper = "#f6f5f4",
  hover = function(t) return t.accent:alpha(0.12) end,
  ink = function(t) return t.paper:text_color() end,
}, { source = "~/.cache/wal/colors.json" })
ui.Rect { color = function() return theme.hover end }
theme.accent = "#ff6600"   -- and every reader of hover follows
```

`options.transition = { duration = ms, easing = ... }` eases a colour
written to a token there from the one on show (in OkLab), frame by frame,
instead of jumping: every reader follows the whole way, so a new scheme
cross-fades the shell at once. Written again mid-way, it sets out from
where it is. Other tokens change at once.

`morf.prefers` is the desktop's own settings, read from the settings
portal and kept current: `color_scheme` (`"dark"`, `"light"`, `"none"`),
`contrast`, `accent_color` (a colour or nil), `reduced_motion`,
`document_font` and `monospace_font` (Pango names with a size, `""` while
the desktop names none), and the driven output's `scale`. Each is a field
a binding follows. `lib.kit.style` reads the fonts as AdwStyleManager does:
`document_font_name()`, `monospace_font_name()` (Adwaita Sans 11 and
Adwaita Mono 11 by default), `parse_font(name)` (family, points, weight)
and `system_supports_accent_colors()`; the adwaita skin's `monospace`
face is the desktop's. A derived
token that reads one switches palette with the desktop. When
`reduced_motion` is on, every behavior, group and spring lands on its
target on the next tick: a configuration written with motion ends up in
the same place, without the travel.

`Text` takes `color = "inherit"`: the nearest ancestor with a colour.
An `Item` carries one for the purpose without painting anything.

### Text

Beyond `font_family`, `font_size` and `font_weight`: `line_height` is a
multiple of the size, or a `"24px"` size; `letter_spacing` and
`word_spacing` are pixels; `font_style` is `normal`, `italic` or
`oblique`; `font_stretch` runs from `ultra_condensed` to
`ultra_expanded`. A `decoration = { line, thickness, offset, color }`
draws a band `under`, `over` or `through` the text from the face's own
metrics; thickness and colour default to the face's and the text's.

```lua
ui.Text {
  text = "Sorry, that didn't work", line_height = 1.4, font_style = "italic",
  decoration = function() return refused:get() and { line = "under", color = theme.alert } or {} end,
}
```

A variable font's axes are `axes = { FILL = 1, GRAD = 0, opsz = 24, wght =
500 }`: any four-letter OpenType tag the face defines, in its own units, on
`Text` and `TextInput`. It is a map of numbers, so a `behavior` on `axes`
moves every axis in it at once, the way Material Symbols fills an icon in
when it is selected; give each state the same keys, or the map jumps
rather than moves. `wght` is the weight (it wins over `font_weight`). Every
axis is shaped as well as drawn, so one that changes advances -- `wdth`, or
`opsz` on a face like Google Sans Flex or Roboto Flex -- changes the width
the text measures, and what is measured is what is drawn; an axis that
animates re-lays the text out, and its parent with it. A tag the face does
not have is ignored, and a face with none of them is drawn as it always
was. Glyphs are shaped and drawn per point of the design space, quantised
to 1/64 of the way from an axis's default to either end, so an animation
through an axis costs at most 65 pictures (and layouts) of each glyph
however many frames it takes. `morf.text.axes(family)` lists what an
installed family can move: `{ tag, min, default, max }` for each axis.

Optical sizing is automatic, as CSS's `font-optical-sizing: auto`: a face
with an `opsz` axis is set at `opsz` equal to the font size in pixels (a
run of `spans` with a size of its own at that size), so small labels get
the face's wider, looser small-size design and large ones its tighter
display cut. `axes = { opsz = ... }` names a size of its own;
`optical_sizing = "none"` (or `false`) keeps the face's default.

```lua
ui.Text {
  text = "home", font_family = "Material Symbols Rounded", font_size = 24,
  axes = function() return selected() and { FILL = 1, wght = 600 } or { FILL = 0, wght = 400 } end,
  behavior = { axes = { duration = 250, easing = "out_cubic" } },
}
```

See `examples/demos/text/font_axes.lua`.

A pixel font is drawn as its bitmap with `edge = "hard"`, on `Text` and
`TextInput`: a pixel is ink or not by the letter at its centre, with no
smoothing in grey or subpixels, and every glyph and baseline stands on a
whole pixel, so a word is the same picture wherever it lands. Set the face
at its own size (or a whole multiple), where one of its pixels is one of
the screen's; at any other, its stems come out uneven. `"smooth"` is the
default.

```lua
ui.Text { text = "Ready", font_family = "Pixel Operator", font_size = 16, edge = "hard" }
```

Text is smoothed in subpixels (LCD, "ClearType") where that is safe, and
in greyscale everywhere else. `morf.surface.subpixel_text` is `"auto"` by
default: the stripe order comes from fontconfig's `rgba` (else the
output's `wl_output.subpixel`), the fringe softening from its `lcdfilter`,
and `"none"` or vertical stripes there mean greyscale. `"off"` turns it
off; `"rgb"` or `"bgr"` name the order outright. Even then a glyph is drawn
in subpixels only when all of these hold, because its fringes need a solid
colour beneath them to mix with:

- it is drawn onto an opaque `ui.Rect` (solid fill, no gradient, blur or
  shader; inside its rounded corners and a translucent border) of the
  same surface -- or the surface is `morf.surface.opaque` -- and, inside a
  rounded `ui.ClipRect` or another offscreen layer, of that same layer:
  the panel's own opaque fill counts, the surface beneath it does not;
- no layer it is in is translucent (an `opacity` below one, so also
  while one fades), blurred, or wears an effect shader, and it stays
  clear of the rounded corners that clip it;
- it is only moved, not scaled, rotated or skewed; it is not mid-morph and
  has no outline;
- the surface is drawn at a whole-number scale on an output that is not
  rotated or flipped, and the GPU can blend two colours per pixel
  (dual-source blending; `MORF_DEBUG=no_dual_source` pretends it cannot).

A translucent card, a panel fading in, text over a picture: greyscale. The
same label on a solid background or a solid rounded panel: sharper, in
colour fringes a third of a pixel wide. Nothing about the text itself
changes -- its size, its metrics, where it wraps.

### Text in runs, and links

A `Text` may be set in runs of their own style. `spans` is a list whose
entries are strings, in the node's own style, or tables: `text`, `bold`,
`weight`, `italic`, `underline`, `strike`, `color` (any notation), `size`,
`family`, and `link`. `markup` is the part of HTML the desktop
notification spec allows — `<b>`, `<i>`, `<u>`, `<s>`, `<a href="…">`,
`<br>` and entities (`&amp;`, `&lt;`, `&#33;`, …); an unknown tag is
dropped and its content kept, so a notification body can be drawn as it
came. `markup` wins over `spans`, which win over `text`.

```lua
local function open(href) morf.process.spawn { command = { "xdg-open", href } } end
ui.Text {
  font_size = 14, color = theme.ink, link_color = theme.accent, wrap = true,
  spans = { "Build ", { text = "failed", bold = true, color = "#e5484d" },
            " — ", { text = "see the log", link = "file:///tmp/build.log" } },
  on_link = open,
}
ui.Text { markup = notification.body, wrap = true, max_lines = 4, on_link = open }
```

Anything a run leaves out is the node's own: family, size, weight, slant,
colour, spacing. A link is underlined unless it says `underline = false`,
and drawn in `link_color` when it names no colour of its own. A run's size
changes the height of the line it is on. The runs are shaped together, so
kerning and wrapping go across them; `elide` and `max_lines` keep the runs
of what is left.

`on_link(href)` hears a click on a link. The pointer finds a link where it
was laid out — the rest of the text lets clicks through to whatever is
beneath — and takes the node's `cursor` (`"pointer"`) over it. Where each
link landed is the read-only `links`, a list of `{ href, x, y, width,
height }` in the node's own space, kept current after every layout.

### Fuzzy matching

`morf.text.fuzzy(query, items, opts)` ranks a list the way a launcher or a
picker wants it: items whose characters contain the query's, in order,
best first. `items` are strings, or tables with `opts.key` naming the
field to match — or a list of fields, each `"field"` or `{ "field",
weight }`, where an item scores its best weighted field. `opts.limit`
keeps the best few. Each result is `{ item, index, score, key, positions
}`: the item itself, its index in `items`, the score, the field that
matched, and the 1-based byte offsets (as `string.sub` counts) of the
matched characters.

```lua
local hits = morf.text.fuzzy(query:get(), apps, { key = { "name", { "exec", 0.5 } }, limit = 30 })
for _, hit in ipairs(hits) do
  ui.Text { text = hit.item.name }
end
```

The scoring is fzf's kind: a match at the start of a word, a camelCase
hump or a path component is worth more than one in the middle of a word,
a run of consecutive matches keeps the bonus its first character earned,
skipped characters cost a little, and the first character's bonus counts
twice, so a prefix wins. It is case-insensitive unless the query has an
uppercase letter. Spaces split the query into terms that must all match.
It works on characters, so accents and CJK match as whole characters; it
does not fold accents (`e` does not find `é`). Ties go to the shorter
text, then to the earlier item; an empty query keeps every item in order.
Ranking 10,000 entries of seventy characters takes a few milliseconds, so it
can run on every keystroke.

### Text input

`ui.TextInput` is text you can edit. It is set by the same shaper as
`Text` and takes the same type properties (`font_family`, `font_size`,
`font_weight`, `line_height`, `letter_spacing`, `word_spacing`,
`font_style`, `font_stretch`, `horizontal_alignment`); everything it
draws — `color`, `placeholder_color`, `selection_color`,
`selected_text_color`, `caret_color`, `caret_width` — animates like any
other number or colour.

```lua
local search -- declared first: the field's own callback names it
search = ui.TextInput {
  width = 320, height = 40, font_size = 16, color = "#e6e8ee",
  placeholder = "Search…", placeholder_color = "#8b90a0", focus = true,
  on_text_changed = function(text) query:set(text) end,
  on_accepted = function(text) launch(text) end,
  on_escape = function() search.text = "" end,
}
```

`text` goes both ways: assigning it replaces what the field holds (and
its undo history), and every edit the field makes assigns it — so a
binding on `search.text` follows the keyboard. `on_text_changed(text)`
fires for the field's own edits (typing, pasting, `:insert`), not for an
assignment. `placeholder` shows while `text` is empty. `multiline = true`
takes Enter as a new line (Ctrl+Enter accepts) and wraps at the width
unless `wrap = false`; a single line never wraps and scrolls sideways under
the caret instead. `password = true` draws each character as
`password_char` and refuses copy and cut. `max_length` caps the
characters (zero is no limit), `read_only` leaves it selectable but not
editable, `caret_blink_interval` is the blink's half period in ms (zero
holds still), and `vertical_alignment` places a single line in a taller
box.

The keys are the ones every text box has: arrows, Home/End (Ctrl for the
whole text), Ctrl for a word at a time, Shift to select, Up/Down and
PageUp/PageDown between lines, Ctrl+A, Ctrl+C/X/V (and Shift+Delete,
Ctrl/Shift+Insert) through the compositor clipboard -- Shift+Delete cuts
only a selection; with nothing selected it deletes nothing and goes to
`on_key_pressed`, so a launcher can bind it -- Ctrl+Z and
Ctrl+Shift+Z or Ctrl+Y, Enter to `on_accepted(text)`, Escape to
`on_escape()`. A click places the caret, a double click selects a word, a
triple click the line, and a drag selects. A key the field has no use for
— Up in a single line, Ctrl+Q — goes to its own `on_key_pressed(keysym,
text, modifiers)`, which is how a launcher moves its list from the search
box. `modifiers` is a string such as `"ctrl+shift"`; every
`on_key_pressed` receives it.

A field has the keyboard when `focus` is true, and one field at a time
does: a click, a Tab or Shift+Tab, or writing `focus = true` moves it, and
`on_focus_changed(focused)` says so (see [Focus](#focus)). A field -- or any node with
`on_key_pressed` -- that sets `tab_navigation = false` keeps Tab while it
has the keyboard: Tab and Shift+Tab go to its `on_key_pressed` (for a
completion, say) instead of moving focus. While it has it, the compositor's
input method (text-input-v3) is enabled for it and what the input method
commits is typed into the field.

`highlights` colours runs of what is typed, as a code editor's syntax
does: `{ start, stop, color, underline, strike }` tables over byte
offsets (`text:find` gives them), in any order, overlaps cut back to the
earlier. Only what leaves every glyph where it was may be set, so the
caret, the selection and a click land where they would without it; a
wavy error is `underline = true` in the error's colour. They show over
typed text, never over the placeholder or a password.

```lua
editor.highlights = function()
  local marks = {}
  for start, word, stop in editor.text:gmatch("()(%a+)()") do
    if KEYWORDS[word] then marks[#marks + 1] = { start = start - 1, stop = stop - 1, color = theme.keyword } end
  end
  return marks
end
```

The caret and the selection are properties too, as byte offsets —
the number of bytes before them, so `text:sub(1, cursor_position)` is
what lies left of the caret: `cursor_position`, `selection_start` and
`selection_end`, each writable. `scroll_x`/`scroll_y` are how far the
content has scrolled to keep the caret in view, and `content_width` /
`content_height` how big it is, for a scroll bar to follow. Methods:
`:select(start, stop)`, `:select_all()`, `:deselect()`, `:insert(text)`,
`:selected_text()`, `:undo()`, `:redo()`.

### Terminal

`ui.Terminal` is a terminal emulator: a program on a pseudo-terminal, its
screen drawn as a grid of cells, the keyboard and the pointer going to it.
Anything that runs in a terminal window runs in one — a shell, `btop`,
`nvim`, `fzf` — inside the shell's own surfaces, with ordinary UI around it.

```lua
local term
term = ui.Terminal {
  command = { "btop" },            -- the argv; default: $SHELL
  font_family = "monospace", font_size = 13, padding = 8,
  colors = { foreground = "#d7dae0", background = "#0f1218", cursor = "#7aa2f7",
             palette = { "#1d202f", "#f7768e", --[[ ... sixteen ]] } },
  anchors = { fill = true }, focus = true,
  on_exit = function(code, signal) panel.visible = false end,
  on_title = function(title) end,
  on_bell = function() end,
}
ui.Text { text = function() return term.title .. "  " .. term.columns .. "×" .. term.rows end }
```

How the program is started, all optional, read once when the node is made:
`command` (never a shell unless it names one), `cwd`, `env` (added to what
it inherits), and `scrollback`, the lines of history kept (10000, at most
100000). The program starts the first time the node is laid out, at its
real size; nothing runs for a terminal that is never on screen. It gets
the terminal as its controlling tty in a session of its own (so `^C`, `^Z`
and job control work), `TERM=xterm-256color`, `COLORTERM=truecolor`, and
never morf's `LD_LIBRARY_PATH` (see [IO.md](IO.md)).

The grid follows the node: its size in cells is its laid-out size, less
`padding` on every side, over the cell the font makes (the face's advance
by its ascent and descent, in whole pixels). A resize reaches the program
as `SIGWINCH`. The node has no size of its own; give it one, or anchors, or
a `layout.grow`.

Kept by the runtime and read-only, each a property a binding follows:
`columns`, `rows`, `title` (what the program last called itself, OSC 0/2),
`running`, and `exit_code` (nil while it runs; 128 + the signal when a
signal ended it; 127 when it could not be started, which is also said on
the terminal itself). `on_exit(code, signal)` hears the same, and
`on_clipboard(text)` hears a program asking to set the clipboard (OSC 52).
`font_family`, `font_size`, `padding` and `colors` may change at any time.
`colors` takes any colour notation; a colour the program sets itself (OSC
4, 10, 11) wins over it.

Methods:

- `:write(text)` — bytes to the program, as if typed: `true`, or `false,
  why`. What is written before the program has started waits for it.
- `:paste(text)` — the same, wrapped in bracketed-paste markers when the
  program asked for them (a shell, an editor), so it is not run line by line.
- `:kill(signal)` — `"TERM"` unless named; whether it was running.
- `:scroll(lines)` — up into the history by `lines`, down by a negative
  number, back to the bottom with none; whether the view moved.
- `:text()` — the screen as the view shows it, one line per row, trailing
  blanks trimmed. For a test, or for reading what a program printed.
- `:pid()` — the program's process id while it runs.
- `:selection()` — the text selected with the pointer, or nil;
  `:clear_selection()` drops it. When the program has not asked for the
  mouse, a left drag selects cells, a double click a word, a triple click a
  line, drawn inverted; `on_selection(text)` runs when the button is let
  go. Copying is the configuration's: `morf.clipboard.set(term:selection())`
  from an `on_key_pressed` that returns true for Ctrl+Shift+C.

Keys go to the program — it is the terminal's while it has the keyboard,
Tab and Escape included — unless the terminal's own
`on_key_pressed(keysym, text, modifiers, repeat, name)` returns `true`, which
keeps that key from the program (a panel's Escape, a copy shortcut); any
other return lets it through. They are encoded as xterm does: the arrows,
Home/End, PageUp/PageDown, Insert/Delete and F1–F12 with their modifier
forms, application cursor mode, Ctrl folding a letter to its control code,
Alt as an Escape prefix. A click gives it the keyboard (its cursor is solid
while it has it, an outline otherwise); so does `focus = true`, as for a
text input. When the program asked for the mouse (btop, nvim with `mouse=a`,
fzf) presses, releases, motion and the wheel are reported to it, in SGR
form when it asked for that; otherwise the wheel scrolls the history, or is
sent as arrow keys to a full-screen program that did not ask.

Box drawing, block elements, braille and powerline separators are drawn
from the cell's own geometry rather than a font, so frames join and
graphs line up; everything else is the font's glyph (or a fallback face's)
placed on its cell, whatever the font would have advanced it by. Bold,
italic, dim, underline, strikeout, inverse and truecolor are drawn as the
program asks.

A terminal costs nothing while its program is quiet: output arrives through
the same reactor as `morf.process.spawn`'s and is fed to the emulator as it comes,
at most 256 KiB a turn of the loop, so `yes` shares the loop with everything
else; a frame is drawn only when the screen changed, and only the rows that
changed are repainted. A runtime has at most 16 terminals (`MORF_LIMITS`
`terminals=N`); destroying the node hangs its program up (`SIGHUP`), and a
reload ends them all. `examples/demos/text/terminal.lua` runs btop in a panel;
`examples/demos/text/fzf_launcher.lua` is an application launcher that is fzf.

### Images

`ui.Image { source = ... }` draws a path, a `file://` URI, an SVG written
inline (text starting with `<svg`) or a `data:` URI, or a picture held in
memory under a `memory:` source — a capture's, or pixels the configuration
published itself:

```lua
-- A notification's `image-data` hint, straight from morf.dbus: an
-- (iiibiiay) struct, positional or with the spec's field names.
local cover = morf.image.from_dbus(hints["image-data"], { name = "note-" .. id })
ui.Image { source = cover, width = 48, height = 48, fill_mode = "preserve_aspect_fit" }
-- later, when the notification goes
morf.image.release(cover)
```

- `morf.image.from_dbus(image_data, options)` publishes a D-Bus `(iiibiiay)`
  image (8 bits a sample, 3 or 4 channels; a notification's `image-data`)
  and returns its source; `name` names it. Returns `nil, why` when the
  sizes do not fit the bytes.
- `morf.image.release(source)` lets a published picture go; whether it was
  held.
- `morf.image.save(source, path)` writes a published picture to `path` as
  a PNG, making its folder; `true`, or `nil, why`.

What became of the source is on the node, as properties a binding
follows, and in `on_status(status, error)` (given when the image is made):

- `status` is `"none"` with no source, `"loading"` until the frame that
  first draws the node, then `"ready"`, or `"error"` with the reason in
  `error` — a file that is not there, is not a picture, or will not decode.
  A source whose header reads but whose pixels do not (a truncated
  download) turns `"error"` the frame after it was first drawn.
- The node's implicit size is the picture's own, as for any image.

```lua
local cover = ui.Image {
  source = path, width = 64, height = 64, fill_mode = "preserve_aspect_crop",
  on_status = function(status, err) if status == "error" then log(err) end end,
}
ui.Text { visible = function() return cover.status == "error" end, text = "lost" }
```

An error is not retried while the source stays the same: write another
source (or the same one again after writing `""`) to look again.

A GIF, animated PNG or animated WebP plays. `playing` (default `true`)
pauses it where it is; `speed` (1) scales its frame delays; `frame` is the
frame it shows, and writing it seeks; `loops` is `"forever"` or how many
times through, after which it rests on its last frame; `frame_count` is
read-only. It moves only while it is drawn: hidden, fully transparent, off
a surface that stopped painting, it stops where it is and costs nothing,
and nothing wakes the loop but its next frame. Every frame is decoded once
at the picture's own size and kept — at most 64 MiB of frames per picture
(a longer one plays the frames that fit), 16 moving pictures and 256 MiB in
all per surface, the least recently drawn let go first. An inline or
`memory:` source is always drawn still.

```lua
local spinner = ui.Image { source = "~/.cache/spinner.gif", width = 32, height = 32,
                           playing = function() return busy:get() end }
```

A published picture is drawable on every surface and is held until it is
released, until the same `name` is published again (which answers with a
*new* source, so nothing draws the old pixels by mistake), or until the
configuration is reloaded or exits. A configuration may hold 4096 of them
and 256 MiB of pixels; past that `from_dbus` answers `nil, why`.

### Paths

`ui.Path` is a shape written as SVG path data — a face, a ring gauge, a
sprite, a rounded polyline — and, unlike an SVG in an `Image`, it stays
geometry: every number and colour on it animates, and it is drawn at the
pixels it covers, so it is as sharp scaled up as at rest.

- `d`: the outline, every SVG command, absolute or relative.
- `fill_color` (black, as SVG's default), `fill_rule`: `nonzero` or
  `evenodd`.
- `stroke_color` (none), `stroke_width` (1), `stroke_cap`: `butt`, `round`,
  `square`; `stroke_join`: `miter`, `round`, `bevel`; `miter_limit` (4).
- `dash = { dash, gap, ... }` and `dash_offset`, in path units; an odd list
  is read twice over, as SVG reads it.
- `trim_start`, `trim_end`: the part of the outline that is stroked, as
  fractions of its whole length (across every subpath, in order). A
  progress ring is `trim_end`; a line drawing itself on is `trim_end` going
  from 0 to 1. The fill is always the whole shape.
- `view_box = { x, y, w, h }` (or four numbers): the part of path space
  stretched over the node, and the node's own size when it is given none.
  `fill_mode` fits it the way an `Image` fits: `stretch`,
  `preserve_aspect_fit` (centred), `preserve_aspect_crop`. Without a view
  box, path units are the node's pixels and the node needs a size. A stroke
  may reach past the node's box, by half its width and more at a corner.
- `morph_to` and `morph_progress`: the outline it turns into. When the two
  have the same run of moves, segments and closes — lines and curves count
  alike — the points walk from one to the other; otherwise the outline
  changes over at the halfway mark.

```lua
local mouth = ui.Path {
  anchors = { fill = true }, view_box = { 0, 0, 140, 130 },
  d = "M34 82 C50 102 90 102 106 82",            -- a smile
  morph_to = "M34 96 C50 76 90 76 106 96",       -- a frown: the same curve
  morph_progress = function() return mood() == "sad" and 1 or 0 end,
  fill_color = "transparent", stroke_color = "#2b2118", stroke_width = 6, stroke_cap = "round",
  behavior = { morph_progress = { duration = 300, easing = "out_cubic" } },
}

local ring = ui.Path {
  width = 48, height = 48, view_box = { 0, 0, 100, 100 },
  d = "M50 8 A42 42 0 1 1 49.99 8",
  fill_color = "transparent", stroke_color = theme.accent, stroke_width = 12, stroke_cap = "round",
  trim_end = function() return battery.level / 100 end,
  behavior = { trim_end = { duration = 400 } },
}
```

A path that is not changing costs a texture lookup: what was drawn is kept
under a key of everything that shaped its pixels. One whose numbers move is
drawn again for each frame they move in, on the CPU, at its on-screen size —
cheap for an icon or a gauge, worth knowing for a path the size of the
screen. `examples/demos/sdf/path.lua` has one of each.

`morf.geometry` builds reusable path data in Rust. `shape_path(name,
{size=100, segments=72})` supplies the named expressive shapes;
`shape_curves(shape, segments)` returns normalized cubic coordinates.
`polygon(vertices, opts)`, `regular(sides, opts)`, `star(points, inner, opts)`
and `lobes(count, inner, opts)` build custom outlines. `lib.theme.shapes` wraps these
operations with the existing `Shape` node and morph animation controls.

`graph_grid(width, height, columns, rows)` builds a graph's grid; the graph
itself is a `ui.Path` reading a data channel (below). Sampling intervals,
history ownership, colors and UI structure remain configuration choices;
only numeric path generation moves into the engine.

The marks a style draws with, as path data (angles in degrees, clockwise
from twelve o'clock):

| function | |
|----------|---|
| `arc(cx, cy, r, from, sweep)` | an arc in pieces of at most 90°, so a full turn too |
| `sector(cx, cy, r0, r1, from, sweep)` | a ring's slice, closed; a pie's when `r0` is 0 |
| `hatch(width, height, gap = 6)` | `/` stripes across a box, cut to it |
| `hatch_under(x0, dx, ys, width, height, gap = 6)` | the stripes under a stepped series, step `i` at height `ys[i]` |
| `ticks(cx, cy, r0, r1, { from, sweep, count \| angles, major, major_r0 })` | radial ticks; every `major`-th from `major_r0` |
| `ruler(length, size, { pitch = 8, major = 5, minor = size / 2, min_count = 4, vertical })` | a tick ruler along an edge |
| `segments(width, height, count, gap = 2, { vertical })` | a segmented bar's cells |

### Data channels

A chart that changes every frame should not build its outline in Lua. A
data channel is a run of numbers a producer writes and a `ui.Path` draws:

```lua
local load = morf.channel { size = 60 }                 -- a ring: the newest 60 pushed
local bars = morf.channel { size = 56, mode = "frame" } -- a frame: replaced whole
load:push(0.4)        bars:set({ 0.1, 0.8, ... })
ui.Path { width = 300, height = 80, view_box = { 0, 0, 300, 80 },
  series = load.id, plot = { kind = "area", smooth = true }, fill_color = accent }
```

`ch:get()`, `ch:last()`, `ch:peak()` and `ch:len()` read it, and read
reactively: a binding that called one runs again when the channel is
written, by Lua or by a Rust producer. A path with `series` makes its
outline from the channel's numbers where it is painted (`d` is not read),
and the loop repaints for a write only when such a path is on show.

`plot` says how: `kind` -- `"line"`, `"area"`, `"steps"`, `"steps_area"`,
`"hatch_steps"` (the stripes under the steps, `hatch` apart) or `"bars"`;
`width`, `height` (the view box's by default); `samples` across the width
(a ring's size by default), newest at the right edge; `bottom`, `top`
(a frame defaults to 0..1, a ring to its peak times `headroom`, never
under `bottom + floor`); `pad_top`, `pad_bottom`; `smooth` (a curve
through the samples); and for bars `gap`, `radius` (the most their ends
round), `min_bar` (the least one stands, no more than its width) and
`mirror` (grown from the middle). `with = other.id` puts another channel
on the same automatic scale.

More kinds read a channel's numbers in layouts of their own, and a chart
with several tones draws one path per tone over the same channel:
`"cells"` (column by column, `rows` to a column; the places in `[lo, hi)`
-- one tone of a heatmap, a spectrogram, a calendar), `"scatter"` (`x, y`
pairs across `left..right`, dots of radius `point`), `"candles"` (`open,
high, low, close` fours; `direction = "up" | "down"`), `"boxes"` (`min,
q1, median, q3, max` fives), `"stack"` and `"stack_bars"` (`layers`
interleaved series, this path layer `layer`; `smooth` curves a stack),
`"histogram"` (raw values into `bins`), `"radial"` (a band per value,
from `inner` out, `sweep` degrees from `start`; `arcs = true` draws each
band's middle as an open arc to stroke with round caps), `"states"` (the
runs of samples in state `state`, a timeline's colour) and `"state_cells"`
(status history squares), and `"wave"` (an amplitude envelope).

A table property holding bindings among its fields -- `accessible`,
`plot`, `view_box` -- is bound as a whole: `plot = { kind = "bars", top =
function() return peak:get() end }`.

`lib.util.channel.from(values)` gives a channel for a channel, a list or a
function returning one -- copied in by an effect owned by the drawing
node -- so a component can draw whatever it is handed through a channel.
`morf.audio.monitor { channel = bars, spectrum = { bars = 56 } }` writes
filtered bars with no Lua per frame, and `lib.services.sysinfo.channel(name)` is
a history as a channel.

### Fields

A `ui.Sdf` is one surface composed from the shapes beneath it — every
`SdfShape`, and every `Rect` however deeply the positioners nest — resolved
per pixel as distance fields, so shapes union, subtract and morph into one
another and a seam between two can be smooth. Each `SdfShape` says
`shape` (`circle`, `box`, `capsule`, `star`, `ring`, …), `operation`
(`union`, `subtract`, `intersect`, `smooth_union`, `smooth_subtract`,
`smooth_intersect`, `xor`) and `blend` (the seam's radius; the field's own
`blend` when it names none).

- `blend_profile` on the `Sdf`: `"quadratic"` (the default) is a soft
  polynomial seam that also swells where two shapes merely pass close;
  `"circular"` makes the seam a true arc of the blend radius tangent to
  both shapes and leaves them exact everywhere else — where an edge meets
  another square on, a quarter-circle fillet. Three hard looks join them:
  `"chamfer"` fills the joint with a straight 45° cut meeting each edge one
  blend radius from the corner; `"stairs"` fills it with `blend_steps`
  steps (3 by default) climbing the same distance; `"groove"` meets with a
  hard edge and cuts a channel a blend radius wide and deep along the line
  where the two edges cross. All of them work for smooth unions, smooth
  subtractions and smooth intersections. An `SdfShape` may name its own
  `blend_profile` and `blend_steps` for the seam it makes; `""` and a
  negative count (the defaults) take the field's.
- `corner` on a `box` (or `capsule`) `SdfShape`, or a `Rect` in a field:
  how each corner is cut within its radius. `"round"` (the default) is the
  quarter circle; `"chamfer"` a straight 45° cut; `"notch"` an inverted
  quarter circle bitten out; `"square"` no rounding at all; `"steps"` a
  staircase of `corner_steps` steps (3 by default) whose outer corners sit
  on the chamfer line. One name sets all four corners; a list of four sets
  them from the top left clockwise: `corner = { "chamfer", "round",
  "chamfer", "round" }`. `radius` takes a list the same way, `radius =
  { 12, 0, 12, 0 }`, which sets the four `*_radius` properties.
  `corner_mix` (0 to 1, 1 by default) blends the round corner into the
  kind named. A `Rect` drawn on its own, outside a field, is always round.
- `edge` on the `Sdf`: `"smooth"` (the default) antialiases the edge
  over about a pixel; `"hard"` does not antialias at all, every pixel in
  or out by the distance at its centre; `"grid"` snaps positions to the
  centres of an `edge_grid`-pixel grid (2 by default, logical pixels,
  aligned with the surface) before anything is evaluated, so the edge,
  seams, stroke, shadow and gradient are drawn in whole cells: pixel art
  from the same shapes. `ui.Sdf { edge = "grid", edge_grid = 3, … }`;
  `"pixel"` is the same on a grid of the field's own, which starts at its
  corner (moved to the nearest whole pixel): its boxes' sides and radii are
  rounded to whole cells (a side with any length keeps one), so a box is
  the same picture wherever it lands and its outline as thick on every
  side. Letters, drawings and turned layers stay as they are placed.
- `fill_color` on an `SdfShape` colours the field where that layer is
  the nearest, the one a pixel lies deepest in; a later layer exactly as
  near as an earlier one (a box laid over another the same size) paints
  over it.
- An area hit by a field (`hit_shape`, "Hit by a shape") reads the same
  corners and seams as the drawing, so a press lands exactly where the
  shape is painted.
- `radius`, `corner_steps`, `corner_mix`, `blend`, `blend_steps` and
  `edge_grid` animate like any number (`behavior`, `enter`,
  `morf.animation`); a fractional step count blends the two whole counts
  either side of it.
- `blend_group` on an `SdfShape`: two layers in different non-zero groups
  meet with a hard edge whatever their operation; group 0 (the default)
  blends with everything. Two panels in groups 1 and 2 each fillet into a
  frame in group 0 and do not bridge to one another.
- `matrix = { a, b, c, d }` on an `SdfShape`: a linear map the shape is
  drawn through about its centre, after `rotation`. The distance is scaled
  so the edge stays one pixel soft however the map stretches it.
- `track = node` on an `SdfShape`: the layer's rectangle is wherever that
  node is drawn this frame — its layout box through every transform above
  it and its own, animated values and a `stretch` included — worked out by
  the renderer as it paints, with nothing running in Lua. A scale along the
  axes becomes the layer's size, so a stretched box keeps round corners; a
  turn or a shear rides in the layer's matrix. A hidden node takes its layer
  with it. `shape.track = nil` lets go.
- `opacity` on an `SdfShape` (or a `Rect` in a field, or any node between
  a layer and its field, multiplied down) fades that layer and nothing else.
  The field is mixed between the composition without the layer and the one
  with it, weighted by the opacity: at 0 it is as if the layer were not
  there, at 1 it is whole, and in between the layer's shape, the seam it
  makes with the others and its colour fade together, while the rest of the
  field is untouched. A fading `subtract` half fills its hole; a drawer's
  background filleted into a frame fades in with its contents and the frame
  stays as it is. It animates like any number (`behavior`, `enter`,
  `morf.animation`), and a frame of the fade repaints only where the layer
  reaches. Several layers fading at once are each there or not
  independently, every combination weighted; a field draws up to three
  fading at the same time exactly (a fourth is drawn whole until it
  settles), and a fading layer costs its field's pixels one composition per
  combination while it fades, none once it has settled. The `Sdf`'s own
  `opacity` still fades the whole field as one picture.

#### Outlines

A field's outline is `stroke_width` logical pixels of `stroke_color`, placed
by `stroke_alignment` (`"inside"`, `"centre"` (the default, also `"center"`)
or `"outside"`) against the composed edge.

- `stroke_gradient` on the `Sdf` paints the outline with a gradient across
  the node, written as `gradient` is, in place of `stroke_color`.
- `stroke_dash = { on, off, … }` dashes it, lengths in logical pixels
  measured along the outline from its top clockwise round each loop (a hole
  runs the other way); an odd list is read twice over, and the list may hold
  eight lengths once read. `stroke_dash_offset` slides the dashes along.
- `stroke_trim_start` and `stroke_trim_end` (0 and 1 by default) keep only
  that part of the outline, as fractions of its whole length, every loop in
  turn from the highest: animating `stroke_trim_end` from 0 to 1 draws the
  line in.
- `stroke_color` and `stroke_width` on an `SdfShape` give that layer an
  outline of its own; transparent and a negative width (the defaults) take
  the field's. Across a smooth seam the two outlines blend as the fills do.
- Dashes and trim are measured along the outline as the CPU traces it, so
  they follow the shapes a field composes from `SdfShape` families; a field
  holding a letter or a drawing draws its outline whole.

```lua
ui.Sdf {
  width = 120, height = 120, fill_color = "#00000000",
  stroke_width = 4, stroke_alignment = "inside",
  stroke_gradient = { angle = 90, stops = { "#7dd3fc", "#c084fc" } },
  stroke_dash = { 12, 6 }, stroke_trim_end = 0,
  behavior = { stroke_trim_end = { duration = 900 }, stroke_dash_offset = { duration = 900 } },
  ui.SdfShape { shape = "circle", anchors = { fill = true } },
  ui.SdfShape { shape = "box", x = 70, width = 50, height = 50, stroke_color = "#f43f5e", stroke_width = 2 },
}
```

#### Effects

Each comes from the field's distance, so it follows every shape, seam and
corner, stacks with the others and with the drop shadow, and on a `"grid"`
edge is drawn in the same whole cells (on `"hard"` its edge is not
antialiased either).

- `inner_shadow_color`, `inner_shadow_blur`, `inner_shadow_spread`,
  `inner_shadow_offset_x` and `inner_shadow_offset_y`: a shadow inside the
  surface, darkest along the edges it is cast from; spread reaches further
  in. It sits beside the drop shadow (`shadow_*`), so a field may have both.
- `glow_color`, `glow_radius` and `glow_falloff` (1 by default): light
  around the surface, fading to nothing `glow_radius` past the edge; a
  larger falloff pulls it in towards the edge.
- `rim_color`, `rim_angle` and `rim_width`: a highlight `rim_width` deep
  inside the edge, strongest where the edge faces the light. `rim_angle` is
  where the light comes from in degrees, 0 from above and turning clockwise.

```lua
ui.Sdf {
  width = 160, height = 64, fill_color = "#1e1b4b", edge = "grid", edge_grid = 2,
  inner_shadow_color = "#00000080", inner_shadow_offset_y = 4, inner_shadow_blur = 3,
  glow_color = "#818cf8", glow_radius = 12, glow_falloff = 2,
  rim_color = "#c7d2fe", rim_width = 2, rim_angle = 0,
  ui.SdfShape { shape = "box", radius = 16, anchors = { fill = true } },
}
```

#### Modifiers

On an `SdfShape`, read on the engine's clock: nothing runs in Lua per frame.

- `noise_amplitude`, `noise_scale` (16 by default) and `noise_speed`: noise
  pushes the edge out and in by up to the amplitude, in features
  `noise_scale` logical pixels across, drifting `noise_speed` features a
  second.
- `jitter_amplitude` and `jitter_rate`: the layer shakes by up to the
  amplitude, jumping to a new place `jitter_rate` times a second and holding
  there between.
- `scanline_period` and `scanline_strength` (0.5 by default): dark lines
  across the layer, half of every period, each taking that much of its
  coverage.
- `repeat_cell` and `repeat_gap`: the shape repeated in copies
  `repeat_cell` across, `repeat_gap` apart, as many as fit in the layer's
  rectangle and centred in it: blocks and specks from one layer.

A drifting or jittering layer keeps its field drawing while it shows and
motion is on (a reduced-motion scale of 0 holds it still), and each frame
repaints only where that layer reaches. A displaced or repeated layer an
area is hit by is clickable where it is drawn: hit testing reads the same
noise and copies.

```lua
ui.Sdf {
  width = 200, height = 80, fill_color = "#22d3ee",
  ui.SdfShape { shape = "circle", width = 80, height = 80, noise_amplitude = 4, noise_scale = 12, noise_speed = 0.6 },
  ui.SdfShape { shape = "box", x = 96, width = 104, height = 80, repeat_cell = 8, repeat_gap = 4, jitter_amplitude = 1, jitter_rate = 8 },
  ui.SdfShape { shape = "box", x = 96, width = 104, height = 80, scanline_period = 3, scanline_strength = 0.6 },
}
```

Every number above animates like any other (`behavior`, `enter`,
`morf.animation`).

A field whose layers alone moved repaints only where those layers were and
are, widened by the seam: a panel sliding in a fullscreen frame costs the
panel, not the screen.

A drawer growing out of a frame round the screen is all of these: the
frame is the screen minus a rounded inner box, the drawer's background is
a box tracking the drawer, joined by a circular seam, and the drawer
slides and stretches:

```lua
local THICK, SEAM = 10, 18
local panel = ui.Item {
  anchors = { top = true, horizontal_center = true }, width = 420, height = 150,
  translate_y = function() return opened:get() and 0 or -(150 + THICK + SEAM + 2) end,
  behavior = { translate_y = { duration = 460, easing = "out_back" } },
  stretch = { stiffness = 240, damping = 13, scale = 0.16 },
  ui.Text { x = 22, y = 18, text = "hello", color = "#e6e1f0" },
}
ui.Item {
  anchors = { fill = true },
  ui.Sdf {
    anchors = { fill = true }, fill_color = "#1c1b22",
    blend = SEAM, blend_profile = "circular",
    ui.SdfShape { shape = "box", anchors = { fill = true } },
    ui.SdfShape { shape = "box", anchors = { fill = true, margins = THICK }, radius = 22, operation = "subtract" },
    ui.SdfShape { shape = "box", radius = 18, operation = "smooth_union", blend_group = 1, track = panel },
  },
  ui.Item { anchors = { fill = true, margins = THICK }, clip = true, panel },
}
```

Tuck a closed drawer further out than the seam (`size + THICK + SEAM`),
or the fillet of its far edge still dimples the frame. `examples/demos/motion/drawers.lua`
puts one on every edge, opened over IPC. A Panel's `frame` slot draws such a
frame in the skin's look (*Panel*).

#### Letters, runs of text and drawings

An `SdfShape` can be an outline rather than a family of shapes: `glyph`
names one letter, `text` a run of text and `source` an SVG drawing (a
path, or the document inline). Naming one is enough while `shape` is left
at its default; naming a `shape` as well morphs that shape into the
outline.

```lua
ui.Sdf {
  width = 96, height = 32, fill_color = "#e6e1f0", stroke_width = 1, stroke_color = "#7c6cf0",
  ui.SdfShape { anchors = { fill = true }, text = "morf", font_family = "Inter", font_weight = 700,
    corner = "chamfer", radius = 2 },
}
```

- `glyph` (with `glyph_morph_to`) and `source` (with `source_morph_to`)
  walk from one outline onto another at `morph_progress`: each loop is
  resampled to 96 points so the points have partners.
- `text` is shaped with its ligatures in `font_family` at `font_weight`
  and `axes` (`{ FILL = 1, wght = 500 }`, as a `ui.Text` takes them), so
  an icon face's name is its icon. A run, and a drawing with nothing to
  morph into, is fitted to a polygon instead: flattened and simplified to
  within an eighth of a physical pixel at the size it is drawn, and kept per
  drawing, size and corner cut, so it is fitted again only when one of those
  changes.
- `fit`: `"outline"` (the default) scales the outline's own bounds to fit
  the layer's rectangle; `"canvas"` fits its canvas instead, an SVG's
  viewport or the run's line box, so an icon keeps its place in its em.
- A fitted outline takes the first corner's `corner` and `radius` at
  every corner of its own, the sharp turns where its curves meet: a
  chamfer, a round, a notch or steps one radius along each edge, or half
  the way to the next corner where that is nearer. `corner_mix` moves
  each cut from the round one towards its kind as it does a box's, in
  steps of a thirty-second, a fit for each.
- `thickness` grows any outline by that many logical pixels, a bold that
  needs no bold face.
- Every outline is a layer like any other: it unions, subtracts and blends,
  and takes the field's `edge` (a `"grid"` edge draws it in whole cells),
  outline, effects and modifiers. A fitted outline also has a twin on the
  CPU, so a large field holding one is drawn in culled tiles, an area hit
  by it is hit where it is drawn (fitted when the area is laid out, before
  anything is drawn), and its outline can be dashed and trimmed
  (`stroke_dash`, `stroke_trim_end`); a walked one has none.
- A loop is filled as SVG's `nonzero` rule fills it: loops wound the same
  way overlap without a seam, and a loop wound against the one round it is
  a hole.

#### Shapes written in Lua

`ui.sdf_shape(name, { lua, params })` registers a shape that a layer then
names in `shape`:

```lua
local ui = require("morf.ui")
ui.sdf_shape("diamond", {
  params = { inset = 0 },
  lua = [[
    function distance(p, half, inset)
      return abs(p.x) + abs(p.y) - (min(half.x, half.y) - inset)
    end
  ]],
})
ui.Sdf {
  width = 64, height = 64, fill_color = "#f472b6",
  ui.SdfShape {
    shape = "diamond", inset = 4, width = 64, height = 64,
    behavior = { inset = { duration = 300 } },
  },
}
```

- `lua` holds one function, `distance(p, half, ...)`: `p` is the point
  measured from the layer's centre and `half` the layer's half width and
  height, both `vec2` in logical pixels, then any of `params` by name. It
  returns the signed distance in logical pixels, negative inside.
- It is written in the shader language (`morf.shader`, below): numbers,
  vectors, comparisons, `if`, loops and the math functions. It takes no
  matrix, list, whole-number type or second function, and cannot read the
  time or the pixels round it. A mistake is an error naming its line.
- morf compiles it for the GPU and runs the same function on the CPU, for
  input regions and for where a press lands, so a shape is hit exactly
  where it is drawn.
- `draw.surface { shape = "diamond" }` cuts a control's every layer to it;
  `shape = { "diamond", inset = 4 }` gives it parameters ("Surfaces").
- `{ wgsl, params, cpu }` registers a shape written in WGSL instead. `wgsl`
  is the body of the function (one with no `return` is a single
  expression), with `p`, `half` and each parameter an `f32` under its own
  name; `cpu(x, y, params)` is its twin in Lua, `params` also holding
  `half_width` and `half_height`. Without a `cpu` it is hit as its box.
- `params` maps up to four names to their defaults. A layer of the shape
  sets them, and animates them like any number (`behavior`, `enter`,
  `morf.animation`), under those names. They are kept in the layer's
  `param_1` … `param_4`, in the alphabetical order of their names. A name
  an `SdfShape` already has (`radius`, `angle`, …) cannot be a
  parameter, and neither can `p` or `half`.
- A registered shape is drawn within its layer's rectangle. It unions,
  subtracts, blends and morphs (`morph_to`) with the built-in shapes, and
  takes outlines, effects and modifiers like them. It does not morph into
  a letter or a drawing. A large field holding one is drawn whole rather
  than in culled tiles.
- Shapes are compiled when the renderer starts, through the same pipeline
  cache and validation as shaders, so register them while the
  configuration loads. If the GPU refuses a function, the error is logged
  and that shape's layers are drawn as their box.
- A region of the shape, `morf.window.region { shape = "diamond", x = 0,
  y = 0, width = 64, height = 64, inset = 4 }`, measures it at the centre
  of every pixel with the region's parameters (or the defaults). It covers
  the rows where the distance is not positive, and can be passed to a
  surface's `mask`. The same measure, run at the press, says whether an
  area hit by the shape (`hit_shape`) takes it.

#### Input regions

`morf.window.region { x, y, width, height, shape, ... }` describes where a
surface takes the pointer, in the shapes a field draws, for a surface's
`mask` (`morf.surface.mask = region`). It reads the layer properties that
cut a shape: `radius` (or the four `*_radius`), `corner` (one kind or a
list of four from the top left), `corner_steps`, `corner_mix`, `points`,
`inner_radius`, `thickness`, `angle`, `noise_amplitude`, `noise_scale`,
`noise_phase` (where along the noise it is held), `repeat_cell` and
`repeat_gap`. `intersection` joins it to the regions before it (`union`,
`subtract`, `intersect`, `xor`), and `regions` holds the ones composed
inside it; a region with no size of its own is only its children.

```lua
morf.surface.mask = morf.window.region {
  regions = {
    morf.window.region { width = 1280, height = 44, radius = 10, corner = "chamfer" },
    morf.window.region { x = 600, y = 44, width = 80, height = 8, repeat_cell = 4, repeat_gap = 4 },
  },
}
```

The region is cut into whole logical pixels for the compositor, each
sampled as finely as the output's own pixels (two across at a scale up to
2, three up to 3): a pixel is in where any of its samples is, so a cut
edge never takes away a pixel the shape is drawn on.

### Keys

A node with `on_key_pressed` or `on_key_released` is somewhere keys can
go: the focused one of its surface (a click, a Tab, `focus = true`), or
else the first. `on_key_pressed(keysym, text, modifiers, repeat, name)`
runs for a press and for each of the keyboard's repeats of a held key, and
`repeat` says which it is; `on_key_released(keysym, text, modifiers, nil,
name)` runs when the key comes up, on whatever has focus by then. `name`
is the key's X name (`"Down"`, `"Return"`, `"Escape"`, `"BackSpace"`,
`"Page_Up"`, `"F5"`, `"space"`, a character for a printable key), so a
handler compares names rather than numbers; `morf.keys` has every named
key's keysym (`keysym == morf.keys.Down`). Something that
moves while a key is held — a game, a scrubber — tracks the press and the
release and ignores the repeats:

```lua
local held = {}
ui.MouseArea {
  focus = true,
  on_key_pressed = function(keysym, _, _, repeat_)
    if not repeat_ then held[keysym] = true end
  end,
  on_key_released = function(keysym) held[keysym] = nil end,
}
```

A text input types a repeat as it types a press, so a held Backspace
keeps deleting.

### Focus

Each surface has at most one focused node. `focused` says which, and
`visual_focus` says a keyboard put it there: a theme draws its focus ring
from `visual_focus`, so the ring follows Tab and never a click. While the
keyboard is on another surface (a menu that grabbed it, another window)
the node keeps focus without showing it, and shows it again, ring and
all, when the keyboard comes back. Both are
the runtime's to write; a configuration moves focus with
`morf.focus.set(node, keyboard)` (true draws the ring), `morf.focus.clear(node)`,
`morf.focus.next()` and `morf.focus.previous()`, and asks with
`morf.focus.get()`. Those settle at the next turn of the loop. Writing
`focus = true` on a node asks for focus as well, and `false` gives it back,
which is how a panel that opens says it wants the keys.

`focus_policy` says how a node takes focus:

| policy | Tab stops at it | a click focuses it |
|---|---|---|
| `"auto"` (default) | when it takes keys | when it takes keys |
| `"tab"` | yes | no |
| `"click"` | no | yes |
| `"strong"` | yes | yes |
| `"none"` | no | no |

A node takes keys when it has `on_key_pressed` or `on_key_released`, or is
a text input or a terminal. A button made focusable by a theme
(`kit.focusable`) says `"tab"`: Tab reaches it, and a click on it leaves a
search field typing. Tab walks the surface's tree in order and Shift+Tab
walks back, skipping any subtree that is hidden, disabled or leaving; a
click focuses the nearest node, itself or an ancestor, whose policy takes
a click, and a click on nothing that does leaves focus where it was.

A key goes to the focused node. When that node takes no keys of its own --
a button -- Return, the keypad's Enter and Space click it, and any other
key goes up to the nearest ancestor that takes keys, so a launcher's
arrows reach the launcher while one of its rows has focus. Tab and
Shift+Tab are offered the same way first, and a handler keeps one only by
returning `true` (a canvas walking its items, a range slider passing
from handle to handle); otherwise focus moves on.

`focus_scope = true` makes a group that remembers which of its nodes last
had focus. Tab into the group lands there, and Tab out of it goes to what
is beside the group rather than through the rest of it. When the focused
node is removed, hidden or disabled, focus goes to what its nearest
surviving scope remembers, or to that scope's first node, and to nothing
when it was in no scope. When the keyboard leaves a surface its node stops
showing focus (`focused` goes false) and shows it again when the keyboard
comes back; `on_focus_changed(focused)` runs on a node as it gains and
loses focus.

### Shortcuts

`shortcuts` on any node maps key sequences to functions:

```lua
ui.Item {
  shortcuts = {
    ["ctrl+b"] = toggle_bold,
    ["ctrl+k ctrl+s"] = save_all,      -- a sequence: chords apart by spaces
    ["back"] = go_back,                -- a mouse's back button, or XF86Back
  },
  ...
}
```

A key goes to shortcuts before it goes to the node with focus: first those
on the focused node and its ancestors, nearest first, then those of any
shown node on the surface whose table says `scope = "surface"`. A
shortcut's function is called with its sequence (`"ctrl+b"`); returning
`false` passes the key on as though nothing had matched. A chord is
modifiers and a key joined by `+`: `ctrl`, `shift`, `alt`, `super`, and any
name `morf.keys` knows or a single character (`"ctrl+,"`). Shift folds
letters, so `"ctrl+shift+k"` matches however the keyboard reports the
capital. A key that begins a longer sequence is held for a second and a
half for the next; a key that breaks the sequence then goes on alone.

A modifier alone -- `"alt"`, `"super"`, `"ctrl"`, `"shift"` -- names its
tap: the key pressed and let go with nothing between, no other key and
no click. It reaches the shortcut even from a text field, as a menu bar's
Alt does everywhere; Alt held with a letter is still that letter's chord
and no tap.

Typing comes first. While a text input has focus its plain keys (no Ctrl,
Alt or Super) and its editing chords (Ctrl with A, C, X, V, Z, Y, or with a
key that moves or deletes) never reach shortcuts; a terminal keeps every
key but Super-chords. Function and media keys still do. A mouse's side
buttons are the keys `back` and `forward` on the surface under the
pointer, so Alt+Left and the back button can share a function.

### Gestures

Gestures are events like any other, on any node that takes the pointer:

| handler | when |
|---|---|
| `on_double_clicked(x, y, local_x, local_y)` | a second click within 400 ms and 8 px of the first, after that click's `on_clicked` |
| `on_long_pressed(x, y, local_x, local_y)` | a press held within 8 px for half a second; the click its release would make is not delivered, and the rest of the contact is the node's: a finger then dragged is its drag, never a pan's, and completes no swipe |
| `on_swiped(direction, velocity_x, velocity_y)` | a press moved over 24 px and let go faster than 400 px/s, or a touch pulled at least 80 px along a dominant axis; `direction` is `left`, `right`, `up` or `down` |
| `on_pinched(scale, phase, x, y)` | two fingers spreading or closing: `scale` against their first spread, `phase` `update` then `end`, `(x, y)` their midpoint |
| `on_edge_swiped(edge)` | on a surface's root: a finger landing within 20 px of an edge and moving 48 px in |
| `on_panned(phase, dx, dy, vx, vy, start_x, start_y)` | continuous touch drag on the nearest accepting ancestor |
| `on_edge_panned(edge, phase, dx, dy, vx, vy, start_x, start_y)` | continuous touch drag starting within 20 px of an edge, offered to the surface root first |
| `on_two_finger_panned(phase, dx1, dy1, dx2, dy2, start_x1, start_y1, start_x2, start_y2)` | owns two contacts on their nearest accepting common ancestor; `begin` may return false, and a third contact cancels |

Continuous pans start after 8 logical pixels of movement along a clear axis.
`phase` is `begin`, `update`, `end`, or `cancel`. Return `false` from `begin`
to decline ownership. Once accepted, the same handler receives every update
until release, even outside its bounds. `dx` and `dy` are total displacement
from the initial touch in surface coordinates, so moving the panel does not
change the measurement. `vx` and `vy` are recent logical pixels per second;
holding still before release removes fling velocity. Update geometry directly
while dragging and animate to a resting position on `end`. Restore the prior
state on `cancel`, including when a second finger interrupts the pan. A
contact whose press became a long press is offered to no pan: it is the
long-pressed node's to drag, so a long press and then a drag arranges what
was held rather than moving the panel under it. A move the shell has already
been sent when the long press comes due counts first.

An accepted pan cancels the child's press and suppresses its click and legacy
swipe. Sliders, text selection and explicit child drag handlers keep ownership
along their `drag_axis` (`"x"`, `"y"` or `"both"`, the default): a pan across
a horizontal slider or a reorderable tab row goes on to what holds it. The kit
sets it on its sliders, drags and reorderable entries, and holds a finger's
press on them until the drag is plainly theirs, so a pan across one leaves its
value as it was; a tap still sets it. The kit's lists, grids, tabs and
swatches choose an entry on its click -- a tap, or a press let go over it
without a drag -- never on the press, under a finger and a mouse alike, so a
pan or a drag that starts on one chooses nothing; the press still shows it
down.
A Flickable that can scroll in the movement direction takes the drag; at its
boundary it can yield to a containing panel. Ordinary taps remain clicks.

Two fingers moving together where nothing takes a pinch scroll what lies
under them, as a touchpad does. A finger is the left button throughout: it
presses, drags and clicks as the pointer does, so a swipe and a long press
work under a finger and a mouse alike. A swipe on passive content goes to
the nearest ancestor with `on_swiped`. A child with its own swipe/drag
handler along the swipe's axis, a text input, or a terminal keeps the
gesture; panel navigation does not take over sliders or text selection.
Canceling a touch does not complete a swipe.

Some touchscreens report a fast finger as a short contact, lifted a few
milliseconds after it landed, and then a new contact a little further on.
So a tap a pan could still take its finger from -- under a panel or a
scrolling view, or within 20 px of an edge the surface's root pulls from --
waits 60 ms before its release, its click
and its tap outside an overlay are delivered. A contact that lands within
320 px in that time is held until it shows what it is: once it has moved
8 px it is the same finger going on, the tap clicks nothing, and the pan
counts from where the finger first landed, with no new press; lifted where
it landed, or resting there past 60 ms, it was a finger of its own, and the
tap and then it are delivered in order, so quick separate taps and double
taps stay what they were. Raw touch handlers still hear the two contacts the
screen reported. A tap where no pan reaches, or on a node that keeps every
drag itself (a text input, a terminal, an on-screen keyboard's keys), clicks
at once.

Swipe to dismiss, overscroll and drawers are built on `on_panned` in
`lib/kit/gesture.lua`, which hands each release to a motion verb
(*Gesture motion*, section 9).

### Overlays

`morf.overlay.open(content, options)` shows `content` over everything else
on its surface: in the surface's overlay layer, the root's last child.
What opens there stacks, newest on top, and Escape and a press outside
close the top one first.

```lua
local menu = build_menu()            -- any node
morf.overlay.open(menu, {
  anchor = button,                   -- beside this node
  placement = "bottom-start",        -- top|bottom|left|right|center[-start|-end]
  on_close = function(reason) end,   -- "escape", "outside", "closed", "gone"
})
morf.overlay.close(menu)
morf.overlay.is_open(menu)
```

An anchored overlay sits `gap` px (4) from its anchor by `placement`,
flips to the other side when its own has no room, and shifts along to stay
`margin` px (8) inside the surface; with no anchor (give `root` then) it is
centred. `dim = true` (or a colour) lays a scrim over the surface under it,
and `modal` -- true when it dims -- keeps what is under it from taking
input; Tab then walks only the overlay. `escape = false` and
`outside = false` keep it open on those; a press on the anchor never counts
as outside, so a button that toggles its menu works. Focus moves to the
first node in it Tab would reach as it opens (`focus = false` leaves focus
where it is; focus already inside it, put there by what opened it, stays),
with the ring when the focus it took over had one, and goes back to the
node that had it -- the control that opened it -- when it closes
(`restore = false` leaves it alone). Closing hides the content in the
layer; opening it again shows it there, and destroying it closes it. What
opens is drawn once it has been placed; `shown = true` says it is where it
belongs already, for a popup opened again in the turn it closed so that its
exit can play.

A kit popup (`lib.kit.archetypes.popup`) closes at once -- focus back, what is under
it live again -- and then plays its theme's exit: it stays in the layer
for the theme's `linger` (`popup_motion`'s, motion ms or a function giving
them, on the wall clock as `motion.wall` turns them: none with motion
reduced, half as long at speed 2) as a ghost that takes no input
and gives no focus back, and is taken back if it opens again meanwhile.
A popup that dims lays the skin's `scrim` role at its `dim_opacity`
token under it.
The pose its theme gives, shut and open, is held by two `ui.claims` on its
node, so the properties that pose sets are not written by hand.

### Right to left

`layout_direction = "rtl"` (or `"ltr"`) on any node sets the direction of
its subtree; `""`, the default, takes the parent's, and the root takes the
locale's (`LC_ALL`, `LC_MESSAGES`, `LANG`: Arabic, Hebrew, Persian, Urdu,
... write right to left), or `MORF_DIRECTION` for a run. A right-to-left
subtree mirrors what is placed against its parent's sides: rows, columns
and grids pack from the right, an inset swaps its margins, a flex row runs
right to left, a child anchored `left` is anchored right, and a text's
`left` or `right` alignment swaps so it keeps to its start. A child placed
by its own `x` keeps it -- a drawing positioned by number is the
drawing's -- so a layout meant to mirror is anchored to its start
(`anchors = { left = true, left_margin = 12 }`) rather than placed at
`x = 12`. `node.effective_direction` reads `"ltr"` or `"rtl"`. Every kit
control reads it into its archetype's `mirrored`: the arrow keys turn
round, a slider's `visual_position` runs from the right, a switch's thumb
starts on the right, and the Shell's sidebar stands on the right.

### Applications

`morf app app.lua` runs a configuration as an application rather than a
shell: one runtime whatever the outputs, its own surface shrunk to nothing
on the background layer, its windows the interface, and the process ended
when the main window closes. `lib.kit.app` is the side of it a
configuration writes:

```lua
local app = require("lib.kit.app")
local kit = app.kit()          -- the configuration's `kit` module, else the appearance's skin, followed live
app.application {
  title = "Settings", app_id = "dev.morf.Settings", width = 980, height = 660,
  minimum_width = 340, minimum_height = 480,
  build = function(win) return root end,   -- laid out at win.width x win.height
}
```

The window decorates itself: edges that resize (`start_system_resize`) and,
from `widgets.header_bar { window = win, title, subtitle, start,
["end"] }` (`lib.kit.widgets`), a bar whose empty part moves the window
and whose controls minimize, maximize and close it. It follows what the
compositor says of it (`win:state()`, `win:capabilities()`): the maximize
button and a double press on the bar toggle the state it gave, its glyph
turns to restore while maximized, a button for what the compositor cannot
do is hidden, and a right press on the bar opens the compositor's window
menu. A floating window wears the skin's frame round it (`Window.size`,
`{ margin, grip }`; the default kit's 20 and 8): the `shadow` slot under
it, the `frame` slot's edge over it, its corners rounded to the
`window_radius` token and its content cut to them (in grid steps where
the skin's `corner` kind is not `round`); a side that is maximized, fullscreen or tiled
loses its frame, its resize edge and the round of its corners
(`app.corners(win)` reads them, `{ top_left, top_right, bottom_right,
bottom_left }`). `build(win)` lays out inside the frame: its `win.width`
and `win.height` are the window's, and overlays and dialogs keep inside it
too. `app.states(win)`, `app.capabilities(win)` and `app.frame(win)`
read the compositor's word on any window (empty for one that is no
toplevel), and `app.free(states, side)` says whether a side is free. The
skin draws all of it in its `Window` slots, the contract's
`windows.chrome` (morf-kit's `slots("Window")`): `shadow`, `frame`,
`header_bar`, `title_button` (`spec.name`), `resize_edge` (`spec.edge`),
and the grounds of a `dialog`, `popover`, `menu`, `tooltip` and
`dropdown_list`. The Shell widgets
(`widgets.application_window`, `toolbar_view`, `navigation_split_view`,
`overlay_split_view`, ...) arrange the header bar, sidebar, content,
inspector, bottom bar, banner and toasts and adapt at their
`breakpoints`: under the first the sidebar becomes a drawer (F9 or Ctrl+B
opens it, Escape or a press outside shuts it; its leading edge bows as
it slides, a distance-field mask flattening as it lands), under the last the
inspector hides; F6 walks the regions, which are landmarks to a screen
reader. A breakpoint is a width or a condition in libadwaita's syntax
(`"max-width: 500sp"`, `"min-aspect-ratio: 4/3"`, joined by `and` and
`or`); the last that matches applies. `app.window { breakpoints = { {
condition = "max-width: 600px", set = { { node, "visible", false } } } } }`
applies setters on the window's size and reverts them when it no longer
matches. `app.rect_in(node, root)` is where `node` is drawn, as `{ x, y,
width, height }` from the top left of `root`, both in one of the kit's
windows (nil until they are laid out). `widgets.breakpoint_bin`, `clamp`, `multi_layout_view`,
`wrap_box` and `clamp_scrollable` do the same on a container
(`lib.kit.archetypes.adaptive`). `app.is_app()` says whether `morf app`
is running it. `app.init(options)` installs the kit as `app.kit` does
(adw_init), and `app.is_initialized()` says whether one is installed;
`lib.kit.adwaita.major_version()`, `minor_version()` and
`micro_version()` give the libadwaita release the kit follows.
`examples/apps/settings/app.lua` and `examples/apps/editor/app.lua` are
complete ones.

### The default look

`lib.kit.skins.default` is the `base` skin package made a whole kit --
every token of the contract (libadwaita's named colours, type classes,
radii and springs), a drawing for every archetype and display widget -- so
an application needs no skin of its own: `make { variant = "dark" | "light" |
"high_contrast", reduced_motion }`, following the desktop's colour scheme,
contrast and motion preferences when not told (`MORF_KIT_VARIANT`
overrides for a run). `morf::testing::check_kit("default")` checks it
against the contract. `lib.kit.tokens` reads the current kit's tokens from anywhere:

```lua
local ui = require("morf.ui")
local tokens = require("lib.kit.tokens")
local widgets = require("lib.kit.widgets")

ui.Rect {
  width = 320, height = 120, radius = tokens.shape("card_radius"), color = tokens.color("card_bg"),
  widgets.label { x = 16, y = 16, text = "Now playing", variant = "heading" },
  widgets.label { x = 16, y = 44, text = "Side A", variant = "caption dim" },
}
```

`tokens.kit()` is the kit itself. `lib.kit.draw` hands what is built the
same in every skin -- the composites, the archetypes, an application's own
plates -- the kit's drawing helpers (*Surfaces*): `surface`, `region`,
`surface_of`, `corner`, `box`, `edged`, `flat` and `clip`, each drawing
with the kit in use as it is called, so a plate built again after a skin
switch is cut as the new skin cuts. `draw.pill()` is the size class what
is round-ended or round is cut at: `full`, `small` when the skin's
`shape.pill` is `cut`, `none` when it is `square`.

```lua
local tokens = require("lib.kit.tokens")
local draw = require("lib.kit.draw")
local widgets = require("lib.kit.widgets")

draw.surface {
  width = 320, height = 120, size = "large", fill = tokens.color("card_bg"),
  border = { width = 1, color = tokens.color("border") },
  widgets.label { x = 16, y = 16, text = "Now playing", variant = "heading" },
  draw.surface { x = 16, y = 52, width = 48, height = 20, size = draw.pill(), fill = tokens.color("accent_bg") },
}
```

`make` also takes `tokens` (a tokens table in place of the default one; its
`finish(palette, accent_bg, style)` derives what the palette leaves out)
and `extend` (skin files run after the default ones, each
`function(S, theme, draw)`). A skin fades a palette colour with
`draw.fade(color, a)`, which scales the colour's own alpha, so a palette
may hold translucent inks.

`lib.kit.skins.adwaita` is such a kit, with libadwaita 1.10's stylesheet
values as its tokens:

- the light, dark and high-contrast palettes, with translucent inks;
- the standalone accent and status tones, derived in Oklab;
- the radii: 9 for buttons and entries, 12 for cards, 15 for windows and
  popovers, 18 for alerts;
- the type scale from an 11 pt body;
- control, header bar and row heights of 34, 47 and 50 px.

Both draw in Adwaita Sans. The Nix package and the development shell put
it on `MORF_FONT_PATH`, so it is there on machines that lack it.

Its `blend = "srgb"`, which `lib.kit.app` windows take, mixes those inks
as GTK does. `morf::testing::check_kit("adwaita")` checks it, and
`examples/apps/adwaita` (`cargo run -p morf --example gallery`) is a gallery
after the Adwaita Demo.

What moves between places moves as a liquid (the skins'
`draw.liquid`). A selection's plate -- a toggle group's, a view
switcher's, a sidebar's --, the hover a menu or a boxed list runs from row
to row, and a switch's knob are each one distance field
of three boxes: the moving body, and a cup at each end. The body pulls out
of the place it leaves like a drop, thins as it stretches, and pools into
the place it lands; at rest it is a plain box. A scale's knob squashes
and stretches with its own speed and swells a little while it is held. An
avatar's initials are letters of one distance field: given a new name,
each morphs into its new letter as they slide to their places, and a
spin button's value does the same as it steps, digit by digit from the
end. A toast rises out of the
window's bottom edge the same way: its pill and a strip under the edge
are one field, and their seam lets go once the toast is up. A dialog
pours out of the button that opened it: its ground travels from the
button's box to its own as one field with a mouth left on the button, the
content shows once it has landed, and closed it drains back the way it
came. Opened with no press (a shortcut), it swells from its middle. A
spinner's arc is liquid too: a thread with a drop at its head, which runs
ahead and is followed by the tail. Drawn out, the thread is thin; gathered,
it is short and fat. With motion reduced it is a still arc. A text
field's focus ring is one field too: the well's outline, cut by a disc
that grows from the caret, so the accent runs round the edge both ways
from where the click landed and drains back to it when focus leaves. A
tooltip buds off what it tells of: it swells out through a short neck,
which lets go once it is out. A view stack's new page pours over the old
one from the side it comes from. It shows through a mask of drops melted
into one front with an accent rim, and the old page shows only past the
front. A navigation view's pushed page slides in behind a meniscus: its
edge bulges ahead in the middle and flattens as it lands, with a shadow
along the curve. The page under it darkens and shows only past that
edge; a pop runs the same front back out. The hover of a sidebar, a
toggle group, a view switcher and an emoji grid runs from entry to entry
like a menu's. A button's press pours
out from where it went down until it fills the button, and fades as it is
let go. A busy
progress bar (`pulse`) runs a slug of liquid to and fro.
It draws out as it sets off, gathers against the end, and trails a drop
on a thread that runs back in as it stops.

An `avatar` takes AdwAvatar's colour from its `text` (one of fourteen
gradients, picked by a hash of the name) and shows the initials. Without
them it shows `icon_name`, and `custom_image` (a file or a node) replaces
both. `image` and `status_page` take a `paintable` node in place of an
icon; `widgets.spinner_paintable { size }` is a spinner made for one.

### Accessibility

A screen reader is told a tree of the shown nodes that mean something:
every node with an `accessible_role`, every `Text` with text (a
`"label"`), every `TextInput` (a `"text_field"`), and every `MouseArea`
Tab reaches (a `"button"` unless it says otherwise). The boxes between
them are left out, and so is a subtree under `accessible_hidden = true`.

<!-- morf-check: skip: elided with ...; shows the accessible property shape only -->
```lua
ui.MouseArea { accessible_role = "switch", accessible_name = "Wi-Fi",
  accessible_description = "Off while flying",
  accessible = { checked = function() return on:get() end },
  on_accessible_action = function(action, value) ... end,
  ... }
```

| property | |
|----------|---|
| `accessible_role` | what the node is: `button`, `toggle_button`, `check_box`, `radio_button`, `switch`, `link`, `menu_item`, `slider`, `spin_button`, `progress`, `tab_list`, `tab`, `tab_panel`, `list_box`, `list_box_option`, `list`, `list_item`, `grid`, `grid_cell`, `tree`, `tree_item`, `table`, `row`, `cell`, `text_field`, `password_text`, `search_field`, `dialog`, `alert_dialog`, `alert`, `status`, `tooltip`, `menu`, `group`, `label`, `heading`, `image`, and the landmarks `navigation`, `main`, `complementary`, `region`, `banner`, `search`, `log`, ... (`morf_scene::ACCESSIBLE_ROLES` lists them all) |
| `accessible_name` | what it is called; a button, tab, label or list item with none is named by the text under it, a field by its `placeholder` |
| `accessible_description` | a longer word on it |
| `accessible` | a table of the rest: `value` (a number or text), `minimum`, `maximum`, `step`, `checked` (`true`, `false`, `"mixed"`), `expanded`, `selected`, `disabled`, `pressed`, `read_only`, `modal`, `orientation`, `placeholder`, `level` |
| `accessible_hidden` | leaves the node and everything under it out |

A control's children are presentational: a button, a slider or a field is
read as one thing, and what is under it is not offered separately. A
range's text is its reading, so a slider is never named by it: name it.

What a screen reader asks -- `"click"`, `"focus"`, `"increment"`,
`"decrement"`, `"expand"`, `"collapse"`, `"set_value"` (with the value) --
goes to the node's `on_accessible_action(action, value)` first; returning
anything but `false` ends it. Otherwise it is the key a keyboard user
would press, with focus given to the node: Space, Up, Down, Right, Left.
Every kit control (`lib.kit.control`) sets its role from its archetype and
widget, its name from its `label`, `title` or `placeholder` (or the
`accessible_name` given), its states from its live state, and takes a
slider's or a field's value directly.

On Linux the tree goes to AT-SPI through AccessKit, one window per surface
(the `a11y` feature of `morf`, on by default). Nothing is built until a
screen reader asks: an adapter waits on the accessibility bus, and only
once it is wanted does each turn of the loop rebuild the tree -- when the
scene has changed, or at most four times a second for layout alone -- and
send the nodes that changed. `MORF_DEBUG=no_a11y` turns it off for a run.

`except = { node, ... }` names more nodes a press on which is not outside
-- the other controls that open it. `morf.overlay.track(node, options)`
gives a node the layer's behaviour where it already stands -- a drawer, a
panel a layout placed itself: the stack, Escape, focus in and back, and a
press anywhere else on its surface closing it, for which the engine puts a
catcher behind everything on that surface while it is open (refused
where that root is a Row, Column or Grid, which places it). A press is
outside by where it lands, not by what it hits: empty space inside the
node is inside. Its `on_close(reason)` shuts it; `morf.overlay.close(node)`
ends the tracking. `lib.kit.archetypes.popup` builds menus, dialogs, tooltips and
toasts on both, and `popup.track` is how a shell's drawers become popups.

### Entering

`enter = { opacity = 0, translate_x = 32 }` on any node is where its
first frame starts. The behaviors carry it from there to the declared
values; a property with no behavior simply arrives. This is the one way
creation animates.

```lua
ui.Rect {
  opacity = 1, translate_x = 0,
  enter = { opacity = 0, translate_x = 32 },
  behavior = { opacity = { duration = 220 }, translate_x = { kind = "spring", stiffness = 260 } },
}
```

`enter` may time itself instead: with a `duration` (and an `easing` and a
`delay`, as a behavior has) every property it names travels to its
declared value on that timing, whatever the node's behaviors say.

### Leaving

`exit = { opacity = 0, scale = 0.9, y = 10, duration = 200, easing =
"in_cubic" }` on any node is how it leaves. When whatever holds it lets go
-- a `Loader` turning inactive, its `Repeater` row removed from the model,
`ui.destroy(node)` -- the node is not removed. It stays in the tree and is
drawn as it animates to those values, and only when the animation ends is
it removed, `on_destroyed` hooks and all. While it leaves it is out of the
layout: its parent is sized and packed without it, so what it was pushing
closes up at once, and it keeps the box it had relative to its parent
(moved by whatever the exit does to its `x` and `y`, so `y = 10` drops it
ten pixels from where it sat in a column). It takes no input. `duration`
is 200 when not given; `delay` waits first; any property that animates can
be named, the rest are simply set as it starts to leave.

Put back before it has gone -- the `Loader` turns active again, the same
row (an equal value) returns to the model, `ui.reparent` puts it
somewhere -- the node is taken back rather than built anew: it rejoins
the layout and every property its exit moved animates back to where it
was aimed, on the exit's timing. `ui.destroy(node, true)` removes at once,
exit or not. A node held by a `core.retainable` lock stays until both the
lock and its exit let go. A reload drops the old runtime, exits and all.

```lua
ui.Repeater {
  model = notifications,
  delegate = function(n)
    return ui.Rect {
      width = 300, height = 64, radius = 14,
      enter = { opacity = 0, translate_x = 40, duration = 260, easing = "out_cubic" },
      exit = { opacity = 0, scale = 0.9, y = 10, duration = 240, easing = "in_cubic" },
      ui.Text { x = 16, y = 12, text = n.title },
    }
  end,
}
```

See `examples/demos/motion/exit.lua`.

### Hover and press

`on_pressed(surface_x, surface_y, local_x, local_y, button, modifiers)`
and `on_released` and `on_clicked` the same: `button` is `left`, `right`,
`middle`, `back` or `forward` (nil from a touch), `modifiers` what the
keyboard holds, `"shift"`, `"ctrl+alt"` or `""`. `on_dragged`,
`on_drag_started` and `on_position_changed` (the pointer moving over the
area) are told `(surface_x, surface_y, delta_x, delta_y, local_x,
local_y, modifiers)`. A Shift-click extends a selection, a Ctrl-click
toggles one, a Shift-drag holds to an axis: the modifiers come with the
event, as they were when it happened. Tests press with them:
`test.click(x, y, { modifiers = "shift" })`, and `test.press`,
`test.drag` and `test.wheel` take the same option.

A `MouseArea` keeps `hovered` (the pointer is over it, and it is the
topmost area there) and `pressed` (a button or a touch went down on it and
has not come up), both read-only. A compositor that takes the pointer
mid-press (a drag out with `morf.drag.start`, a window move or resize)
keeps its release: the press ends when the pointer leaves, with
`on_released` and `on_drag_finished` and no click. A binding follows them like any other
property, so hover needs no signal and no `on_entered`:

```lua
local area = ui.MouseArea { anchors = { fill = true } }
ui.Rect { color = function() return area.pressed and "#444" or area.hovered and "#333" or "#222" end }
```

Every node, of any kind, has `contains_pointer`, also read-only: the
pointer is inside the node's box, whatever is drawn over it. `hovered` is
one area at a time; `contains_pointer` is "the pointer is somewhere on this
panel", buttons and all, which is what a panel that shuts when the pointer
leaves it asks (Qt's `HoverHandler`, or `containsMouse` with propagation;
a `MouseArea`'s own `contains_pointer` is the hover that looks through
what is above it).

```lua
local panel = ui.Rect { width = 400, height = 300,
  ui.MouseArea { anchors = { fill = true } },   -- takes the pointer here
  ui.MouseArea { x = 20, y = 20, width = 80, height = 32 },
}
morf.effect("panel.leave", function()
  if not panel.contains_pointer then close() end
end)
```

- The box is the node's laid-out rectangle taken through every transform
  above it and its own, animated values and a `stretch` included, and cut
  by every ancestor that clips. A hidden or leaving node, and a node used
  as a mask, contains nothing; a disabled one is still where it is drawn.
- It follows the pointer the compositor sends. A surface hears the pointer
  only over its input region -- its `MouseArea`s (and text inputs,
  terminals, drop areas, links), or the `input_regions` it set -- so a
  panel the pointer should be seen on needs an area under it, as above.
  Off the region, or off the surface, it is false. Touch is not the
  pointer.
- It changes when the pointer moves, enters or leaves, as `hovered` does:
  a panel sliding under a pointer that stays still is seen at the next
  motion. A node read for the first time is answered at the end of that
  turn, where the pointer is then.
- It costs nothing for a node nobody reads: reading it once enrols the
  node, and only enrolled nodes are tested, once per pointer motion. A
  binding reading it re-runs only when it turns.

### The wheel

`on_wheel(surface_x, surface_y, pixel_x, pixel_y, step_x, step_y,
local_x, local_y, modifiers)` runs for a wheel turn or a touchpad scroll;
`modifiers` is what is held, as `"ctrl+shift"` (Ctrl with the wheel
zooms, by custom). The wheel
bubbles: it goes to the topmost `MouseArea` under the pointer that has an
`on_wheel`, passing over any that have none, so a switch or a button on a
scrolling page does not swallow the page's scroll. A `Flickable` under the
pointer scrolls itself — `content_x`/`content_y` move by the pixel delta,
kept between zero and how far its children reach past its viewport — and
one with nothing to scroll that way lets the wheel on to what is beneath
it.

### Hit by a shape

A `MouseArea` is hit where its box is unless it is hit by a field:
`hit_shape` names an `Sdf` (its first layer) or one `SdfShape` of a field.
A press, a hover, a touch or a wheel turn then lands on the area only
where that layer covers -- its fill, or the band its outline paints when
it draws an outline and no fill -- and goes on to what is beneath it
elsewhere. The surface's input region takes the same shape, cut into
whole pixels at the output's scale as `morf.window.region` is.

| property | on | what it says |
|---|---|---|
| `hit` | `MouseArea` | `"auto"` (the default): the `hit_shape` field when there is one, else the box; `"box"`: always the box; `"shape"`: `hit_shape`, or else the first field drawn within the area and not within another area |
| `hit_shape` | `MouseArea` | an `Sdf` or an `SdfShape`, or `nil` |
| `hit` | `SdfShape` | `"auto"` (the default): counted only as an area's hit layer, as its fill or, drawing only an outline, its outline's band; `"fill"` or `"stroke"`: counted as its fill or as its band, and for every area hit by its field, joined by its `operation` (a subtracted layer is a hole in the hit) while its `opacity` is above 0 |

```lua
local ui = require("morf.ui")
local plate = ui.SdfShape { shape = "hexagon", anchors = { fill = true } }
local button = ui.MouseArea { width = 80, height = 80, on_clicked = function() end,
  ui.Sdf { anchors = { fill = true }, fill_color = "#334155", plate } }
button.hit_shape = plate
```

- The box is asked first and the field second, measured on the CPU by the
  twin culling uses: corner kinds, steps and mixes, seams, polygons,
  noise, copies, transforms and the `edge` grid, as drawn.
- A registered shape (`ui.sdf_shape`) is measured at the press by its own
  function, or, written in WGSL, by its `cpu` twin, and as its box without
  one; the input region counts it as its box.
- A hidden field, one not laid out and a layer that is gone are no shape:
  the area is hit by its box.
- A control made by `lib.kit.control` whose ground is a `draw.surface` is
  hit by the surface's plate (`hit = "fill"`), so a chamfered, stepped
  or pointed control is not pressed off its corners; `hit = "box"` in the
  control's spec keeps its box. A check button keeps it unless told
  otherwise: its label takes a press as its box does.

### Cursors

`cursor = "pointer"` on a `MouseArea` is the pointer's shape while it is
over the area, drawn by the compositor from its own theme. The names are
the cursor-shape protocol's: `default`, `pointer`, `text`, `grab`,
`grabbing`, `move`, `not_allowed`, `crosshair`, `ew_resize`, and the
rest, spelled with underscores.

### Drops and the clipboard

A `DropArea` is where a drag from another application can land. `keys`
lists what it takes, best first: exact types, `image/*`, `*`, or the
shorthands `text`, `image` and `files` (a `text/uri-list`); empty takes
anything. It is hit-tested like a `MouseArea` but separately from one, so a
button painted over it neither blocks a drag nor is blocked by it.

```lua
ui.DropArea {
  anchors = { fill = true },
  keys = { "files", "text" },
  on_entered = function(info) end,   -- info.mime_types, info.accepted (nil: refused), info.x, info.y
  on_moved = function(x, y) end,     -- local, then surface coordinates
  on_exited = function() end,        -- also after a drop, so a highlight clears in one place
  on_dropped = function(drop)        -- drop.uris, drop.paths, drop.text already fetched
    drop:read("image/png", function(bytes, err) end)  -- anything else, inside this handler
  end,
}
```

`morf.drag.start { text =, uris =, paths =, data = { [mime] = bytes } }`
from an `on_pressed` or `on_drag_started` handler drags out of the shell;
its optional second argument is told `true` if the drag was dropped.

`morf.clipboard.watch(function(offer) end)` hears every copy, whether or
not the shell has focus, through data control (`ext-data-control-v1`, or
`zwlr-data-control-v1`); pass `{ primary = true }` for middle-click
selections too. `offer.mime_types` says what is on offer and nothing is
read until `offer:read(mime, function(bytes, err) end)` — `mime` may be
`text` or `image` for the best of either. `morf.clipboard.set(data, mime)`
owns the clipboard (`{ mime =, primary = true }` for options; no type means
text), and `morf.clipboard.supported()` says whether data control is there
once the shell has connected. `examples/demos/desktop/clipboard-history.lua` is all of
it together.

### Window size and closing

A popup or floating window is drawn at the size the compositor configures
it to, which is not always the size it asked for: a tiling compositor fills
a tile, a person drags an edge. Its root is laid out at that size, and
`win.width` / `win.height` read it — the asked-for size until the first
configure — so a binding follows every resize. `on_resize(width, height)`
hears the same change. A popup's `win.x` / `win.y` read where the
compositor put it, its top left from its parent's, once it has flipped or
slid to stay on screen. A popup hangs from a floating window, a layer
surface or another popup (`parent`, or its `anchor.window`).

A compositor's close button or keybinding asks a floating window to close.
`on_close_requested` hears the request, and the window is hidden unless it
returns `false`. `on_closed` runs once a popup or floating window is off
screen, whatever took it there: a close request, `win:close()`, a hidden
parent, a dismissed popup. Each may be given in the constructor's table or
set later with the method of the same name; `nil` clears it.

`win:close()` only hides a window; it can be opened again. `win:destroy()`
ends it for good, for a popup, a floating window or a layer surface alike:
the surface is torn down, its root and everything under it are removed as
`ui.destroy` removes a node (their `on_destroyed` hooks run, a terminal in
it is hung up), and `on_closed` runs once if the window was on screen — not
again if it was already closed. After that every method on the handle
raises `window destroyed`; a second `destroy()` does nothing. A window made
per use — a dialog, a terminal — is destroyed when done with instead of
being kept hidden in a pool. A child window hanging off a destroyed parent
is not destroyed with it, but with no parent it is never shown.

```lua
local dialog = morf.window.toplevel {
  root = build_dialog(), width = 420, height = 200, visible = true,
  on_closed = function() dialog:destroy() end,   -- closed by the compositor
}
```

Every surface also hears the keyboard and the pointer come and go:
`on_focus_changed(focused)` when the keyboard comes to it or leaves it (a
click on another window or surface takes it away from one with
`keyboard_focus = "on_demand"`), and `on_pointer_changed(inside)` when the
pointer comes over it or leaves it. Popups, floating windows and layer
surfaces (`morf.window.layer`) take them in the constructor's table or by
method; the shell's own surface takes them as `morf.surface.on_focus_changed`
and `morf.surface.on_pointer_changed` (assign `nil` to stop). An arrange
mode that should end on a click elsewhere:

```lua
morf.surface.keyboard_focus = "on_demand"
morf.surface.on_focus_changed = function(focused)
  if not focused then arranging:set(false) end
end
```

```lua
local root = ui.Item {}
local win = morf.window.toplevel {
  root = root, width = 900, height = 640, title = "Settings",
  on_resize = function(w, h) wide:set(w >= 1200) end,
}
win:on_close_requested(function()
  if dirty:get() then confirm:set(true); return false end
end)
ui.reparent(ui.Grid { columns = function() return win.width // 280 end }, root)
```

### Window states

A floating window's states are the compositor's to give. `win:state()`
reads the last ones it configured: `maximized`, `fullscreen`, `activated`
(it holds the keyboard), `suspended` (shown nowhere), `tiled_left`,
`tiled_right`, `tiled_top`, `tiled_bottom`, and `tiled` (any edge) and
`floating` (no edge laid against anything) made from them.
`win:capabilities()` reads what the compositor lets the window do:
`window_menu`, `maximize`, `fullscreen`, `minimize`, all true until it
says otherwise. Both are live: a binding that reads them follows every
change, and `on_state_changed(state)` hears it, `state.capabilities` in
it.

`win:maximized(on)` and `win:fullscreen(on)` ask; read without an
argument, or as either call's result, they say what the compositor gave,
so a request it refuses -- or one it cannot honour -- reads as unchanged,
and a window it maximized on its own reads maximized. Until the first
configure they read what was asked. `win:show_window_menu(x, y)` opens
the compositor's window menu at a point on the window and says whether it
could.

`frame = { margin = 16, grip = 6 }` (or `left`, `top`, `right`,
`bottom` apart) gives the window room round itself for a shadow: the
surface grows by it, the compositor is told the window is the part inside,
and the pointer is taken only `grip` px into it, to resize. An edge the
window fills or is tiled against shows none of it, and `win:frame()` says
what shows now (`left`, `top`, `right`, `bottom`, `grip`), live; given a
table it asks for another first. The root is laid out at the surface's
size, frame included.

## 7. What makes a frame

- A property write that lands on a new value marks the surface dirty.
- Anything but transforms, opacity, colours, radii and blur also marks the
  *layout* dirty; the next paint re-lays the whole surface (a `Flex` or
  `Grid` subtree through Taffy, a `Layout` through your functions).
  Animate `translate_x` rather than `x` when only the picture moves.
- Bindings run on invalidation, never per frame. Animations run in Rust
  per frame and run no Lua but `on_finished`.
- A handler gets 100k Lua instructions; effects share a frame budget of
  1M. Exhaustion is logged, not fatal.
- A terminal's program writing is a frame only when it changed the screen,
  and the frame repaints the rows it changed.

### How much Lua may run at once

Every piece of Lua runs on a budget of VM instructions, so a loop that
never ends stops the piece it is in, not the shell. The budgets:

| what | default | `MORF_LIMITS` key |
|------|---------|-------------------|
| the configuration file itself | 50 000 000 | `load` |
| one module (`require`) | 20 000 000 | `module` |
| one view delegate (a row, a panel built on demand) | 20 000 000 | `delegate` |
| one handler, binding or effect | 1 000 000 | `handler` |
| every effect of one pass together | 8 000 000 | `frame` |

Building is loading's kind of work and gets loading's room; a handler
answers something and must be quick. A handler that runs out stops with
"Lua handler fuel exhausted after N instructions"; do heavy work in
pieces (`morf.time.timer(1, ...)`) or off the loop. `MORF_LIMITS` takes
comma-separated `key=N` (`MORF_LIMITS=module=40000000,handler=2000000`).
`morf.fuel()` gives the instructions this process has run so far, so
the difference across a piece of work is what it costs against these
budgets:

```lua
local morf = require("morf")
local ui = require("morf.ui")
local before = morf.fuel()
local node = ui.Item { width = 10, height = 10 }
morf.log("info", "an item costs", morf.fuel() - before, "instructions")
ui.destroy(node, true)
```

### What things cost

Measured on the machine this repository is built on (Intel Core
i7-11800H), release build, with luna's native tier off and on (the `jit`
Cargo feature; `MORF_JIT=off` switches a jit build back to the
interpreter). The VM figures come from
`cargo test --release -p morf-lua --lib [--features jit] bench_vm -- --ignored --nocapture`.

| what | interpreter | native tier |
|---|---|---|
| a pure Lua loop, 10 000 iterations (numbers and a table) | 1241 µs | 833 µs |
| a host-to-Lua call (an IPC verb that returns) | 0.68 µs | 0.78 µs |
| one binding re-run by a signal change (1000 of them per change) | 6.3 µs | 6.8 µs |
| a 64-row table written to a signal | 78 µs | 71 µs |
| one node built with three bindings (200 per build) | 16.2 µs | 16.6 µs |

The native tier compiles loops, arithmetic and table access; calls,
metamethods and coroutines still run through the interpreter, so only the
pure loop gains. A binding's cost is almost all the flush around it --
dependency bookkeeping, entering the VM, converting values -- not its few
instructions: a thousand bindings re-running is about a third of a 60 Hz
frame.

caelestia (Tsugumori) at 3840x2160 in the sealed sandbox, CPU time per
painted frame under `MORF_LOG=frame`:

| phase | interpreter, median / p90 | native tier, median / p90 |
|---|---|---|
| opening the dashboard | 19.2 / 26.9 ms | 18.9 / 25.7 ms |
| the media tab, a player on | 21.6 / 28.5 ms | 20.4 / 26.6 ms |
| the performance tab | 24.1 / 32.6 ms | 24.1 / 32.3 ms |

About a tenth of the shell's Lua instructions ran native. A frame there
is layout and painting, not Lua: the native tier changes it by a few per
cent. `MORF_LOG=jit` prints the native tier's counters every ten
seconds.

### Compiled bindings: measured, not built

Compiling simple bindings -- property reads, arithmetic, conditionals over
signals -- to a native form that runs without entering Lua was planned
for when binding evaluation shows up next to rendering. It does not:

- a binding's own instructions are a small part of what it costs. Of the
  6.3 µs a re-run takes (above), most is the flush around it: finding what
  depends on the signal, entering the VM, converting the value, writing
  the property and marking what it dirties. A compiled expression still
  needs all of that but the middle step;
- caelestia (Tsugumori) at 3840x2160 in the sealed sandbox, opening and
  closing the dashboard under `MORF_PROFILE=frame_split,lua`: of the
  frames over 16 ms (148 of them, median 18.6 ms), rendering took 74 % of
  the time and layout 4 %; every binding and effect that ran in the whole
  run took about 0.2 s of its 4.5 s of frame time -- under 5 %, so at best
  that much would be won, before the bookkeeping that stays.

So the work goes where the time is -- painting (cached path textures,
transforms of static drawings, fewer layers) and layout -- and binding
evaluation stays in Lua. Should a configuration's profile ever show
bindings past a fifth of its frames, this is where to look again.

### What wakes a shell

An idle shell sleeps until something happens, with no poll of its own: the
compositor sending an event, a service thread ringing the loop (a D-Bus
signal or reply, a child's output, an HTTP answer, a decoded image, a
command over IPC), or the first thing that comes due on the clock — a
`morf.time.timer` or running `ui.Timer`, a caret blink, the next frame of a
moving picture, a D-Bus call's `timeout_ms`, and the clock at the finest
grain a binding reads. Motion runs on the compositor's frame callbacks;
only when a surface gets none (a hidden window in a nested compositor)
does the wall clock tick it instead.

A turn woken only by frame callbacks -- no input, no command over IPC, no
service thread ringing -- ticks the motion and paints first, and runs the
desktop's news, the clock, due timers and service results, and the effect
flush after them, once the frame is out; whatever they change is drawn on
the next frame. Any other turn runs them before it paints. A handler that
takes longer than a refresh still holds the frame after it: Lua runs on the
output's own thread.

Two variables, `MORF_LOG` and `MORF_PROFILE` (each a comma list), look
inside a running output's loop, each
printed on stderr:

| Variable | Prints |
|---|---|
| `MORF_LOG=wake` | every wake and its cause: `compositor`, `wake fd` (a service thread), or `deadline: timer`, `caret`, `image`, `dbus-timeout`, `terminal`, `tray-retry`, `clock-seconds`, `clock-minutes`, `clock-hours`, `fallback`, `pending` (the last turn left work), with how long it slept; each timer as it fires, named by the `file:line` that made it (`ui.Timer at …` for a node); and, every two seconds while anything animates, what is moving (`path.property`, marked `(loops)` when it never ends) and the frame accounting since the last report: how many frames, how many ran late or past 2.4x the refresh interval, which stage held each of those (`services`, `handlers`, `flush`, `motion`, `layout`, `paint`, or `waiting` when none did), and the time each stage was charged |
| `MORF_LOG=frame` | every painted frame and what it cost |
| `MORF_PROFILE=frame_split[=N]` | splits any frame over N ms (16) into layout, render and the rest; `render_split[=N]` the render over N ms (50) into its steps |
| `MORF_PROFILE=slow=N` | any stage of a turn that held the output longer than N ms (default 150) |
| `MORF_PROFILE=lua` | with each slow stage, whose work filled it (below) |

Loop, wake and frame-summary lines start with `[12345.678]`: milliseconds
on the monotonic clock (`CLOCK_MONOTONIC`, Python's `time.monotonic()`), so
a log can be lined up with a screen recording or another process's log.

`MORF_PROFILE=lua` names what a slow stage spent its time on, the costliest
first, each with its own time (what it ran itself), its total (with what
it called), and how often it ran:

```
[3302451.528] morf: output DP-1: services, timers and callbacks took 74 ms
      10.98 ms own   69.51 ms total    1x  loader build … > ClipRect > Item > Loader (bar.island:359)
       9.20 ms own   20.34 ms total  251x  construct ui.Rect
       4.12 ms own    4.12 ms total   42x  binding Rect.color (bar.controls.calendar_card:153)
     126.46 ms own  126.46 ms total    1x  handler services.stats:44
```

A `binding` is named by the node path and property it drives, an `effect`
by the name `morf.effect` gave it, a `handler` (a timer, a callback, a
click) by the `file:line` of its function; a `timer`, `loader build`,
`ipc` verb or `construct ui.X` holds whatever ran inside it. `blocking
D-Bus call`, `get` and `set` are the synchronous `morf.dbus` calls -- a
turn that waits on the bus says so. `engine: …` is the engine's own
bookkeeping between them. Off, it costs nothing.

`MORF_PROFILE=render_split` also reports individual slow image preparations: source
probing, decoding, GPU upload, animation work and texture-cache maintenance.
These use its threshold (50 ms by default). Image source
labels are bounded to 96 characters and escaped; inline SVG/data payloads are
represented only by their byte length. These detail lines accompany the
timestamped frame summaries. They measure CPU stages, not GPU completion.

A shell that wakes more than it should says why under `MORF_LOG=wake`:
a `clock-seconds` every second is a binding reading `morf.time.clock` where
the minute clock would do, a `timer` is a timer still running.

### What a frame costs the GPU

A frame repaints what changed and hands the compositor only that. On
Wayland the renderer presents through buffers of its own (dmabufs it
attaches and commits itself), each of which remembers the frame it last
showed: a buffer coming back into use is brought up to date by copying
only what changed while the compositor held it, and the commit declares
only the frame's damage. A clock ticking on a 4K screen costs a tenth of a
millisecond of GPU time, not the full-screen copy a swapchain needs every
frame. When the device or the compositor cannot (no dmabuf export, no
`zwp_linux_dmabuf_v1`, no common modifier, GLES) it presents through a
swapchain as before.

Fields drawn by the same pipeline share one draw call whenever nothing
drawn between them overlaps them, whether or not they are neighbours in the
list: a list of 200 rows, each a field with a plate, a state layer and a
focus ring and an avatar over it, takes seven draw calls.

| Variable | Does |
|---|---|
| `MORF_PROFILE=gpu` | writes GPU timestamps between a frame's stages and prints them: offscreen layers, the surface pass, the copy onto what is presented; with the pixels the damage made the commands shade, the heaviest of them, and how many draw calls and pipeline changes the frame issued. Each frame waits for its timestamps, so only for measuring. The stages are wall time on the GPU, so a GPU the compositor keeps busy inflates them; the smallest of many frames is the frame's own cost |
| `MORF_LOG=gpu_wait` | waits for each frame on the GPU and prints how long it took from submission: mostly time queued behind other clients' work on a busy GPU |
| `MORF_LOG=present` | each frame's buffer, how many the compositor held, how long getting one took, what was copied into it, and every commit and release |
| `MORF_PRESENT=swapchain` | presents through the swapchain instead (`MORF_PRESENT=mode=fifo\|mailbox\|immediate` picks its mode) |
| `MORF_PRESENT=buffers=N` | how many buffers of its own a surface uses at most (default 4) |
| `MORF_PRESENT=wait_ms=N` | how long a frame waits for the compositor to give a buffer back before it is skipped (default 250); a skipped frame's changes go with the next one |
| `MORF_DEPTH=10` | presents deeper than eight bits a channel where the compositor and the GPU both can (see below) |
| `MORF_HDR=1` | presents HDR (scRGB, or PQ; `MORF_HDR=pq` prefers PQ for opaque surfaces) where the compositor can; implies `MORF_DEPTH=10`; `MORF_HDR_WHITE=N` sets SDR white in cd/m² (see below) |

#### Ten-bit output

`MORF_DEPTH=10` draws each surface into half-float targets and presents
it as a deeper format the compositor advertises for `zwp_linux_dmabuf_v1`
(or the swapchain offers) and the GPU can export: `XBGR2101010` for a
surface declared opaque (`morf.surface.opaque = true`), `ABGR16161616F`
for any surface, since ten-bit formats keep only two bits of alpha and a
translucent surface's edges and shadows would come out in four steps.
Where neither is taken it falls back to eight bits, `ARGB8888`, as without
the setting; the log says which was chosen (and `MORF_LOG=gpu` what
the compositor advertised). Gradients stop
banding; nothing else changes. Alone this is precision only: colours are
still sRGB, presented as sRGB. HDR, below, builds on it.

#### HDR output

`MORF_HDR=1` asks for HDR: it implies `MORF_DEPTH=10`, and each surface
presented through morf's own buffers is described to the compositor with
`wp_color_manager_v1` (a parametric image description on the surface's
`wp_color_management_surface_v1`):

| Buffer | Described as | 1.0 of SDR white lands at |
|---|---|---|
| `ABGR16161616F` (any surface, where the compositor takes `ext_linear`) | extended linear over sRGB primaries (scRGB) | 1.0 |
| `XBGR2101010` (opaque surface, without `ext_linear` or with `MORF_HDR=pq`) | PQ (ST 2084) over BT.2020 | the reference white, 203 cd/m² by default |
| `ABGR16161616F` (translucent surface, without `ext_linear`) | PQ as above | the reference white |

scRGB comes first because a compositor anchors its 1.0 at SDR white: the
SDR parts of a frame look exactly as without HDR. PQ is absolute
luminance, and what a compositor makes of it on an SDR output is its own
affair -- Hyprland 0.55 tone-maps it, so SDR white shows at about 220 of
255 and mid-grey at 160 rather than 128, in its screenshots as on screen.
`MORF_HDR=pq` asks for PQ on opaque surfaces anyway.

Through the swapchain (`MORF_PRESENT=swapchain`) the driver owns the
surface's description, so HDR is a colour space the swapchain offers for
the deep format -- `ExtendedSrgbLinear` or `Bt2100Pq` -- chosen the same
way and encoded by the same composite; Mesa's WSI then describes the
surface to the compositor. A swapchain offering neither stays sRGB.

Content is authored as before -- sRGB colours, blended as `morf.surface.blend`
says -- and only the composite at the end of the frame changes: linear
light is taken to BT.2020 primaries, scaled so SDR white sits at the
reference white, and PQ-encoded; or, for scRGB, written as linear light.
SDR content therefore looks as it did. `MORF_HDR_WHITE=N` puts SDR white at
N cd/m² (80 to 1000) where the compositor takes `set_luminances`; without
it, at the 203 cd/m² PQ implies.

What cannot be had falls back, surface by surface, to the plain sRGB
frame: a compositor without colour management (or without PQ and BT.2020),
a swapchain without an HDR colour space, an eight-bit buffer. The log says
once per encoding what the compositor advertised and what each surface
was described as:

```
morf: gpu: hdr asked; wp_color_manager_v1: parametric true, luminances true, pq true, ext_linear true, bt2020 true, srgb true; surface described as PQ over BT.2020, SDR white at 203 cd/m²
```

`morf.capabilities.hdr` says whether the compositor can describe either
encoding, `morf.capabilities.hdr_transfer` which (`"pq"`, `"ext_linear"`,
`"pq,ext_linear"` or `"none"`). Each output's preferred description --
transfer function, primaries, luminances -- is read too (`Backend::output_color` in
`morf-app`).

Brighter than SDR white is asked for per node, with `hdr`: how many times
SDR white the node's `color` shines at its brightest (1 to 100, default 1),
multiplied in linear light. It applies to the node's own `color` -- a
rectangle's fill, a text's glyphs -- once some surface presents HDR, and
is ignored otherwise, so an SDR frame looks as it was written:

```lua
ui.Rect { color = "#ffd27f", hdr = 3 }  -- a highlight three times SDR white
```

It needs linear blending (the default) to keep its headroom: blending in
sRGB clamps each colour to SDR white first.

## 8. Idioms to prefer

- Reach for a container before a coordinate: a `Row` with `align`, a
  `Flex` with `gap`, a `Grid` with tracks, a `Layout` of your own.
- Read `layout_width` instead of recomputing a parent's arithmetic.
- Keep a shape in one `morf.state`, change it in one place, and let
  `when` states and bindings do the reading.
- Keep lists in a model with a key, and let the `Repeater` follow it.
- Keep a palette in a `morf.theme` and derive from it; let
  `morf.prefers` choose the scheme.
- A secret stays a plain local. Signals are named and observable.
- Let processes and sockets call you: `morf.process.run`, `morf.process.spawn`,
  `morf.socket.connect` and `morf.socket.request` (see [IO.md](IO.md)) deliver
  output as it arrives; a timer that polls them costs every idle second.
- Check before you run: `morf check shell.lua` lays out every surface --
  hidden ones too -- and names what failed and where; `morf test` drives
  it with clicks, keys and virtual time ([TESTING.md](TESTING.md)).

## 9. Widgets

The kit is libadwaita's widget set, named after its classes in snake case
(`AdwActionRow` is `action_row`, `GtkScale` is `scale`) with its style
classes as variants (`suggested`, `flat`, `pill`, `boxed_list`, ...). A
widget is three things kept apart: an **archetype**, the behaviour with no
look (a Rust state machine in `crates/engine/morf-kit`: what a press, a
drag or a key does to its state); a **skin**, the look with no behaviour
(Lua, per theme: slot trees drawn from the archetype's live state); and
the **settings** that make a widget what it is (a switch is a checkable
press, a toggle group a selection of one). A theme is a set of tokens and
skins; it contains no interaction code, so every theme's controls behave
the same, take the same keys and tell a screen reader the same things.

Beside the archetypes: **display widgets** take no input (a label, an
image, a progress bar, a box), each drawn by the theme's skin of its
name; **composites** combine archetypes into bigger widgets (a combo row,
a drop-down, a file chooser) shared by every theme; the **shell group**
holds what a desktop shell needs that libadwaita lacks (a notification,
an OSD, a tray item); the **editor group** (the Canvas and Dock
archetypes) is for editor-like applications.

```lua
local widgets = require("lib.kit.widgets")
local apply = widgets.button { label = "Apply", variant = "suggested pill", on_clicked = function() end }
local dark = widgets.switch_row { title = "Dark style", active = true, on_toggled = function(on) end }
local title = widgets.label { text = "Display", variant = "title_2" }
```

### Making a control

```lua
local control = require("lib.kit.control")
local dirty = morf.signal("example.dirty", true)
local node, t, ctl = control.make("Press", "button", {
  label = "Apply", width = 96, height = 34,
  on_clicked = function() end,
  enabled = function() return dirty:get() end,   -- a setting given as a binding follows it
})
```

`control.make(archetype, widget, spec, extra)` makes the archetype, builds
the node (a `MouseArea` whose pointer, focus, keys and wheel go to the
archetype), and asks the current skin for the widget's slots. The
archetype's answers update `t`, a reactive table of its state the skin
reads (`t.hovered`, `t.down`, `t.checked`, `t.visual_position`, ...), and
raise the spec's handlers (`on_clicked`, `on_toggled`, `on_moved`, ...).
Spec fields that are the archetype's settings (`checked`, `value`, `from`,
`mode`, ...) configure it, as bindings when given as functions (a
binding's value then is one of the settings the archetype is made with); node
fields (`id`, `x`, `anchors`, `visible`, ...) go to the node. `extra` takes
the node's own `props`, its `children`, `builders` (slots that build parts
rather than nodes: a list's row delegate) and a `voice` (the node a screen
reader knows the control by). `ctl.send(event, ...)` drives the archetype
directly. Most code uses `lib.kit.widgets` (`widgets.switch { ... }`,
`widgets.scale { ... }`) and the archetype modules in
`lib.kit.archetypes` named under each archetype below.

### Appearance

`lib.kit.appearance` is the person's choice of skin and how it is set,
made once for every morf process: the desktop, each application's windows,
a greeter. It is kept in `$XDG_CONFIG_HOME/morf/appearance.json`, over each
`$XDG_CONFIG_DIRS/morf/appearance.json` (`/etc/xdg`'s for a system's
defaults); every process watches those files, so a change reaches them all
as it is written. `MORF_APPEARANCE` names a file to read in place of the
user's (a greeter has no home of its own), and `MORF_SKIN`, `MORF_SCHEME`
and `MORF_CONTRAST` set those fields for one process. A Rust program fixes
its own process's skin and variant with `App::skin` and `App::variant`
(`Shell` has both too): the configuration finds them in `morf.appearance`,
and they start as this process's override, the variant as the `scheme`
and `contrast` it stands for (`dark`: dark and normal; `high_contrast`:
high).

| field | takes | default |
|---|---|---|
| `skin` | a skin's id | `adwaita` |
| `scheme` | `auto`, `light`, `dark` | `auto` |
| `contrast` | `auto`, `normal`, `high` | `auto` |
| `seed` | the colour a palette grows from, or `""` | `""` |
| `palette_variant` | how it grows (`tonal_spot`, ...) | `tonal_spot` |
| `accent` | `auto` or a named accent (`lib.kit.style.accent_colors`) | `auto` |
| `density` | `compact`, `normal`, `roomy` | `normal` |
| `corners` | a scale on every radius, 0 to 4 | `1` |
| `text_scale` | a scale on every type size, 0.5 to 3 | `1` |
| `font`, `font_file`, `mono` | a face, a font file, a monospace face | `""` |
| `motion` | `calm`, `balanced`, `playful` | `balanced` |
| `speed`, `deform` | a factor on the motion's speed (0.1 to 10), how far bodies stretch | `1`, `1` |
| `reduce_motion` | `auto`, `true`, `false` | `auto` |

`auto` follows the desktop (`morf.prefers`). `motion`, `speed` and
`reduce_motion` are applied live, in one place (section 7, "Motion
verbs", "Motion style"). A value of the wrong kind is
ignored with a warning. Each field read in a binding is followed;
`override` sets fields for this process only (an application pinning its
scheme, a gallery previewing a skin) and `save` writes the user's file;
`stated(name)` says whether a file, the environment or an override gives
the field rather than its default.

```lua
local appearance = require("lib.kit.appearance")
local ui = require("morf.ui")
ui.Text { text = function() return "Drawn in " .. appearance.get("skin") end }
appearance.on_change(function(changed) morf.log("info", table.concat(changed, ", ")) end)
appearance.override { scheme = "dark" }      -- this process only
appearance.save { skin = "adwaita" }         -- every process
morf.log("info", appearance.scheme() .. (appearance.reduced() and ", reduced" or ""))
```

### Skins

One skin dresses everything. The person picks it once (the appearance's
`skin`), and the desktop, every application's windows and whatever else
draws with the kit take it, live. A skin is a package, a folder
`skins/<id>/` on a module root, that extends another; every chain ends at
`base`, which draws every widget of the contract. A skin changes what it
wants and inherits the rest ([SKINS.md](SKINS.md) walks through the
contract and the five ways to change a skin, with examples):

| layer | what it holds | the manifest's field |
|---|---|---|
| palette | what every colour role grows from | `palette` |
| tokens | type, shapes, spacing, durations, its own choices (`extra`) | `tokens` |
| drawings | a widget's or an archetype's slots | `draw` |
| verbs | how things move | `motion` |

**Writing one.**

1. Make `skins/<id>/skin.lua` on a module root
   (`$XDG_DATA_HOME/morf/site` for one person's):
   `return { api = 1, id = "<id>", name = "...", extends = "base" }`.
2. Name a module for each layer that differs (see "Skin packages" below).
3. Check it with `morf check --skin <id>`, or `--skin path/to/skins/<id>`
   for a folder not yet on a root.
4. Choose it: `appearance.save { skin = "<id>" }` for every process,
   `MORF_SKIN=<id>` for one, `App::new().skin("<id>")` for a Rust program.

`examples/skins/probe` is one written outside the library, under 200
lines: a fixed palette, square corners, one monospace face, its own
`travel` and `press`, its own switch and button. `examples/skins/dusk`
changes adwaita's tokens, a button's background slot and the `press`
verb; `examples/skins/lattice` is a whole skin with its own shape in WGSL;
`examples/skins/dial` replaces the Range archetype with a knob in Lua.

A drawing module replaces what it names and may hand the rest to its
parent's; this one squares a plain button's ground and leaves every other
press control as it was:

<!-- morf-check: skip: a module of a skin package, run by the skin's maker -->
```lua
local ui = require("morf.ui")
local tokens = require("lib.kit.tokens")
return function(S, theme, draw)
  local parent = S.Press
  S.Press = function(t, spec)
    local slots = parent(t, spec)
    if spec.widget == nil or spec.widget == "button" then
      slots.background = ui.Rect { anchors = { fill = true }, radius = 0, color = tokens.role("surface_raised") }
    end
    return slots
  end
end
```

**Checking one.** `morf check --skin` makes the package's kit in its
light, dark and high-contrast variants and holds each to the contract (as
`--kit` does), to these ratios, and to the motion verbs, each of which
must be there and none of its own unknown:

| colours | at least |
|---|---|
| `ink` on each ground (`surface`, `surface_content`, `surface_side`, `surface_raised`, `surface_float`, `surface_top`) | 4.5:1 |
| `ink_dim` on each ground | 3:1 |
| `accent_ink` on `accent_fill` | 4.5:1 |
| each status's `_ink` on its fill | 4.5:1 |
| `accent_text` and each status's `_text` on `surface` | 4.5:1 |

A colour with alpha is laid on its ground first. A package that keeps a
lower ratio on purpose says so in its manifest, `contrast = { accent_ink =
3.75 }`, and a shortfall down to it becomes a note; adwaita keeps
libadwaita's white on blue that way. The chain, faces this machine lacks
and widgets left to a vocabulary's default are printed as notes, and so is
its shell coverage (`shell coverage 69/69 slots, 21 its own`): every slot
of every shell archetype must be drawn, and the count of its own is how
many the package's draw files set rather than leaving to the base's.
Each place one of the package's own files, outside its manifest, palette,
tokens and motion modules, writes timing inline -- a duration or delay
as a number, an easing as a string or table, a spring given its numbers
-- is a note (`timing draw/press.lua:190 writes a duration inline`):
motion comes from the tokens and the verbs, so the appearance's speed and
preset reach it.
A composite a skin draws by name (the contract's `drawn`: `accordion`,
`rating`, `range_slider`) must draw something: `lib.kit.check.empty(kit,
name)` builds its drawing over a bare state, and one that gives no slots,
or only slots `draw.none` marks, is a problem (`widgets range_slider:
kit.skins.range_slider is missing: it draws nothing`).
`lib.kit.check.skin(id)` returns the same problems and notes;
`lib.kit.check.shell(kit)` returns a kit's undrawn shell slots and its
coverage, `{ slots, drawn, own }`, read from `kit.drawn` (per shell
archetype, the slots the package's own files set). The gallery
spec draws every widget in each shipped skin; `GALLERY_SKIN=<id>` draws one
package's.

**The report.** `lib.kit.check_report.report(id)` (`morf::testing::skin_report`
in Rust, printed by the `skin_checks` test) says how far a package has
come, as data and, through `lines(report)`, as a table:

| field | what it holds |
|---|---|
| `sections` | per contract section (`widgets`, `windows` with the window's own slots, `shell`): `{ name, slots, drawn, missing }`, `missing` as `Archetype.slot` |
| `verbs` | the motion verbs it lacks |
| `contrast` | per variant, each text role under its ratio on its plate or ground: `{ variant, text, ground, ratio, fails }`, `fails` `"body"` under 4.5:1 (3:1 for `ink_dim`) and `"large"` under 3:1, accepted floors or not |
| `rects` | each drawing still built of `ui.Rect`s, `{ file, drawing, flat, shaped }`: `shaped` those given a radius (or a corner's), a border or a shadow, which a field should draw, `flat` the rest; a flat fill written `draw.flat(props)` is not counted |
| `costs` | each control built twice in the package by its widget constructor, `{ control, section, first, fuel }` in Lua instructions (`morf.fuel`), `first` loading its drawings; `error` when it did not build |
| `timing` | the timing written inline (above), `{ file, line, what, text }` |

`timing_in(text)` and `rects_in(text)` scan one file's text, `json(report)`
writes the report for another process. Building every control is more
than a handler's budget: make the report as a configuration or module
loads.

```lua
local check_report = require("lib.kit.check_report")
local report = check_report.report("base")
for _, line in ipairs(check_report.lines(report)) do morf.log("info", line) end
```

**Slots.** A drawing is a function of the live state returning slot trees,
or a table of one such function per slot; a slot given as a function is
built lazily, the first time the control is hovered, pressed or focused.
A control with an `id` names each slot's root `<id>-<slot>` (`volume-track`,
`volume-handle`) unless the drawing named it.
`skin.define` makes a theme in a configuration, without a package. A theme
is whole: it draws what its `skins` name and nothing more, and inherits
nothing (a skin that keeps another's drawings is a package that `extends`
it):

```lua
local ui = require("morf.ui")
local skin = require("lib.kit.skin")
skin.define("plain", { skins = {
  Press = function(t, spec)
    return {
      background = ui.Rect { anchors = { fill = true }, radius = 6,
        color = function() return t.down and "#2a2a2a" or (t.hovered and "#3a3a3a" or "#333333") end },
      label = ui.Text { anchors = { center_in = true }, text = spec.label or "" },
    }
  end,
  label = function(spec) return ui.Text { text = spec.text or "" } end,   -- a display widget: its node
} })
skin.use("plain")      -- every control rebuilds its slots in it
```

Every archetype has `background` (beneath the control's own children) and
`content`; each adds its own (a range's `track`, `fill`, `handle`; a
selection's `item` builder; a navigation's `transition`). A control asks
its archetype's drawing only. One named after a widget (`switch`,
`scale`) is an alias the archetype's routes to for that widget alone, and
the archetype's is then not made: a function draws the widget whole.
Only when the archetype's drawing is a slot table do the slots the
widget's leaves come from it, one at a time, so nothing is drawn twice.
A drawing that wants a function's slots asks its parent for them, as the
drawing module above does. A display widget's drawing is a function of its spec returning
its node. `skin.use(name)` switches every live control at once, keeping
its state.

The base skin (`library/skins/base/`) keeps a file per concern under
`draw/` -- `text.lua`, `containers.lua`, `display.lua`, and one per
archetype. Every widget of the contract is drawn by the gallery
(`library/tests/default_widgets_gallery_spec.lua`) from its sample in
`library/tests/gallery/<group>.lua`; `GALLERY="Canvas Dock"` draws only
those groups.

### Surfaces

A drawing draws a control's ground as a surface (`lib/kit/surface.lua`):
one field (`ui.Sdf`) holding its plate, its border, a layer for each
state and its focus ring, cut, edged and joined as the skin's `shape`
tokens say. Base draws every control so and keeps a plain `ui.Rect` for
flat fills. Every drawing module is given them on `draw`:

| helper | what it gives |
|---|---|
| `draw.surface(spec)` | a control's surface: its field |
| `draw.surface_of(node)` | a surface's handle, by its node or by its control |
| `draw.region(spec)` | one field neighbouring surfaces join, with the skin's seam |
| `draw.frame(spec, look, control)` | a Panel's `frame` slot as `spec.frame` asks, or nil: the ground less the opening in `look` (a surface's `fill`, `border`, `shadow` and `depth`, and `seam`, `size`, `radius`, `edge` and `marks(field, opening, frame)`), `control` hit by the ground |
| `draw.corner(size)` | a size class's corner token, `{ kind, radius }` |
| `draw.box(props, size, radius)` | an `SdfShape` box of `props` cut as size class `size` is (at `radius` when given) |
| `draw.edged(props)` | a `ui.Sdf`'s props with the tokens' `edge` and `edge_grid` |
| `draw.flat(props)` | a `ui.Rect` a drawing means to be flat (a hairline, a scrim, a swatch), which the skin report does not count among its rectangles |
| `draw.clip(props, size, radius)` | an `Item` of `props` whose children show only inside a box cut as size class `size` is (at `radius` when given): a field masks them, so a clip has the skin's corners |
| `draw.timing(name)` | the tokens' named motion as a behaviour takes it: a spring, or a tween `{ duration, easing }` (no length with motion reduced, its curve kept); base's when the skin's tokens lack the name (docs/SKINS.md) |
| `draw.lines(props, labels, aside)` | a `Column` of `props` holding a `draw.text` of each of `labels` (props, or false for none), which end in an ellipsis at the column's width: `props.anchors` give it one; `aside` (`{ width, visible }`) keeps room at its end while `visible()` |
| `draw.app_icon(entry, fallback, size, color, props)` | an app's icon: the picture `entry.picture` names (a file, or an icon theme's name) where it is found, else the symbolic `entry.icon`, else `fallback`; an `icon` that is no symbolic icon's name (`org.app.Name`) is taken as a picture's |
| `draw.none(node)` | `node` marked as drawing nothing, a slot a composite that draws itself leaves empty; the skin checker takes a drawing whose slots are all so as empty |
| `draw.is_none(node)` | whether `node` is so marked |

What is drawn outside a skin's drawings, a composite's plate or an
application's, takes the same helpers from `lib.kit.draw` (*The default look*).

`draw.surface` reads these keys and gives the rest to the field, its
placement (`anchors`, `x`, `width`, `z`, `visible`, ...) and any
`ui.Sdf` property; the spec table becomes the field's props.

| key | what it says |
|---|---|
| `size` | the size class whose corner token cuts every layer: `none`, `small` (the default), `medium`, `large`, `full` |
| `radius` | the corners' radius instead of the token's: a number, a binding, or four from the top left |
| `shape` | a shape every layer takes in place of a cut box: a name (`ui.sdf_shape`'s, or a built-in one), or `{ name, param = value }` with its parameters, numbers or bindings |
| `fill`, `fill_motion` | the plate's colour (a colour or a binding), and the behavior every fill changes by |
| `border` | `{ width, color }` drawn inside the edge; the tokens' `stroke.width` and the palette's `border` unless given; without it, no outline but the focus ring |
| `focus`, `focus_width`, `focus_color` | `true` (the control's `t.visual_focus`) or a binding: while it holds, the outline is the focus ring, the tokens' `focus_ring_width` wide in the palette's `focus` unless given |
| `states` | a colour (or binding) per state layer: `hover`, `selected`, `checked`, `press`, `disabled`, painted over the plate in that order |
| `t`, `on` | when each state holds: the control's live state `t` (`hovered`, `selected`, `checked`, `down`, `enabled == false`), or a binding of its own in `on[state]` |
| `motion` | the behavior the layers fade by, or one per state (`motion.press`); `draw.quick()` unless given |
| `shadow`, `depth` | a drop shadow `{ color, blur, spread, offset_x, offset_y }`, and depth tokens by name: `"shadow"` (a drop shadow), `"glow"` (light round the edge in the accent, `blur` px out), `"inner"` (a shadow within), `{ name, ... }` with fields over the token's (a glow's `falloff` too), or a list of them |
| `track` | a node every layer follows instead of filling the field |
| `control` | the control it is drawn for, so `draw.surface_of(control)` finds it; a control made by `lib.kit.control` is hit by the plate ("Hit by a shape") |
| `plate` | `false` for the state layers alone |

Each state layer is an `SdfShape` the plate's size whose `opacity` is 1
while its state holds and 0 otherwise, faded by `motion` with nothing
run in Lua per frame. Nodes in the array part are drawn over the field: the
surface is then an `Item` placed as the spec says holding the field and
them. The handle names every layer, `{ node, field, layers = { plate,
hover, selected, checked, press, disabled } }`, so a motion verb reaches
one by name:

<!-- morf-check: skip: a module of a skin package, run by the skin's maker -->
```lua
local ui = require("morf.ui")
return function(S, theme, draw)
  S.Press = function(t, spec, node)
    local ground = draw.surface { anchors = { fill = true }, size = "small", t = t, control = node, focus = true,
      fill = function() return theme.P().view_bg end,
      states = { hover = draw.wash("hover"), press = draw.wash("active") } }
    local press = draw.surface_of(ground).layers.press
    press.radius = function() return t.down and 12 or 6 end
    return { background = ground, content = ui.Text { anchors = { center_in = true }, text = spec.label or "" } }
  end
end
```

`draw.region(spec)` is the field linked controls share -- linked buttons,
a toggle group, a segmented control -- so their plates join with the
skin's seam (`seam`, the tokens' by default: base's butt, adwaita's are
circular fillets, tsugumori's chamfers). It takes `seam`, `border`,
`shadow` or `depth` and the field's placement, and gives `{ node,
members, surface(spec), adopt(control) }`: `region.surface(spec)` adds a
member, a surface spec whose layers track `spec.track`, and
`region.adopt(control)` moves a control's own surface into it -- plate
and state layers join the region, its border and focus ring stay its own --
after which `draw.surface_of(control)` gives the joined handle and the
control is hit by the joined plate. Base's
linked boxes adopt each child:

<!-- morf-check: skip: inside a drawing, with its children -->
```lua
local region = draw.region { anchors = { fill = true } }
for _, child in ipairs(children) do region.adopt(child) end
```

### Motion verbs

A kit's drawings move through verbs (`lib/kit/motion.lua`), never on their
own: the base skin's (`library/skins/base/motion`) are the SDF motion.
A skin replaces any of them in its definition and keeps the rest; its
verb is given the one it replaces first. A package names a module of them
(`motion` in its manifest); a theme defined in a configuration takes them
beside its skins:

```lua
local skin = require("lib.kit.skin")
skin.define("calm", { skins = require("kit").skins, motion = {
  travel = function(base, node, from, to, duration) return base(node, from, to, duration * 2) end,
} })
```

| verb | what moves |
|---|---|
| `travel(node, from, to, duration)` | a node carried between two boxes `{x, y, w, h}` as a drop |
| `body(o)` | a liquid body that travels and rests: selection plates, a switch knob, carousel dots; `o.size` cuts it as that size class is |
| `hover(o)` | a plate running to whatever is under the pointer, cut as size class `o.size` |
| `press(t, radius, down, up)` | the pressed tone pouring out of where the press went down |
| `feedback(t, o)` | what a control or an entry wears under the pointer and on a press, from its live state `t` (`hovered`, `down`, `width`, `height`, `pointer_x`, `pointer_y`, `press_x`, `press_y`), in `o.ink` and `o.wash`; the base skin's wears nothing |
| `focus(node, disc, o)` | a focus ring flooding from the caret |
| `appear(widget, spec, state)` | a popup's pose coming in and going, and its springs; a pose's `play(node, open)` runs as the popup opens or closes, on whichever surface holds it |
| `pour(t, spec, o)` | a dialog poured out of the press that opened it |
| `reveal(t, node, o)` | content shown as its control grows: fading, or pouring down in drops |
| `edge(node, o)` | a drawer's leading edge bowing as it slides |
| `swap(t, spec, o)` | a page giving way to the next |
| `morph(o)` | digits melting into their new ones |
| `busy(size, color, props)`, `busy_bar(width, thickness, color)` | a spinner, a busy bar's slug |
| `stretch(kind)` | how a moving body squashes and stretches |
| `change_skin(root, o)` | a surface's old look, held over it (`o.picture`), drained through a liquid hole that opens from `o.x`, `o.y` as a new skin or scheme comes in; `o.on_done()` when it is gone |
| `dismiss(node, o)` | a surface swiped away, `o.offset` px along `o.axis` (`"x"` or `"y"`) from rest and `o.progress` of its way gone: the base skin slides it and fades it as it nears gone |
| `overscroll(view, o)` | a view pulled `o.offset` px past its end along `o.property` (`content_x` or `content_y`, resting at `o.rest`): the base skin runs it on that far |
| `arrive(parts, o)` | parts of a surface, each `{ node, hidden, rest, order }` (tables of numbers, or functions giving them), standing `o.progress` (1) of the way from hidden to rest; released, the `order`th (its index less one) sets off `o.lead` (0) + `order` × `o.stagger` (35) ms late, and `o.release.on_done()` runs once the last has landed |
| `text_morph(props)` | text in the kit's face (`props` as a `ui.Text`'s, `text` a value or a binding) whose old outline melts into each new value over the normal duration; returns the node |
| `drag(target, o)` | something held, `o.progress` lifted (0 at rest, 1 held) and carried `o.x`, `o.y` from its place: the base skin grows it a little, wavers its plate (displacement) and pulls a region's seam open |
| `page(pages, o)` | a paged view between `pages.from` and `pages.to`, `o.progress` 0 to 1, `o.direction` 1 bringing `to` in front and -1 taking `from` away in front: the base skin stands the page in front lifted on an edge of its own, cut as size class `large` and casting its shade, settles it flat as it lands, and draws the coming page's outline in |
| `notify(target, o)` | a notification arriving from `o.from` (`right`, `left`, `top`, `bottom`), `o.progress` 0 to 1: the base skin slides and fades it in, settles its plate's corners from round to its own and draws its outline in |
| `unlock(target, o)` | a lock giving way, `o.progress` 0 to 1: the base skin swells, lifts and fades it as its corners round out and its plate breaks up |
| `workspace(target, o)` | a workspace indicator's mark moving `o.from` to `o.to` (`o.direction`), `o.progress` 0 to 1: the base skin shrinks and wavers it as it sets off and grows it back as it lands |
| `drawer(o)` | gives the timing a drawer's travel (`gesture.axis`, `o.node`'s `o.property`) settles on: the base skin's gentle spring token |

`dismiss`, `overscroll`, `arrive` and the five field verbs (`drag`,
`page`, `notify`, `unlock`, `workspace`) are told where a gesture or
the kit has the thing, at once, and then where it goes with `o.release`
(*Gesture motion*, below), which they carry it to; the base skin's go on
the gentle spring token. With motion reduced, `travel` lands at once
whichever skin brings it, and so does the release of those eight; a
`busy` spinner keeps turning on a timer while its `active` holds, as
AdwSpinner does; the others take the reduced durations, so `text_morph`
only changes its text.

A field verb's `target` is a surface handle (`draw.surface_of`) or a
node: a control's node moves as a whole and the surface drawn for it
(`control = node` in `draw.surface`) gives the layers -- `plate`'s
radius and displacement, the field's `blend` and `stroke_trim_end` --
that the verb poses. The kit calls each where it is triggered:

| verb | called by |
|---|---|
| `drag` | the Drag archetype while its handle is held (`t.active`), its `swipe` as it follows, and `gesture.drag` |
| `page` | a navigation view's and view stack's change of page (beside the skin's `transition`) and its swipe back, a carousel's swipe and its steps, a tab view's pages |
| `notify` | a card added to a notification centre (the NotificationList archetype) |
| `unlock` | an AuthForm accepted, put back at once when its phase moves on |
| `workspace` | the Workspaces archetype's `indicator` slot on a change of `current` |

`feedback` is halo's one overlay for every control: the kit lays it over
each entry of a selection (a sidebar's rows, a toggle group's toggles, a
view switcher's pages; not a carousel's dots) and each row of a collection
that can be pressed (`lib/kit/feedback.lua`), and the shipped skins over
every press, their own buttons and the ones their parent draws.

#### Motion style

The appearance's `motion` preset, `speed` and `reduce_motion` are applied
in one place, `lib.kit.motion`, and followed live: a change restyles
every running control without rebuilding it.

| preset | tempo | a spring's damping ratio |
|---|---|---|
| `calm` | 0.8 | 0.2 more, up to 1 |
| `balanced` | 1 | as written |
| `playful` | 1.25 | 0.18 less, down to 0.3 |

`motion.style()` gives `{ preset, speed, reduced, rate, bounce }`, the
rate being the speed times the preset's tempo, or 0 with motion reduced;
the kit sets the engine's clock to it (`morf.animation.speed`), so every
duration, spring, sequence and ticker of the process runs at that rate
and none is scaled twice. `motion.styled(timing, style)` bends one timing
-- a spring's damping ratio by the preset, `{ duration = 0 }` with motion
reduced -- and `motion.spring(spec)` is a `ui.spring` bent so.
`motion.wall(ms)` is how long motion of `ms` takes on the wall clock at
that rate (0 with motion reduced), for a timer that waits on a motion --
a popup's exit, on the window's overlay or a surface of its own.
`motion.follow(theme, restyle)` calls `restyle(theme, style)` now and on
every change: the base kit refills `theme.duration`, `theme.motion` (the
tokens' springs) and `theme.reduced` in place, so whatever reads them when
it moves follows at once, while a spring already built into a behavior
keeps its bounce until the control is rebuilt (its speed follows anyway).
A kit made with `reduced_motion` keeps that one fixed.

```lua
local appearance = require("lib.kit.appearance")
local motion = require("lib.kit.motion")
appearance.override { motion = "playful", speed = 1.5 }
local style = motion.style()
morf.log("info", style.preset, style.rate, morf.animation.speed())
local wobbly = motion.spring { stiffness = 400, damping_ratio = 0.9 }
```

### Gesture motion

`lib/kit/gesture.lua` holds what a finger moves and hands its release to a
motion verb, so a skin that replaces the verb restyles the drag and the
release at once. Nothing in it runs every frame: a drag writes properties
as its pan events come, and a release is one `morf.animation.play` on the
engine's spring, starting at the finger's speed.

| helper | what it does |
|---|---|
| `band(extra, reach)` | what `extra` px past a limit moves: `extra / (1 + \|extra\| / reach)`, never `reach` (`M.REACH`, 90) |
| `between(value, low, high, reach)` | `value` held in `low`..`high`, running on elastically past either |
| `fling(travel, velocity)` | whether a release 16 px or more from where it began, at 450 px/s or more (`M.FLING`), is a fling |
| `release(from, to, velocity, on_done)` | a release from `from` to `to` at `velocity` px/s (at most 2400): `{ velocity, on_done }`, the speed in distances a second, as a spring easing's `velocity` takes it, and `on_done()`, called once, when what it moves has landed |
| `pose(node, props, release, motion)` | sets `props` at once; with `release`, plays them there from where they stand on `motion` -- a spring (`ui.spring`, or a `{ kind = "spring" }` token) at the release's speed, or a tween `{ duration, easing }` -- `release.delay` ms late. A release with `land` set, or a tween of no duration, sets them at once and calls `on_done` |
| `swipe(node, spec)` | swipe to dismiss, through `dismiss` |
| `drag(node, spec)` | a node carried by a finger or a pointer, through `drag` |
| `overscroll(holder, spec)` | a view pulled past its end, through `overscroll` |
| `axis(spec)` | a drawer's travel, held by claims |

A verb's `o.release` is nil while the finger moves and a `release(...)`
once it lets go, so the verb poses with `gesture.pose(node, props,
o.release, motion)` and the same code serves both. A skin that tilts a
card as it is swiped away and rights it as it springs back:

```lua
local ui = require("morf.ui")
local skin = require("lib.kit.skin")
local gesture = require("lib.kit.gesture")
skin.define("leaning", { motion = {
  dismiss = function(base, node, o)
    base(node, o)
    return gesture.pose(node, { rotation = o.offset / 10 }, o.release,
      ui.spring { stiffness = 400, damping_ratio = 1 })
  end,
} }, { extends = "default" })
```

**Swipe to dismiss.** `swipe(node, spec)` sets `node.on_panned`: the node
follows a finger the ways it may leave (`ways`, a table of `left`,
`right`, `up` and `down`, or a function of the point a pan starts at,
with `axes = { x = true }` saying which axes move) and moves no more than
24 px any other way. Let go past `distance` (72 px, or a function of the
way) or flung, it flies off past its extent (`extent(axis)`, its size,
and 32 px more) and `on_dismiss(way)` is called; short of both it springs
back. `stays` springs it home once dismissed, its content having moved
on. `reveal = { left = 96 }` latches it open that far when let go past
half of it, calling `on_revealed(way)`, and `nil` when it shuts.
`enabled()` says whether it may move; `motion` is the verbs to use, the
installed kit's by default. The handle's `dismiss(way)` flies it off,
`arrive(way)` brings it in from past that side, `reset()` puts it at
rest at once, `shut()` closes a latch and `opened()` names the way it is
latched. A pointer has no pan; its press, drag and release drive the same
swipe:

```lua
local ui = require("morf.ui")
local gesture = require("lib.kit.gesture")
local card = ui.MouseArea { width = 320, height = 72 }
local swipe = gesture.swipe(card, { ways = { left = true, right = true },
  on_dismiss = function(way) print("dismissed", way) end })
card.on_pressed = function(x, y) swipe.press(x, y) end
card.on_dragged = function(x, y) swipe.drag(x, y) end
card.on_released = function() swipe.release() end
```

**Carrying.** `drag(node, spec)` sets `node.on_panned` and hands a pointer
`press(x, y)`, `drag(x, y)` and `release(vx, vy)` the same way: held,
the node is lifted and follows through the `drag` verb (of `spec.motion`,
else the installed kit's); let go, `spec.on_drop(x, y, vx, vy)` gives
where it rests as an offset from its place (`0, 0` when it gives
nothing) and it is set down there at the finger's speed. `enabled()`
says whether it may move; `at()` gives where it rests now.

```lua
local ui = require("morf.ui")
local gesture = require("lib.kit.gesture")
local tile = ui.MouseArea { width = 80, height = 80 }
local carried = gesture.drag(tile, {
  on_drop = function(x, y) return math.floor(x / 88 + 0.5) * 88, 0 end })
tile.on_pressed = function(x, y) carried.press(x, y) end
tile.on_dragged = function(x, y) carried.drag(x, y) end
tile.on_released = function() carried.release() end
```

**Overscroll.** The engine offers a view's parent the drags the view has
no room left for, so `overscroll(holder, spec)` goes on the node holding
`spec.flick` and sets its `on_panned`: a pull runs the view on
elastically, never `reach` (120 px), and let go it settles back.
`room()` is how far the view scrolls, `sideways` a view that scrolls
so. With `on_refresh(done)`, a pull past the start let go past
`M.REST` (64 px) holds the view there until `done()`;
`on_pull(fraction, refreshing)` follows the pull, 1 at `M.REST`.
A pull that `yield_to(taker)`'s `taker(way, x, y)` returns true for
(a sheet such a pull shuts; `way` is `up`, `down`, `left` or
`right`), or one a larger view round the view can still scroll, goes
on to them; `yield_to` returns a function that takes the taker back.

```lua
local morf = require("morf")
local ui = require("morf.ui")
local gesture = require("lib.kit.gesture")
local list = ui.Flickable { width = 320, height = 400, clip = true,
  ui.MouseArea { width = 320, height = 1000 } }
local holder = ui.Item { width = 320, height = 400, list }
gesture.overscroll(holder, { flick = list, room = function() return 600 end,
  on_refresh = function(done) morf.time.timer(800, done, false) end })
```

**A drawer.** `axis(spec)` holds `spec.node`'s `spec.property` with
claims: the `drawer` verb's spring (of `spec.motion`, else of the kit;
none with motion reduced) aims it at 0 while `spec.out()`, else at `spec.away()`,
and aims it again in flight and whenever that moves. `grab(from)` takes
it from where it is and returns that place, `drag(position)` moves it,
`release(velocity, done)` gives it back at the finger's speed, coasting a
fifth of a second before the spring takes over, and `done` runs once it
lands. `away` is a 0..1 presence, 1 while tucked or tucking;
`arrived()` says whether it stands where it belongs with nothing holding
it; `spec.landed()` hears each arrival, and `spec.instant()` jumps it to
where it tucks.

```lua
local morf = require("morf")
local ui = require("morf.ui")
local gesture = require("lib.kit.gesture")
local open = morf.signal("drawer.open", false)
local drawer = ui.MouseArea { width = 280, height = 600 }
local axis = gesture.axis { node = drawer, property = "translate_x",
  out = function() return open:get() end, away = function() return -280 end }
local start
drawer.on_panned = function(phase, dx, _, vx)
  if phase == "begin" then start = axis.grab() end
  local at = gesture.between(start + dx, -280, 0)
  if phase == "begin" or phase == "update" then axis.drag(at) return true end
  open:set(at > -140 or vx > gesture.FLING)
  axis.release(phase == "end" and vx or 0)
  return true
end
```

**Arriving parts.** `arrive` takes progress the same way: hidden at
first, then released to rest one after another, or following a gesture's
progress (an `AdwSwipeTracker`'s from `lib.kit.swipe`, say) and let go
to whichever end it chose:

```lua
local ui = require("morf.ui")
local gesture = require("lib.kit.gesture")
local verbs = require("lib.kit.motion").current()
local bar = ui.Rect { width = 400, height = 32, color = "#202020" }
local dock = ui.Rect { y = 368, width = 400, height = 32, color = "#202020" }
local parts = {
  { node = bar, hidden = { translate_y = -40, opacity = 0 }, rest = { translate_y = 0, opacity = 1 } },
  { node = dock, hidden = { translate_y = 40, opacity = 0 }, rest = { translate_y = 0, opacity = 1 } },
}
verbs.arrive(parts, { progress = 0 })
verbs.arrive(parts, { progress = 1, lead = 120, release = gesture.release(0, 1, 0) })
```

### Skin packages

A skin is a folder `skins/<id>/` on any module root (`morf.module_roots()`:
the configuration's folder, the project's `library/`, `MORF_RUNTIME_PATH`,
`$XDG_DATA_HOME/morf/site`, the installed library). Its manifest,
`skin.lua`, names the rest by module:

```lua
return {
  api = 1, id = "glass", name = "Glass", morf = ">=0.7",
  extends = "adwaita",                   -- default "base"; every chain ends there
  palette = "skins.glass.palette",       -- inputs to every role, as skins.base.palette
  tokens = "skins.glass.tokens",         -- fields over its parent's; extra, space, type, shape key by key
  motion = "skins.glass.motion",         -- the verbs it replaces, each (base, ...)
  draw = { "skins.glass.draw.press" },   -- each (S, theme, draw), after its parent's
  names = { windows = { headerbar_bg = "surface_side" } },
  blend = "srgb",
}
```

`library/skins/base` and `library/skins/adwaita` are packages of this form.
`lib.kit.skin_package` reads them:

```lua
local packages = require("lib.kit.skin_package")
local names = {}
for _, p in ipairs(packages.list()) do names[p.id] = p.problem or p.name end
package.loaded.kit = packages.make("adwaita", { variant = "dark" })
local why = packages.refused("adwaita")   -- nil, or why base stands in
```

`list()` takes each id from the first root that has it. `make(id, options)`
takes the base kit maker's options (`skins.base.kit`; a host that owns
the colours passes `P`, a function giving the palette, and its own
drawings as `after`, run past the disabled fade) and refuses a
package whose `api` is not 1, whose `morf` requirement this engine does
not meet, whose `id` is not its folder's, whose chain loops or reaches a
missing parent, or whose kit fails `lib.kit.check`: it logs why, keeps the
reason for `refused(id)`, and makes `base` instead.

A drawing is found in this order: the package's chain, nearest first; the
widget's vocabulary default; base. Each may replace an archetype's
drawing or a widget's alias of it, and a control is drawn by the alias if
any, else the archetype's ("Slots" above). An alias base alone drew
yields to its archetype's drawing when the chain redraws that archetype.

**Vocabularies.** `skin.vocabulary(name, { widgets, names, draw })`
registers a set of widgets: `names` maps its colour names onto roles
(`tokens.color` answers them), `draw` holds its default drawings, each a
module name or a function `(S, theme, draw)`, run for every kit made after
it. morf registers `core` and `windows`; a desktop registers its own.
`check.fallbacks(kit)` lists the widgets of other vocabularies a package
left to their defaults: information, not problems.

**Fonts.** A package may carry its faces in `skins/<id>/fonts/`: a Rust
program built on morf hands every such folder of its module roots to the
text engine before the configuration starts, so a skin's `tokens.font`
resolves on a machine that lacks it. `MORF_FONT_PATH` adds more; the Nix
package puts the shipped skins' other faces there.

### Shipped skins

Besides `base` and `adwaita`, the one drawn when no appearance file names a
skin, morf ships three skins, each extending `base` (which stays the root
every chain ends in, and `lib.kit.skins.default` its kit); `tsugumori` and
`material` are after halo's styles:

| id | look | faces |
|----|------|-------|
| `pixel` | everything in 2 px cells: keys in a near-black line on a shaded foot, corners cut in steps (`corner = "steps"`, `edge = "pixel"`), clean greys and one vivid accent that fills what is chosen, hard shadows, meters in blocks; everything moves in a few held steps | Jersey 10, 15 and 20, Pixel Operator (bundled) |
| `tsugumori` | hard chamfers on every size class, an accent bar on what is chosen, hatched scale fill, uppercase accent headings; corner brackets, covers and boot passes, all in held steps | Victor Mono, IBM Plex Mono, IBM Plex Sans JP |
| `material` | Material 3 Expressive tones from the seed, pills that square up as they are pressed or checked, tonal fills, no edges, 16 px cards; liquid seams, blob presses and springs | Roboto Flex (else Roboto), Roboto Mono; Material Symbols Rounded |

Each palette grows from the appearance's seed (`lib.kit.oklch` mixes the
way halo's CSS does), and each blends translucent colours in sRGB
(`blend = "srgb"`), as the browser halo is drawn in does. Each skin draws its own controls, popups and marks
(`skins/<id>/draw/`) and moves them with its own verbs
(`skins/<id>/motion.lua`, the field verbs in `skins/<id>/motion/field.lua`,
effects in `skins/<id>/fx.lua`):

- **pixel**. One rule: everything is drawn in 2 px cells, and nothing is
  blended at an edge. Every control, popup, window and shell surface is a
  field (`draw.surface`) on a grid of its own (`edge = "pixel"`), so its
  outline is one cell on every side wherever it lands. A button is a key: a
  face in the strong line on a foot one cell deep, which sinks as it is
  pressed. What is chosen -- a toggle, a sidebar's row, a checked button --
  fills with the accent. Popups, menus and windows float on a hard shadow;
  cards wear only a quiet line. Text is set in bitmap faces at their own
  sizes alone and drawn as their bitmaps (`edge = "hard"`):
  `skins.pixel.type` takes the nearest face to the size asked for, and its
  `fitter(faces)` does it for a skin that extends pixel with faces of its
  own, as ChillPill's does. Icons (`skins.pixel.icons`) are drawn on a
  24 px grid with strokes of one cell, at whole multiples of it: most are
  pixelarticons (MIT), under the Material Symbols names the kit asks for;
  Material Symbols Sharp stands in for a name with none. Motion is short
  and held in steps, each motion's steps and duration from the tokens'
  `motion.held` (none with motion reduced): plates jump, a popup unfolds
  from its middle or its anchored side with its line riding the edge
  (`fx.unfold`), a page dissolves through blocks that grow until they meet
  (`fx.dissolve`), a spinner lights blocks in turn, a busy bar marches
  them. The field verbs hold to the grid too: something held steps out two
  cells over a hard shadow; the page behind a coming one is shaded a step
  at a time; a notification steps in from its side; a lock shrinks away in
  blocks; a workspace's mark hops in. The faces and their licences are
  bundled under `skins/pixel/fonts` (`NOTICES.txt`). Scroll, Collection,
  Disclosure, Drag, Navigation, Plane, Range, Selection, Canvas, Dock, the
  display widgets, the link button, menu item and tab button are the base
  skin's, drawn by pixel's tokens.
- **tsugumori** (halo's Tsugumori, eva's tsugumori). Hard chamfers on
  every size class, joined by chamfer seams; a window is square, with
  corner brackets on the corners no screen edge or neighbour holds.
  Everything moves in held steps on the motion tokens (`steps`,
  `stepped`). Under the pointer four corner-bracket fields close on a
  control from its middle and travel out to its corners over a wash. A
  press flashes and a cover runs out from where it went down. A
  destructive button is hatched. The switch's grooved knob snaps across.
  A popover, a menu or a drop-down list boots in through the `appear`
  verb, on its own surface too: its outline traced from 0 to 1 under a
  lifting scanline shutter, a lit edge and brackets; tooltips and toasts
  lock open from a band. A page is swapped under three bands that carry
  its register. Its field verbs step too: four brackets close in on
  something held; the page in front wears a lit edge while the one behind
  dims under scanlines; a notification steps in as brackets lock onto it;
  a lock is cut away by three bands of the primary; a workspace's mark
  reads in as short brackets meet on it. A card's corner ticks engage as it is drawn. Any app takes
  its corner brackets from `skins.tsugumori.fx`: `fx.brackets { leg, weight, ink, gap, at }` is
  one field of them, `at` the corners drawn (1 to 4 from the top left, row by row), so `at = { 1, 4 }`
  with a negative `gap` is a pair of registration marks inside a box's diagonal corners. Icons are
  chamfered fields (`icon_mode = "field"`). Its own files draw Press,
  popups, window chrome, the shell and every shell archetype on surfaces
  and fields; Range, Selection, TextField, Scroll, Collection,
  Disclosure, Drag, Navigation, Plane, Canvas, Dock and the composites
  are base's, and Backdrop lays base's picture under its own scanned
  ground. Victor Mono comes first, then IBM Plex Mono (both OFL, on the
  Nix package's font path), then the system's monospace.
- **material** (Material 3 Expressive, after halo's Material You). The one
  liquid skin: its seams are wide and round, and what moves melts. Pill
  buttons with a state layer; a press is a blob that swells from the
  pointer with two droplets that it takes up through round seams, while
  the shape squares toward a squircle (`corner_mix` on the snappy spring);
  a toggle button, or a checkable button, turns from a pill to a rounded
  square when checked, as a quick tile does. The switch's handle grows from a dot to a disc, a
  check blooms, a radio's dot springs in. The slider is M3's: a thick
  track split round an upright handle that narrows as it is held. The
  hover plate runs ahead of a drop it drags on a neck of liquid; a menu
  opens from 0.87 x 0.72 of itself; a dialog pours out of its button (a
  container transform); pages swap on M3's shared axis; a disclosure's
  content shows behind a bulging liquid front; the spinner morphs from a
  burst to a cookie, an oval and a disc; a live skin change opens a
  turning cookie. Every verb is its own: a selection's body travels as a
  drop dragging a droplet; focus rings swell on the spatial spring; a
  drawer's lip bulges; changed digits and words land with a spring's dip;
  what is dragged swells and rounds and pulls its region's seam wide; a
  page in front shrinks to a round card; a notification lands from a pill
  to its card; a lock rises and melts; a workspace mark stretches into a
  liquid pill; parts arrive one after another. A lazy tree runs a linear
  indeterminate bar while it loads, a paged list shows skeleton rows until
  its first come, rows with a `section` get a sticky subheader, more than
  one chosen row a floating count; a text field shows M3's error mark.
  Window chrome, shell controls and every shell archetype are its own; the
  faces are Roboto Flex (Roboto where it is missing, which morf's Nix
  package ships) and Material Symbols Rounded. Left to base: plain panes,
  scrolling, collection rows, disclosure rows, drags, navigation, selection
  groups, the editor archetypes, the composites and display widgets, a
  spin button and scrollbar, a revealer's pour. The header bar carries two
  soft waves.

A header
bar asks its skin for an optional `header_mark` drawing (`{ width,
height }`), laid on its ground; a preferences group's title (with no
`header_suffix`) asks for a `section_mark` (`{ width, height, title,
caption }`), laid at its right. `lib.kit.draw.details` (a shared draw
module a manifest names in its `draw`, as it names its own) draws that mark as
`section` says ("grip": a dotted grip under a wash; "caption":
a hatch and the group's `caption`, Japanese words, `"目次"` when it
gives none), and adds `numbered` (view switchers count their views, read
upwards at each one's left), `decode` (headings flicker in from 8 px
left as they are drawn and as their words change) and `bloom` (a check
swells from two thirds past its size as it is checked). With `sprites`,
`lib.kit.draw.sprites` draws halo's 12 x 12 pixel sprites, at whole pixels,
for the icons they stand for (`check`, `close`, `add`, `search`,
`settings`, `lock`, `person`, `folder`, ...). A skin's
`change_skin` covers a live switch its own way: pixel wipes the old look
down in 12 steps behind a dither of blocks, and tsugumori sweeps a band of
the primary across.
`examples/apps/skins` shows them side by side, after halo's Theme page.
The two lived in `skins/halo`, which is gone: a manifest naming
`skins.halo.details` or `skins.halo.sprites` names `lib.kit.draw.details`
and `lib.kit.draw.sprites` instead.

The material skin draws five optional readings, found by name with
`require("lib.kit.skin").find` (`skins/material/draw/readings.lua`):
`gauge` (an arc of `value` with a gap, its track and a stop dot; `wave`
swings it, `disc` lays a tonal disc inside), `meter` (the same along a
line, `vertical` from the foot; `gap = 0` lays the value over the
track), `dial` (an outline ring, the value's arc and a knob riding it,
a cookie at its centre), `emblem` (a status `kind`'s shape and glyph,
morphing and turning once as it changes) and `status_banner` (a tonal
pill with the emblem, `title`, `subtitle` and a trailing pill). Their
plates and dots are fields; colours default to the palette's roles.

The `adwaita` skin is libadwaita's look as GNOME 47 and 48 ship it: the
stylesheet's colours, radii (buttons and entries 9, cards 12, popovers
and windows 15, alert dialogs 18), paddings and focus ring (2 px of the
accent at half strength), in Adwaita Sans (bundled under
`skins/adwaita/fonts`, SIL OFL 1.1; Cantarell, Inter after it) with the
Adwaita symbolic icons. A hover, a press and a selection are a colour
fading on one field over the stylesheet's 200 ms `{ .25, .46, .45, .94 }`,
with nothing moving; focus draws its ring in from outside. Its motion
tokens are libadwaita's: AdwNavigationView's spring (damping ratio 1,
stiffness 1000), the floating sheet's (0.62, 500) and the bottom sheet's
(0.8, 400), AdwToast's 300 ms, GtkRevealer's 250 ms, AdwViewStack's
200 ms crossfade, GtkSwitch's 100 ms and AdwSpinner's 1.2 s arc; a
popover opens at once. Its field verbs are libadwaita's and GNOME
Shell's: a dragged item rises on a soft shadow on the swipe spring,
AdwNavigationView dims the page behind on the navigation spring, a
notification drops in on the banner's 200 ms ease-out-back, the lock's
shield slides up and away over 300 ms and the workspace pill widens over
250 ms. Its window chrome is libadwaita's client-side
decoration (a soft shadow, a hairline edge, square corners on a tiled
side, the window-minimize, -maximize, -restore and -close glyphs) and its
shell drawings are GNOME Shell's: a black top bar, workspace dots, the
dash, an overview-like launcher, notification banners, the OSD pill,
quick-settings toggles and the lock and login prompts.

### Switching skins live

`lib.kit.live` installs the appearance's skin as `require("kit")` and
follows it. A new skin is built before anything changes; one that is
refused leaves the current one and `live.refused()` says why. Then every
control rebuilds its slots in place -- a switch stays on, a scale where it
was, typed text typed -- and over each registered surface the new skin's
`change_skin` drains the old look away from its held frame. A change of
scheme, contrast, seed, palette variant or accent is covered the same way,
the colours following their bindings underneath.

```lua
local live = require("lib.kit.live")
local kit = live.start()                  -- the appearance's skin, followed
local stop = live.surface(root)           -- covered on each change; a window's: live.surface(root, win)
live.on_switch(function(new, old) end)    -- after each switch
live.switch("adwaita", { x = 40, y = 20 }) -- what appearance.override { skin = "adwaita" } does
```

`lib.kit.app` windows register themselves; one with `rebuild_on_switch =
true` builds its content again after a switch, for content that reads the
kit's numbers once. A label takes the new skin's face for its class; a
control's `child` is kept across its rebuild. Other display widgets
(level and progress bars, separators, boxes) keep the drawing they were
made with, their colours following: content that shows them in several
skins rebuilds on a switch. The controls are rebuilt 16 a timer apart, each batch
with a handler's own budget, while the old look is held; the drain starts
once the last is done.

### The contract

`library/lib/kit/contract.lua` is the contract every theme is held to,
versioned by `contract.api`: the tokens (colours, type, shape, motion) and
three sections. `widgets` holds the `archetypes` with the widgets made
from each (its Adw or GTK model, its widgets and their variants), the
`display` widgets, the `composites` and the `editor` group; `windows`
the `archetypes` and `composites` an application's windows, dialogs and
popups are made of (Popup, Shell, the about, preferences and shortcuts
dialogs, the toast overlay); `shell` the `composites` a desktop shell
needs (`notification`, `osd`, `tray_item`) and its `controls`, the
drawings every skin gives by name (`shell_card`, `shell_tile`,
`shell_tabs`, ...). An archetype's `roles`, `settings`, `state`,
`signals`, `keys` and `slots` are read from morf-kit when first asked
for; `contract.archetypes()` and `contract.composites()` gather them
across the sections. `morf check --kit` checks a configuration's
`require("kit")` against it (`morf check --kit default` checks the default
look): a missing token, archetype skin, display skin, shell control or
composite is an error, a gap in the editor group a warning. The gallery draws every widget in each variant of the
default kit and each shipped skin, and fails on anything that spills its
cell or logs an error; `morf check --skin` (see "Skins") checks a package.

The Rust kit (`morf.kit.native`) holds each archetype's lists beside the
code that reads them: `native.settings(archetype)` the spec fields it takes
(the base's `enabled`, `mirrored` and `highlighted` first; any other
field is refused), `native.signals(archetype)` the signals it raises,
`native.keys(archetype)` the keys it answers (a key name, a chord such as
`ctrl+a`, `text` for typed text, `any` for every key),
`native.slots(archetype)` its slots, `native.role(archetype)` its default
accessible role and its items' role, and `native.roles(archetype)` every
role its widgets take, the default first; `native.raised()` lists every
signal some archetype raises; `native.base()` gives the base's settings
and signals, and whether this build audits an archetype's signals and keys
against them. An archetype written in Lua (*Archetypes
in Lua*) joins these lists, and the contract's section, as it registers.

`library/types/kit.lua` holds the kit for LuaLS, written from the contract
by `lib.kit.luals` whenever `morf types` runs: `Kit` (`tokens`, `skins`),
each token group and the shape group's `Kit.Corners`, `Kit.Seam`,
`Kit.Depth`, a `Kit.Spec.<Archetype>` per archetype (its settings and an
`on_<signal>` per signal), `Kit.Widgets`, every constructor of
`lib.kit.widgets` (`---@type Kit.Widgets` on `require("lib.kit.widgets")`),
and `kit.archetype` with `Kit.ArchetypeImpl`, what an archetype written in
Lua gives, and `Kit.ArchetypeContext`, what its handlers are given.

Colours come two ways. A skin's palette gives the **roles**, named by what
each colour is for: the grounds (`surface` the window's, `surface_content`
lists' and fields', `surface_side`, `surface_raised` cards', `surface_float`
popovers', `surface_top` dialogs', `surface_inverse` tooltips' and toasts'),
the ink on them (`ink`, `ink_dim`, `ink_faint`, `ink_inverse`), `line` and
`line_strong`, a control's `track`, `knob` and `focus` ring, the accent
(`accent_fill`, `accent_ink` on it, `accent_text` on a ground, `accent_soft`
and `accent_soft_ink`), each status as a fill, the ink on it and as text
(`good`, `warn`, `bad`, `info`, each with `_ink` and `_text`), `shade` and
`scrim`. A vocabulary names colours its own way -- the windows vocabulary
by libadwaita's names, `window_bg`, `card_bg`, `accent_fg` -- and each name
stands for a role (`contract.vocabularies`) unless the skin gives it a
colour of its own. `tokens.role(name)` reads a role and `tokens.color(name)`
either, both as bindings; `tokens.space(name)` is a spacing step (`xxs` to
`xl`) or a height (`control_height`, `row_height`, `header_height`);
`tokens.extra(name)` one of the skin's own choices, nil when it makes none:
`destructive_tint` (a destructive button tinted, not filled), `icon_weight`,
`icon_scale` (an icon's glyph drawn that much larger in its box; the
adwaita skin's 1.2 matches GTK's symbolic icons), `spinner_ink` and `dot_ink` (a spinner's, a carousel's current dot),
`icon_mode` (`"field"` draws `draw.icon` as a field of the icon's
outline, the icon face's glyph run or a skin's own drawing, rather than as
text or a picture; its `trace` prop, 0 to 1, then strokes the outline that
far round, and `draw.ink_icon(node, color)` inks either kind),
`icon_field` (properties for that `ui.Sdf`: pixel's `edge = "pixel"`) and
`icon_shape` (for its layers: tsugumori's `corner = "chamfer"`),
`dropdown_beak`, `switcher_plate` (a view switcher's plate height; false,
the row's), `toggle_hairlines` (between linked toggles), `entry_pencil` (an
entry row's) and `undershoot_line` (`"only"`: the line without its shade);
the adwaita skin turns each on. `fit_text` is a function a skin sets text
with: it is given the props of every `ui.Text` and `ui.TextInput` the kit
makes and changes them in place, their size, family and weight as pixel's
does; `tokens.text(props)` and `tokens.fit_text(props)` put text of your
own through it. `tokens.hairline()` is how thick a rule is, the `stroke`
token's width.
`label_weight` is a button's label's and an avatar's initials' weight (700;
material's 600, tsugumori's 400) and `plain_initials` draws initials as
plain text rather than a field (false; adwaita's true).
Base reads five more tables, which the shipped skins set: `group` (linked
toggles: `inset`, `trough` "lines" or "soft", the chosen one's `plate`
and `ink` roles, `radius`, `round`, `bar`, `weight`, `hairlines =
"always"`, `solid` the plate and ink also where a softer tone would show,
which a sidebar list's own delegate takes with `chosen_ink = true` and
`tokens.chosen_ink(s.current)`), `scale` (`track` thickness, `radius`,
`thumb = { w, h }` for a bar, `key` the thumb a lined key, `hatch` stripes'
gap), `progress` (a progress bar's `height`, `line` round it), `meter` (a
level bar in cells: `block`, `gap`) and `label` (per type class: `caps`, the ink's `role`). The
base skin's palette (`skins.base.palette`) grows every role from one seed
colour.

The `shape` tokens hold, beside the radii and opacities, how a skin's
shapes are cut, edged, joined, outlined and lifted (`contract.shape`):
`corner`, a `{ kind, radius }` for each size (`none`, `small`, `medium`,
`large`, `full`, the last past half the shorter side), the kind `round`,
`chamfer`, `notch`, `square` or `steps` (cut in steps of `edge_grid`);
`edge`, `smooth`, `hard`, `grid` or `pixel`, and `edge_grid`, the grid in
px a grid or pixel edge snaps to (on a pixel edge an outline is whole cells
thick, a shadow hard and a corner no deeper than a quarter of its box's
shorter side); `seam`, `{ profile, blend }` where shapes join
(`quadratic`, `circular`, `chamfer`, `stairs` or `groove`, and its
radius); `stroke`, `{ width, dash, dash_offset, trim_start, trim_end }`, every
outline a surface draws (the `stroke_*` of *Outlines* under *Fields*); and
`depth`, `shadow`, `glow` and `inner`, each `{ offset_y, blur, spread,
opacity }`, what a surface's `depth` names; `pill`, how what is round-ended or
round is cut: `round`, `cut` (a pill control or a title button at its
size class's corner, a menu's radio a square) or `square` (pills, discs,
dots and bar ends square, a check box too); `lift`, how a card and a boxed
list stand off their ground: `shade` (a soft shade under a faint edge) or
`outline` (a line, no shade); `field`, how a search entry and a spin
button are cut: `box` or `pill`; and `fab`, how a floating action button
is cut: `disc` or `box` (at the small, medium or large size class's
corner, by its size). Base's describe its look: round
corners on its radii, smooth edges, joins that butt, whole lines. Adwaita's
are round with circular fillets, material's round with wide liquid (quadratic) seams, tsugumori's
chamfered and hard, pixel's cut in steps on a 2 px grid. Pixel cuts pills and
outlines cards, tsugumori squares pills and outlines cards, and material's
search fields are pills and its floating action buttons boxes.
`skins.base.tokens` gives `corners(kind, radius)` and `depth(offset_y,
blur, spread, opacity)` to write them; `check.kit` (and so `check.skin`)
names a value the contract does not take, `check.shape(kit)` alone;
`tokens.shape(name)` reads one.

### Focus, keys, popups, lists, channels

The pieces controls stand on are documented where the engine provides
them: focus policies, Tab, focus scopes and the ring under *Focus*;
shortcuts under *Shortcuts*; long press, double click, swipes and pinches
under *Gestures*; popups and the overlay layer under *Overlays*;
recycled lists under *4. Lists*; data channels and plot kinds under *Data
channels*; screen readers under *Accessibility*; mirroring under *Right to
left*; windows under *Applications*; and the theme-free kit under *The
default look* (all in chapter 6). Each archetype's default focus policy:
a press and a disclosure by Tab, a range, plane, selection and collection
strongly (click and Tab), a text field through its input, a popup, scroll,
navigation and shell not at all.

#### Control (the base)

Every archetype is a `Control`: state `hovered`, `down`, `focused`,
`visual_focus` (a keyboard gave it focus: the ring shows), `enabled`,
`mirrored` (right to left: keys and visual positions turn round),
`highlighted`; geometry `padding` and `insets` (and per side), the implicit
size `max(background + insets, content + padding)`; slots `background` and
`content`; `focus_policy`; and `accessible_role`, `accessible_name`,
`accessible_description` with states from its live state.

### Archetypes in Lua

`kit.archetype(name, impl)`, on every kit (`lib.kit.archetype`'s
`define`), registers an archetype written in Lua for this process. It
answers the events morf-kit's archetypes answer -- an event in, the state
it changed and the signals it raised out -- so `lib.kit.control` builds
it, a skin draws its slots (through a widget's alias too), `lib.kit.check`
and the kit's types see it, and its `t` carries what the motion verbs read
(`hovered`, `down`, `press_x`, `press_y`, and `pointer_x`, `pointer_y`
for a skin that asks for them).

A new name joins a contract section (`section`: `widgets`, the default,
`windows` or `editor`) with the widgets it lists, each made by
`widgets.<name>` like any other. A name morf-kit has replaces its
archetype for every control made after: the replacement takes at least
the native's settings, signals, keys and slots, and registration fails
naming what it lacks. A refused impl changes nothing.

| field | |
|---|---|
| `settings`, `signals`, `keys`, `slots` | its contract, as morf-kit's lists are; the base's settings (`enabled`, `mirrored`, `highlighted`) and signals (`pressed`, `released`) are every archetype's, and `background` comes first and `content` last unless listed |
| `role` | its accessible role, or `{ default, checkable, widgets = { [widget] = role }, item }`; a replacement giving none keeps the native's, a new archetype is a `group` |
| `state` | its live state, with each field's first value, beside the base's (`hovered`, `down`, `focused`, `visual_focus`, `enabled`, `mirrored`, `highlighted`, `pressed_x`, `pressed_y`) |
| `widgets`, `section`, `adw` | its widgets (names, or `{ name, adw, variants }`), its section and its Adw or GTK model |
| `focus_policy`, `axis` | how its node takes focus (a new archetype with a `key` handler `strong`, else `none`; a replacement the native's) and the axis a finger's drag must take before it reaches `drag` (`x`, `y`, `both`, or a function of the spec) |
| `press(a, x, y, width, height, button, modifiers)` | a press, after the base has set `down`, `pressed_x` and `pressed_y` and raised `pressed` |
| `drag(a, x, y, width, height, modifiers)` | the pointer moving while pressed, in the control (in its skin's `track` slot, when it draws one) |
| `release(a, canceled)` | the press let go, after the base has cleared `down` (and raised `released`, unless `canceled`) |
| `click(a)` | a click: let go where it was pressed |
| `key(a, name, modifiers, text)` | a key while it has focus; true when it used it, else the key goes on to what is around it |
| `focus(a, focused, visual)` | focus coming or going (`visual`: by the keyboard) |
| `pointer(a, kind, dx, dy)` | the pointer `entered` or `exited`, or a `wheel` turn by its steps |
| `tick(a, ms)` | once `a:animate()` is called, every frame the engine's ticker runs, with the milliseconds it moved; false stops it |
| `configure(a, field, value)` | a setting written; without it, a setting that is a state field sets it |
| `accessible(a, role)` | states for a screen reader over those read off the state (`disabled`, `checked`, `value`, `minimum`, `maximum`, `step`, `expanded`, ...) |
| `actions` | what a screen reader may ask (`set_value`, `increment`, `click`, ...), each `(a, value)` and true when done; one it lacks is the key a keyboard user would press |
| `events` | handlers for any other event the kit sends (`long_pressed`, `double_clicked`, `held`, `repeat`); with none, an event the archetype lists as a signal is raised as one |

Each handler is given `a`: `a.state` reads the live state, and a field
written there is a change the event made, sent on to the skin's `t`;
`a.settings` holds the settings as last written; `a:raise(signal, ...)`
raises a signal after the event; `a:animate()` starts `tick`; any other
field is the archetype's own (`a.grab_y` below). A disabled control gets
no presses, drags, clicks, keys, wheel turns or actions. In a debug build,
as morf-kit's own are, raising a signal or using a key the contract does
not list is an error; writing a state field it does not have always is.
Glue that answers keys for a native archetype through a node's
`shortcuts` (a popup menu's arrows and typeahead, a dialog's Return)
passes them through `archetype.own_keys(name, keys)`, which in a debug
build holds each to the archetype's contract (a single character as typed
text) and returns `keys`.

A knob, a rotary range that turns by its keys and by a drag up or down,
and a spring-loaded one turning back to `rest` once let go:

```lua
local kit = require("kit")

local function turn(a, value, how)
  local s = a.state
  local step = s.step > 0 and s.step or 1
  value = math.max(s.from, math.min(s.to, s.from + math.floor((value - s.from) / step + 0.5) * step))
  if value == s.value then return end
  s.value = value
  if how then a:raise(how, value) end
  a:raise("value_changed", value)
end
local STEPS = { Up = 1, Right = 1, Down = -1, Left = -1, Page_Up = 10, Page_Down = -10 }

kit.archetype("Knob", {
  settings = { "from", "to", "step", "value", "rest" },
  signals = { "moved", "value_changed" },
  keys = { "Up", "Down", "Left", "Right", "Page_Up", "Page_Down", "Home", "End" },
  slots = { "dial" },
  role = "slider",
  state = { from = 0, to = 100, step = 1, value = 0, turning = false },
  widgets = { "knob" },
  axis = "y",
  press = function(a, _, y)
    a.grab_y, a.grab_value, a.spring = y, a.state.value, nil
    a.state.turning = true
  end,
  -- 100 px up turns it through its whole range.
  drag = function(a, _, y)
    local s = a.state
    turn(a, a.grab_value + (a.grab_y - y) / 100 * (s.to - s.from), "moved")
  end,
  release = function(a)
    a.state.turning = false
    if a.settings.rest ~= nil then a:animate() end
  end,
  key = function(a, name, modifiers)
    if modifiers ~= "" then return false end
    local s = a.state
    if STEPS[name] then turn(a, s.value + STEPS[name] * s.step, "moved") return true end
    if name == "Home" or name == "End" then turn(a, name == "Home" and s.from or s.to, "moved") return true end
    return false
  end,
  -- Back to rest at its whole range in half a second.
  tick = function(a, ms)
    local s, rest = a.state, a.settings.rest
    if s.turning then return false end
    local at, stride = a.spring or s.value, (s.to - s.from) * ms / 500
    if math.abs(rest - at) <= stride then
      a.spring = nil
      turn(a, rest)
      return false
    end
    a.spring = at + (rest > at and stride or -stride)
    turn(a, a.spring)
    return true
  end,
  actions = { set_value = function(a, v) turn(a, tonumber(v) or a.state.value, "moved") return true end },
})

local widgets = require("lib.kit.widgets")
local gain = widgets.knob { width = 64, height = 64, from = 0, to = 10, value = 5, accessible_name = "Gain",
  on_moved = function(v) morf.log("info", "gain " .. v) end }
local jog = widgets.knob { width = 64, height = 64, from = 0, to = 10, value = 5, rest = 5, accessible_name = "Jog" }
```

A skin draws its `dial` as it draws any slot, here as a field from a
package's drawing module; any `ui.Sdf` content will do:

<!-- morf-check: skip: a module of a skin package, run by the skin's maker -->
```lua
local ui = require("morf.ui")
local tokens = require("lib.kit.tokens")
return function(S)
  S.Knob = {
    dial = function(t)
      local function notch()
        local turn = math.rad(-135 + 270 * (t.value - t.from) / (t.to - t.from))
        local r = math.min(t.width, t.height) / 2 - 10
        return t.width / 2 + r * math.sin(turn) - 4, t.height / 2 - r * math.cos(turn) - 4
      end
      return ui.Sdf { anchors = { fill = true }, fill_color = tokens.role("knob"),
        ui.SdfShape { shape = "circle", anchors = { fill = true } },
        ui.SdfShape { shape = "circle", operation = "subtract", width = 8, height = 8,
          x = function() return (notch()) end, y = function() return select(2, notch()) end },
      }
    end,
  }
end
```

A skin that leaves a slot of a Lua archetype undrawn is not refused:
`check.slots(kit)` lists each such slot (past `background`, `content` and
a replaced native's), or the archetype when nothing draws a new one at all,
and `check.skin`, `morf check --skin` and `morf check --kit` print them as
warnings, with each of the window's own slots (`contract.windows.chrome`)
its `Window` leaves undrawn. A drawing given as one function is taken to
draw every slot.
`library/tests/kit_archetype_knob_spec.lua` holds this knob to its keys,
drag, ticks, screen reader and skins, and
`library/tests/kit_archetype_toggle_spec.lua` a Press written in Lua that
keeps the switch, check button and button working in every shipped skin.

### The archetypes

Each archetype below, as morf-kit gives it: its accessible roles, the settings it
takes, its state (fields of `t`), the signals it raises (each to the spec's
`on_<signal>`), the keys it answers, the slots its skin fills and the widgets made
from it, with their variants -- then how its module is used. Every widget is made
through `lib.kit.widgets`: `widgets.<name> { ... }`.

#### Press (GtkButton)

| | |
|---|---|
| roles | button, toggle_button, switch, check_box, link, menu_item |
| settings | enabled, mirrored, highlighted, checkable, checked, tristate, partial, group, exclusive, allow_none, auto_repeat, repeat_delay, repeat_interval, hold |
| state | checkable, checked, down, enabled, focused, highlighted, hold, holding, hovered, mirrored, partial, pressed_x, pressed_y, visual_focus |
| signals | on_pressed, on_released, on_clicked, on_toggled, on_long_pressed, on_double_clicked, on_hold_canceled, on_schedule_hold, on_schedule_repeat, on_focus_request |
| keys | space, Return, KP_Enter, Left, Right, Up, Down |
| slots | background, content, indicator, icon, label, badge |
| widgets | `button` (suggested, destructive, flat, raised, opaque, pill, circular, osd), `toggle_button` (flat), `check_button` (selection_mode), `switch`, `link_button`, `menu_item`, `tab_button` |

The Press widgets (contract.lua): a press with the settings that make it
what it is -- a toggle button is a checkable press, a check button in a
`group` is a radio button, a menu item of `kind = "check"` toggles -- and
the theme's skin for it. `variant` is the widget's style classes, a
string ("suggested pill") or a list.

```lua
local press = require("lib.kit.archetypes.press")
local node = press.make("button", { label = "Apply", variant = "suggested", on_clicked = apply })
```

`caption` lays a button's legend out between its adornments; `fade` dims
a disabled press whole, caption, icon and ground together. A button's
`use_underline` underlines the letter after an underscore (`mnemonic`
splits a label into those runs), and its `child` (a `button_content`,
say) stands in for its icon and label. A press's live state also holds
`press_x` and `press_y`: where the press holding it down went down in
it, or -1 for a key's press and once it is let go. The default skin pours
a button's pressed tone out from there. `pointer_x` and `pointer_y` are
where the pointer is over it, -1 once it leaves, for a skin whose motion
follows it (`needs_pointer`).

#### Range (GtkRange)

| | |
|---|---|
| roles | slider, spin_button, scroll_bar |
| settings | enabled, mirrored, highlighted, from, to, value, first, second, step, page_step, handle_size, drag_mode, drag_travel, angle_from, angle_sweep, snap, orientation, live, inverted, logarithmic, wrap, wrap_mode, climb_rate, numeric, update_policy, range |
| state | active_handle, angle, down, dragging, enabled, first, first_position, first_visual_position, focused, from, highlighted, hovered, mirrored, position, pressed_x, pressed_y, second, second_position, second_visual_position, to, value, visual_focus, visual_position |
| signals | on_pressed, on_released, on_moved, on_value_changed, on_wrapped, on_invalid |
| keys | Left, Right, Up, Down, Page_Up, Page_Down, Home, End, Tab, ISO_Left_Tab |
| slots | background, track, fill, ticks, handle, second_handle, value_label, increase, decrease, content |
| widgets | `scale` (osd), `spin_button`, `scrollbar` (overlay) |

The Range widgets (contract.lua): `scale` (a slider: `orientation`,
`marks`, `has_origin`, `digits`, and the range's settings -- `step` and
`snap` make it discrete, `logarithmic` a frequency, `live = false` a
seek bar that waits for the release), `spin_button` (its buttons and the
arrows step it; a drag up or down scrubs it) and `scrollbar` (the wheel
goes past it to the view it scrolls). A range raises `on_value_changed`
for each change once it is made, not for the settings it is made with. A
pair's handle set past the other takes it along; one dragged stops at it.

```lua
local range = require("lib.kit.archetypes.range")
local node = range.make("scale", { value = function() return level:get() end, on_moved = set_level })
```

#### Plane (GtkColorChooserWidget)

| | |
|---|---|
| roles | slider |
| settings | enabled, mirrored, highlighted, x_from, x_to, y_from, y_to, step_x, step_y, x, y, y_up, spring, polar, rest_x, rest_y, constraint |
| state | down, dragging, enabled, focused, highlighted, hovered, mirrored, position_x, position_y, pressed_x, pressed_y, visual_focus, visual_x, visual_y, x, y |
| signals | on_pressed, on_released, on_moved, on_value_changed |
| keys | Left, Right, Up, Down, Page_Up, Page_Down |
| slots | background, field, crosshair, handle, content |

The Plane: a point moved over two ranges at once. It is a part of
`color_chooser`, its saturation-value plane, and of nothing else.

```lua
local plane = require("lib.kit.archetypes.plane")
local node = plane.make("color_plane", { x = 0.5, y = 0.5, hue = function() return 210 end,
  on_moved = function(s, v) end })
```

#### Selection (AdwToggleGroup)

| | |
|---|---|
| roles | tab_list, radio_group, grid, list_box, menu_bar |
| settings | enabled, mirrored, highlighted, count, labels, current, selected, mode, orientation, wrap, follow_focus, reorderable, columns, page, disabled |
| state | count, current, down, enabled, focused, highlighted, hovered, mirrored, pressed_x, pressed_y, selected, visual_focus |
| signals | on_pressed, on_released, on_current_changed, on_selection_changed, on_activated, on_reorder |
| keys | Left, Right, Up, Down, Page_Up, Page_Down, Home, End, space, Return, KP_Enter, ctrl+a, alt+Left, alt+Right, alt+Up, alt+Down, text |
| slots | background, indicator, item, place, container, separator, content |
| widgets | `toggle_group`, `view_switcher`, `inline_view_switcher`, `view_switcher_bar`, `stack_switcher`, `carousel_indicator_dots`, `carousel_indicator_lines`, `view_switcher_sidebar` |

Selections (the Selection archetype): toggle groups, view switchers,
carousel indicators, and the grids and lists composites choose in (a
calendar's days, a colour chooser's swatches, an emoji chooser's grid, a
sidebar's rows). The archetype keeps the current item and the selected
set and answers the keys; this lays out an item per entry of
`spec.items` with the skin's `item` delegate and keeps the current
item's box in the live state, so a skin's `indicator` can travel to it.

```lua
selection.make("toggle_group", {
  items = { "Overview", "Media", "Weather" },     -- or a function
  current = function() return tab:get() end,
  on_current_changed = function(i) tab:set(i) end,
  orientation = "horizontal",                     -- vertical, grid
  columns = 4, gap = 0, item_width = 80, item_height = 36,
})
```

A skin's `item(index, value, s)` builds one entry; `s` reads its state:
`s.current()`, `s.selected()`, `s.hovered()`, `s.down()`, `s.area` (the
entry's MouseArea) and `s.state` (the selection's live state). A skin may
also give `place(index, value)`, the
entry area's own properties (`x`, `width`, `layout`, ...), and
`container()`, the node the entries go in (a Row, a Column or a Grid by
`orientation` otherwise). An entry given as a table may carry its own
`width` and `height`. `spec.item_id(index, value)` names each
entry's area; `spec.delegate(index, value, s)`, when given, draws the
entries instead of the skin (a layout's own swatches); and
`spec.press_activates` makes one tap activate an entry, not only
choose it. An entry is chosen by a completed click or tap: a press only
shows it down (`s.down()`), and a press that becomes a drag or a pan
chooses nothing. A reorderable entry dragged past a neighbour is chosen as
it moves; `spec.on_item_dragged(index, surface_x, surface_y, delta_x,
delta_y, local_x, local_y)` hears each step of the drag. A table entry's `accessible_role` overrides the role its
area takes (a padding cell's "generic"). The live state adds `current_x`,
`current_y`, `current_width`, `current_height`: the current entry's box
within the control. It also adds `hover` (the index of the entry under
the pointer, 0 for none) and `hover_x`, `hover_y`, `hover_width`,
`hover_height`, its box, for a skin that draws one hover for them all.

A toggle group (AdwToggleGroup) takes `toggles` (records from
`widgets.toggle { name, label, icon_name, tooltip, enabled }`), chosen by
`active` (an index) or `active_name`, told with
`on_active_changed(index, name)`. As AdwToggleGroup, each toggle is as
wide as what it shows unless `homogeneous = true` or an `item_width`
says otherwise; `can_shrink = false` keeps labels whole. A
disabled toggle cannot be chosen; a toggle's tooltip shows on hover.
`variant = "round"` makes the trough and the plate pills and `"flat"`
leaves the trough out under a grey plate; an inline view switcher takes
the same two.

#### Popup (GtkPopover)

| | |
|---|---|
| roles | dialog, menu, tooltip, list_box, alert_dialog, status, alert |
| settings | enabled, mirrored, highlighted, modal, dim, focus_on_open, restore_focus, can_close, presentation, placement, close_policy |
| state | can_close, dim, down, enabled, escape, focus_on_open, focused, highlighted, hovered, mirrored, modal, open, outside, placement, presented, pressed_x, pressed_y, restore_focus, visual_focus |
| signals | on_pressed, on_released, on_opened, on_closed, on_close_attempt |
| keys | Escape, Up, Down, Left, Right, Home, End, Return, text |
| slots | dim, background, content, enter, exit |
| widgets | `popover`, `popover_menu`, `popover_menu_bar`, `tooltip`, `dialog`, `alert_dialog`, `bottom_sheet` |

Popups (the Popup archetype) on surfaces of their own and on the engine's
overlay layer: popovers and their menus, tooltips, dialogs, a bottom
sheet, toasts -- and a shell's drawers, tracked where they already are.

```lua
local menu = popup.make("popover_menu", { items = {
  { label = "Copy", icon = "content_copy", on_clicked = copy },
  { label = "Wrap", checked = function() return wrap:get() end, on_toggled = set_wrap },
} })
menu.open(button)            -- beside its anchor; menu.close(), menu.toggle(button)

popup.make("alert_dialog", { title = "Discard?", body = "...", width = 360, root = surface_root,
  buttons = { { label = "Cancel" }, { label = "Discard", destructive = true, on_clicked = discard } } }).open()

popup.toast { text = "Copied", timeout = 2500, root = node }
popup.tooltip(target, "Mute")
```

A popup's own content is `spec.content` (a node), or what its widget
builds from `items`, `title`, `body` and `buttons`; the theme's skin
draws its `background` and says how it comes in (`popup_motion`). An
`alert_dialog`'s title and body are centred and its buttons are as wide
as each other: side by side when every caption fits, else stacked with
the last on top, a destructive one in red on a tint of it. A
`bottom_sheet` (AdwBottomSheet, lib.kit.archetypes.dialog) is as tall as
its `sheet` unless `sheet_height` says, with a 54 by 6 drag handle over
its top, and dims what is under it by twice the shade. A dialog's
`content` is the whole of it, its header bar too, as AdwDialog's child.
`on_opened`, `on_closed(reason)` and `on_about_to_close(reason)` --
returning false keeps it open -- follow it. A dialog's `focus_widget`
takes focus once it opens, and Return activates its `default_widget` (a
function, or a handle's `activate`, `toggle` or `click`) when what has
focus does not take it -- an entry with `activates_default` hands it on;
an alert's `heading_use_markup` and `body_use_markup` read those as
markup, it is as wide as its words (300 to 372 px, 600 with
`prefer_wide_layout`, which keeps its responses side by side while they
fit). `require("lib.kit.uri_launcher").launch(uri, done)` (GtkUriLauncher)
opens a link through the OpenURI portal. `popup.track(node, spec)`
gives a node that stays where it is (a drawer) the same behaviour:
Escape, a press outside, the stack. A tooltip's `spec.when()`, a tracked
read, holds it back while it is false.

A popover, a menu, a drop-down list and a tooltip opened beside an anchor
open on a surface of their own (`lib.kit.archetypes.popup_surface`): an
xdg popup the compositor places by the anchor's rectangle and the
`placement`, flips to the other side or slides along the screen's edge
when it would not fit (`t.flipped` says which side it took), at its
parent's scale, the skin's drawing inside it with 16 px of room round it
for the shadow. A menu, a popover and a drop-down list take the keyboard
while they are open; Escape, a press on the window outside it (or
anywhere the compositor dismisses it) and its items close it, and one
opened from inside another hangs from that one. Closed by an item, by
Escape or from the code, it gives focus back to what had it as it opened,
with the focus ring when it had one; closed by a press outside, focus
stays with what was pressed. Closed, it lets the keyboard go at once and
plays the skin's exit (`popup_motion`'s pose and `linger`) on its
surface, taking no input, and the surface goes once it has played -- at
once with motion reduced; `handle.dismiss()` cuts the exit short. A surface blends as the window it
hangs from and follows it when that changes. With no anchor, where there
are no popup surfaces, or with `popup.surfaces = false` (every popup) or
`surface = false` in a popup's spec, it opens in the window's overlay
layer instead. Dialogs, bottom sheets and toasts stay in the window.

A menu's rows (`lib.kit.archetypes.popup_menu`) take GTK's keys: Up and
Down walk them past a disabled or hidden row and round the ends, Home and
End go to the first and the last, and typing a row's first letters goes
to the next row they begin (held a second for more). A row with
`submenu` -- a list of rows, or `{ items = ... }`, as GMenu's submenu
link -- shows a chevron and opens that menu beside it (`right-start`,
flipped to the left where there is no room) on a press or Right, a
nested surface hanging from its menu's; Left or Escape closes it, a row
in it runs and closes every menu it was opened from, and a menu that
closes closes its submenus first.

```lua
popup.make("popover_menu", { items = {
  { label = "Copy", on_clicked = copy },
  { label = "Share", submenu = { { label = "Mail", on_clicked = open_mail }, { label = "Link", on_clicked = share } } },
} })
```

#### TextField (GtkEditable)

| | |
|---|---|
| roles | text_field, password_text, search_field, text_area |
| settings | enabled, mirrored, highlighted, text, placeholder, echo, read_only, max_length, validator, minimum, maximum, required, revert_on_escape, capture, show_apply_button |
| state | acceptable, can_apply, down, echo, empty, enabled, focused, highlighted, hovered, length, mirrored, placeholder, pressed_x, pressed_y, read_only, revealed, text, visual_focus |
| signals | on_pressed, on_released, on_edited, on_accepted, on_invalid, on_text_changed, on_apply, on_set_text, on_captured |
| keys | any |
| slots | background, field, placeholder, leading, trailing, counter, error, content |
| widgets | `entry`, `password_entry`, `search_entry`, `text_view`, `editable_label` |

Text fields (the TextField archetype) around the engine's text input.

```lua
local node, input = text_field.make("entry", {
  id = "search", width = 300, height = 40, placeholder = "Search",
  on_accepted = run, validator = "number", clear = true,
})
```

`node` is the control, the one to place; `input` the `ui.TextInput`
inside it, which keeps the spec's `id` and every text input property
(`placeholder`, `font_size`, `on_text_changed`, ...). The archetype
validates (`validator`, `minimum`, `maximum`, `required`,
`max_length`), reverts on Escape when asked (`revert_on_escape`), and
reveals a password; the skin draws the field around the input
(`background`, `placeholder`, `trailing` -- a clear or reveal press --,
`counter`, `error`). `inset` (px, or `{ l, t, r, b }`) keeps the input
clear of the skin's edges. `on_edited(text)`, `on_accepted(text)` --
only when acceptable -- and `on_invalid(text)` follow it.

#### Scroll (GtkScrolledWindow)

| | |
|---|---|
| roles | scroll_pane |
| settings | enabled, mirrored, highlighted, scroll_policy_x, scroll_policy_y, snap, item_size, step |
| state | at_end, at_start, bar_x, bar_y, content_height, content_width, content_x, content_y, down, enabled, focused, highlighted, hovered, mirrored, position_x, position_y, pressed_x, pressed_y, size_x, size_y, viewport_height, viewport_width, visual_focus |
| signals | on_pressed, on_released, on_scrolled, on_scroll_to, on_reached_start, on_reached_end |
| keys | Left, Right, Up, Down, Page_Up, Page_Down, space, Home, End |
| slots | background, content, edge_fade, overscroll, scroll_bar_x, scroll_bar_y |
| widgets | `scrolled_window` (undershoot_top, undershoot_bottom) |

GtkScrolledWindow (the Scroll archetype) around the engine's flickable.

```lua
local node, flick = scroll.make("scrolled_window", {
  id = "page", width = 400, height = 300, clip = true,
  ui.Column { ... },                        -- the content
})
```

`node` is the control, the one to place -- it takes no pointer input of
its own --; `flick` the `ui.Flickable` inside it, which keeps the spec's
`id` and flickable properties (`content_y`, `interactive`, ...). The
archetype follows where it has scrolled (`t.position_y`, `t.size_y`,
`t.at_end`, ...), answers the arrows, Page keys, Home, End and Space, and
snaps (`snap = "items" | "pages"`); the skin draws `scroll_bar_x`/
`scroll_bar_y` from that, `edge_fade` and `overscroll`.
`scroll_policy_x`/`_y` say when a bar shows. `on_scrolled(x, y)`,
`on_reached_start`, `on_reached_end` follow it.

A snapping view settles once the scrolling pauses: the archetype picks
the item or page, and the view glides there. A skin moves the view with
`spec.glide(x, y)`, which eases there.

Pulled past an end by a finger the view runs on elastically and settles
back (lib.kit.gesture's `overscroll`; `overscroll = false` keeps it
still). With `on_refresh(done)` a pull past the start let go far
enough holds it there until `done()`, `t.pull` (1 at the threshold)
and `t.refreshing` following it for the skin's `overscroll` slot.
A `sideways` view scrolls across: its pulls run that way, and the wheel
turns it a notch at a time, an item (`item_size`) or a page (`snap =
"pages"`).

#### Collection (GtkListView)

| | |
|---|---|
| roles | list, grid, table, tree |
| settings | enabled, mirrored, highlighted, count, labels, current, selected, mode, orientation, wrap, follow_focus, reorderable, columns, page, disabled, layout, columns_spec, tree_rows, end_margin |
| state | count, current, down, enabled, focused, highlighted, hovered, mirrored, pressed_x, pressed_y, selected, sort_ascending, sort_column, visual_focus, widths |
| signals | on_pressed, on_released, on_current_changed, on_selection_changed, on_activated, on_reorder, on_end_reached, on_expanded_changed, on_sort_changed, on_column_resized |
| keys | Left, Right, Up, Down, Page_Up, Page_Down, Home, End, space, Return, KP_Enter, ctrl+a, alt+Left, alt+Right, alt+Up, alt+Down, text |
| slots | background, header, section_header, row, cell, placeholder_row, footer, empty, loading, content |
| widgets | `list_view` (navigation_sidebar, rich_list), `grid_view`, `column_view` (data_table), `list_box` (boxed_list, boxed_list_separate), `flow_box`, `tree_expander` |

Collections (the Collection archetype): list and grid views, column
views, list and flow boxes, and trees over a model, through the engine's
list view -- only the rows in sight are built, and a row scrolled out
is rebound to the row scrolled in.

```lua
collection.make("list_view", {
  rows = model,                 -- a morf.list_model (or a plain array)
  width = 300, height = 400, row_height = 36,
  size_field = "height",        -- rows that say how tall they are
  kind_field = "kind",          -- delegates only reused within a kind
  on_activated = function(i) end, on_end_reached = load_more,
})
collection.make("column_view", { rows = files, columns = {
  { key = "name", title = "Name", width = 220, sortable = true },
  { key = "size", title = "Size", width = 90, sortable = true } },
  on_sort_changed = function(key, ascending) end })
collection.make("tree_expander", { tree = { { key = "a", label = "A", children = { ... } } } })
```

The skin draws each row with its `row(row, s)` builder -- returning a node
and an updater `function(row)` that rebinds it -- where `s` reads the
row's state as it is now bound: `s.index()`, `s.current()`,
`s.selected()`, `s.hovered()`, `s.down()`, and in a tree `s.depth()`,
`s.expandable()`, `s.expanded()`; a table's cells come from the skin's
`cell(row, column, s)` and its header from `header(column, t)`. A spec's
own `delegate(row, s)` (returning node and updater too) draws the rows
instead.

Over the rows the skin draws the collection's state, each slot only when
the spec calls for it: `loading` while a lazy tree node's children load
(`load_children`), `placeholder_row` until a paged list's
(`on_end_reached`) first rows come, `section_header` naming the current
row's `section` for rows that carry one, `footer` counting the chosen
rows while more than one is, and `content` the focus ring round the view
while it holds the keyboard with no row current. Base draws them
(`skins/base/draw/collection_slots.lua`, a busy bar, placeholder rows,
pinned bars and a ring); a skin passes its own marks to the same drawings
or draws its own.

#### Disclosure (GtkExpander)

| | |
|---|---|
| roles | button, group |
| settings | enabled, mirrored, highlighted, expanded, enable_expansion, animated, group |
| state | animated, checked, down, enable_expansion, enabled, expanded, focused, highlighted, hovered, mirrored, pressed_x, pressed_y, visual_focus |
| signals | on_pressed, on_released, on_toggled, on_expanded, on_collapsed, on_clicked, on_focus_request |
| keys | space, Return, KP_Enter, Left, Right, Up, Down |
| slots | background, header, indicator, content |
| widgets | `expander`, `revealer` |

Disclosures (the Disclosure archetype): GtkExpander, GtkRevealer, and
the header of an expander row.

```lua
local node, t = disclosure.make("expander", {
  title = "Advanced", width = 320, header_height = 40,
  content = ui.Column { ... },         -- shown while expanded
  expanded = false, group = "settings", -- one open at a time
  on_toggled = function(open) end,
})
```

The header is the control: a press, Space or Return toggles, Left and
Right close and open. The skin draws `header` (the row's look, given
`spec.title`), `indicator` (the chevron) and `background`; the content
is the spec's, clipped under the header, the whole growing and shrinking
with it (closing, the content is cut away from below as it shrinks). A
revealer has no header and takes no focus: `expanded` (a binding) shows
its content, which fades in and out as it moves. With `transition_type =
"slide_down"` (AdwBanner's) it pours down instead: the content shows
through a liquid front that hangs in drops just short of the edge, and
it drains back up the same way.

#### Drag (GtkGesture)

| | |
|---|---|
| roles | group, splitter, grip |
| settings | enabled, mirrored, highlighted, mode, axis, threshold, minimum, maximum, extent, swipe_distance, swipe_speed, value |
| state | active, delta_x, delta_y, down, enabled, focused, highlighted, hovered, mirrored, pressed_x, pressed_y, value, visual_focus |
| signals | on_pressed, on_released, on_drag_started, on_dragged, on_moved, on_dropped, on_swiped, on_confirmed, on_reorder |
| keys | Left, Right, Up, Down, alt+Left, alt+Right, alt+Up, alt+Down, Return, KP_Enter |
| slots | background, handle, ghost, drop_indicator, content |
| widgets | `paned` (wide), `window_handle`, `drag_source`, `drop_target` |

Drags (the Drag archetype): GtkPaned, GtkWindowHandle, GtkDragSource,
GtkDropTarget, and the swipe a carousel or a toast is let go by.

```lua
drag.make("paned", { start_child = list, end_child = detail, width = 800, height = 500,
  position = 0.35, minimum = 0.2, maximum = 0.8, on_moved = function(ratio) end })
drag.make("window_handle", { width = 400, height = 46, on_dragged = move_by })
drag.make("drag_source", { payload = { ["text/plain"] = "hello" }, width = 120, height = 40,
  on_transferred = function(dropped) end })
drag.make("drop_target", { keys = { "text/plain" }, on_dropped = function(drop) end, width = 200, height = 120 })
drag.swipe(card, { on_swiped = function(direction) dismiss() end })  -- on a node of the layout's
```

The control is the handle; the skin draws `handle`, `ghost` and
`drop_indicator`. With `follow = true` (a reorderable row, a tile
carried round a grid) the control moves with the drag and springs back
once let go, riding in a holder `make` returns in its place, which takes
the spec's `x`, `y`, `anchors`, `z`, `visible` and `behavior`: `x`
and `y` given as bindings are its place, so one the layout moves while
it is carried stays under the finger, and `armed` (a binding) has the
control in it only while it holds. `drag.swipe` gives a layout's own node the swipe: a
headless Drag it feeds the pointer to, which moves the node with the
finger, lets it go past its distance or speed, and springs it back
otherwise.

#### Navigation (AdwNavigationView)

| | |
|---|---|
| roles | group, tab_panel |
| settings | enabled, mirrored, highlighted, mode, pages, current, wrap, next_page, records |
| state | can_go_back, can_go_forward, can_pop, current, depth, direction, down, enabled, focused, highlighted, hovered, mirrored, pressed_x, pressed_y, previous, previous_title, stack, title, visual_focus |
| signals | on_pressed, on_released, on_current_changed, on_pushed, on_popped, on_replaced, on_get_next_page |
| keys | alt+Left, alt+Right, XF86Back, XF86Forward, Escape, ctrl+Tab, ctrl+ISO_Left_Tab, Left, Right |
| slots | background, page, transition, back, indicator, content |
| widgets | `navigation_view`, `view_stack`, `stack`, `carousel`, `tab_view` |

Navigations (the Navigation archetype): AdwNavigationView's push and
pop, AdwViewStack, GtkStack, AdwCarousel and AdwTabView.

```lua
local node, nav = navigation.make("navigation_view", {
  width = 400, height = 600, current = "settings",
  pages = { settings = build_settings,                          -- builders or nodes,
    sound = navigation.page { title = "Sound", can_pop = true, child = build_sound } },
  get_next_page = function() return "sound" end,                -- Alt+Right's page
})
nav.push("sound") ; nav.pop() ; nav.go("settings") ; nav.back()
nav.pop_to_tag("settings") ; nav.replace_with_tags { "settings", "sound" }
nav.visible_page() ; nav.previous_page() ; nav.find_page("sound")   -- { tag, title, can_pop }
```

Escape, Alt+Left, a mouse's back button and a swipe from the start edge
pop a page whose `can_pop` holds, wherever focus is inside it (its
shortcuts); `header_bar { navigation = nav }` shows a back button and the
page's title. A view stack's pages may carry `title`, `icon_name`,
`badge_number`, `needs_attention` and `visible`; `view_switcher { stack
= nav }` lists them, with `policy = "wide"` or `"narrow"`. Ctrl+Tab cycles a
switcher. A
page is built when first shown and kept -- its scroll and focus with it
-- while it is in the stack.

The skin moves a change of page; `animate_transitions = false` (a
navigation view) or `enable_transitions = false` (a view stack) cuts
instead, `transition_duration` sets a stack's time and
`nav.transition_running()` says one is under way. A page's
`on_showing`, `on_shown`, `on_hiding` and `on_hidden` follow it, the
second pair once the move has landed; `pop_on_escape = false` leaves
Escape to what is around. `nav.visible_page_tag()` (or
`visible_child_name()`) and `nav.visible_child()` give the shown page.

A `carousel` is lib.kit.archetypes.carousel, over morf-kit's Carousel
archetype: its pages stand side by side along a strip and a fractional
position (`car.position()`, 0 the first page) moves across them -- with
a swipe, a mouse drag (`allow_mouse_drag`), the wheel
(`allow_scroll_wheel`, a page a step), its arrows and keys -- a spring
(`scroll_params`) carrying it to rest on a page, which raises
`on_page_changed`. Its dots or lines follow the position as it moves.
`car.scroll_to(i, animate)`, `car.append`, `car.insert(page, at)`,
`car.remove(i)` and `car.reorder(from, to)` keep the shown page in view;
`spacing`, `allow_long_swipes`, `reveal_duration` and `interactive` are
libadwaita's.

A `tab_view` is lib.kit.archetypes.tabs, over morf-kit's Tabs archetype:
pinned pages come first (`view.set_page_pinned`) and a reorder stays
within its part; `view.close(i)` asks `on_close_page(page)` first (true
closes, false keeps, nil waits for `view.close_page_finish(page,
confirm)`); `view.transfer_page(page, other)` and `view.create_window(page)`
move a page to another view (`view.is_transferring_page()` while it
goes); `on_page_attached`, `on_page_detached` and `on_page_reordered`
get the page and its position. `menu_model` (items, or
`function(page)` giving them) is the tab's right-click menu;
`on_setup_menu(page)` runs before it opens and `on_setup_menu(nil)` after
it closes. A pinned tab without an icon shows `default_icon`. Ctrl+Tab, Ctrl+Page Up/Down, Ctrl+Home/End,
their Shift forms and Alt+digits are AdwTabViewShortcuts (`shortcuts`).
A page's `indicator_icon`, `loading` and `needs_attention` show on its
tab; `page.set(field, value)` changes them. The skin's `transition(from, to, direction,
done)` moves the pages and calls `done()` once they have landed; without
one the new page slides in from its side.

#### Shell (AdwApplicationWindow)

| | |
|---|---|
| roles | application |
| settings | enabled, mirrored, highlighted, breakpoints, layouts, collapse_below, inspector_below, regions, width, sidebar, split, sidebar_width, sidebar_width_fraction, min_sidebar_width, max_sidebar_width, pin_sidebar, collapsed, show_sidebar, show_content, top_bar_style, bottom_bar_style, reveal_top_bars, reveal_bottom_bars, extend_content_to_top_edge, extend_content_to_bottom_edge |
| state | bottom_bar, bottom_bar_style, collapsed, down, enabled, extend_content_to_bottom_edge, extend_content_to_top_edge, focused, highlighted, hovered, inspector_shown, layout, mirrored, pressed_x, pressed_y, region, reveal_bottom_bars, reveal_top_bars, show_content, sidebar_open, sidebar_width, top_bar_style, visual_focus, width |
| signals | on_pressed, on_released, on_breakpoint, on_collapsed, on_sidebar_toggled, on_show_content, on_region |
| keys | F9, ctrl+b, F6, Escape, XF86Back, alt+Left, alt+Right |
| slots | background, header_bar, toolbar_top, banner, sidebar, content, inspector, toolbar_bottom, bottom_bar, toasts |
| widgets | `application_window`, `header_bar` (flat), `toolbar_view` (raised, flat), `navigation_split_view`, `overlay_split_view`, `breakpoint_bin`, `clamp`, `multi_layout_view` |

Application shells (the Shell archetype): AdwApplicationWindow, its
toolbar view and split views -- a window's header bar, sidebar, content, inspector, bottom bar, banner
and toasts, arranged for the window's width and rearranged as it
narrows.

```lua
local node, app = shell.make("application_window", {
  width = function() return win.width end, height = function() return win.height end,
  header_bar = header, sidebar = list, content = page, inspector = details,
  bottom_bar = tabs, banner = notice, toasts = stack,
  sidebar_width = 280, inspector_width = 300, breakpoints = { 600, 900 },
  on_breakpoint = function(layout) end,
})
app.toggle_sidebar()
```

A navigation split view collapses into two pages instead -- the sidebar,
then the content over it (`app.show_content()`; Escape, Alt+Left or a
swipe back; `header_bar { navigation = app.navigation }` shows the back
button) -- and an overlay split view's drawer may stand at the end
(`sidebar_position`), keep its place across a collapse (`pin_sidebar`) and
be swiped in and out. `sidebar_width_fraction` (0.25 for both without a
`sidebar_width`), `min_sidebar_width` and `max_sidebar_width` size the
sidebar to the window.

`breakpoint_bin`, `clamp` and `multi_layout_view` are
lib.kit.archetypes.adaptive's: a bin applying setters at its
breakpoints, a clamp easing its child to `maximum_size` past
`tightening_threshold` (either, and `unit`, a value or a binding;
`adaptive.clamp_size(spec, room)` gives the width it would allow), and a
view moving `children` between named `layouts` by their slots.

Wide, the sidebar stands beside the content and the inspector beside it
on the other side; under the first breakpoint the sidebar becomes a
drawer over the content with a scrim (Escape or a press outside shuts
it) and the bottom bar takes its place; under the last the inspector
hides. F9 and Ctrl+B toggle the sidebar, F6 and Shift+F6 move between
the regions. A toolbar view's bars (`header_bar` and `toolbar_top` at the
top, `toolbar_bottom` at the bottom) take `top_bar_style` and
`bottom_bar_style` (AdwToolbarStyle: "flat", its default, "raised",
"raised_border"), slide away with `reveal_top_bars` and
`reveal_bottom_bars` false (`app.reveal_top_bars(on)`), and the content
runs under them with `extend_content_to_top_edge` and
`extend_content_to_bottom_edge`. The regions are landmarks: navigation, main and
complementary to a screen reader. The skin draws `background` and may
decorate `sidebar`'s edge; a `banner` lies on the skin's `banner` ground
(base's the accent's tint over a hairline); the parts are the
configuration's.

### Shell archetypes

What a desktop shell is made of, from morf-kit's desktop state machines, in
the same tables: each for the surface it names, made through
`lib.kit.widgets` like the rest. Every skin draws every slot of each, the
base's in `skins/base/draw/desktop/`, a package's own over them
(`check.shell(kit)` lists what a kit leaves undrawn).

#### Panel

| | |
|---|---|
| roles | toolbar |
| settings | enabled, mirrored, highlighted, edge, size, exclusive, autohide, hide_delay, peek |
| state | autohide, down, edge, enabled, exclusive, exclusive_zone, focused, hide_in, highlighted, hovered, mirrored, offset, orientation, peek, pressed_x, pressed_y, revealed, serial, size, visual_focus |
| surface | a bar along an edge of the screen |
| signals | on_pressed, on_released, on_revealed, on_zone_changed |
| keys | none |
| slots | frame, background, separator, handle, content |
| widgets | `panel` |

Panels (the Panel archetype): a bar along an edge of the screen -- a top
bar, a side panel -- keeping windows clear of it and hiding until the
pointer comes to its edge.

```lua
local node, t, ctl = widgets.panel {
  edge = "top", size = 32, exclusive = true, autohide = false,
  start = { menu }, center = { widgets.label { text = "12:00" } }, ["end"] = { button },
  on_zone_changed = function(px) end,
}
```

Unless the configuration places it, it lies along `edge` of what it is
in (the edge it is made with), `size` thick; hidden, it slides off that
edge but for `peek` px. Its sections -- `start`, `center` and `end`,
lists of nodes -- sit at the start, the middle and the end of the skin's
`content` slot, `spacing` (6) apart. The skin draws `background`,
`separator` (along the side that faces the screen) and `handle` (while
it is hidden). `ctl.edge_reached()` (the pointer at the screen's edge)
shows it; `ctl.hold(on)` keeps it shown while a popup of its own is open.
With `ground = false` it draws neither `background` nor `separator` and
lies on what is under it -- a rail on a frame's band. With `placed = true`
each section fills the `content` slot and its nodes keep the places the
configuration gives them -- a bar whose own layout places its modules.

A panel can draw a screen frame. Its `frame` slot draws nothing unless
the configuration gives `frame`; given, the skin carries the panel's
ground round a box as one field with an opening cut in it, in place of
`background` and `separator`, and joins the configuration's shapes to
that field with its seam, so a drawer's background grows out of the frame
(*Fields* draws one by hand).

```lua
local drawer = ui.Item { x = 200, y = 42, width = 300, height = 160 }
local node = widgets.panel {
  anchors = { fill = true }, exclusive = false,
  frame = {
    id = "frame",
    opening = { anchors = { fill = true, margins = 10, top_margin = 42 } },
    shapes = { ui.SdfShape { shape = "box", radius = 18, operation = "smooth_union", blend_group = 1, track = drawer } },
    on_drawn = function(field, opening) opening.radius = 24 end,
  },
}
```

| key | what it says |
|---|---|
| `id` | the field's id; its ground is `<id>-ground`, its opening `<id>-opening` and a skin's marks over it `<id>-marks` |
| `box` | the frame's box: an `Item`'s placement in the panel's space (`x`, `y`, `width`, `height` or `anchors`, values or bindings); the panel's own box unless given |
| `opening` | the opening's `SdfShape` properties in the frame's box: `x`, `y`, `width` and `height` (or `anchors`), values or bindings, and a `radius` or `corner` to set over the skin's; without it, no opening |
| `shapes` | `SdfShape`s joined into the field, kept across a skin switch: a `smooth_union` meets the ground with the skin's seam |
| `on_drawn` | `function(field, opening, marks)`, each time the skin draws the frame: the field, the opening and what the skin draws over them (or `nil`), for the configuration to animate |

The panel is then hit where the ground is, so a frame over the whole
screen lets the pointer through its opening. Base carries the header
bar's ground round an opening cut at the large corner; adwaita the top
bar's, in 12 px circular fillets; material the surface tone round a
rounded opening with circular seams and a shadow cast inward; pixel the
bar's tone round a stepped opening on a hard shadow; tsugumori the
surface tone round a square opening, joined without a seam, with a ruler
along each side of the opening whose ticks `S.frame_ruler(edge, from,
to)` places (`{ at, length, major }` each; a package's drawing replaces
it to pace them). A skin draws the slot with `draw.frame` (*Surfaces*).

#### AppDock

| | |
|---|---|
| roles | toolbar |
| settings | enabled, mirrored, highlighted, items, focused, edge, autohide, hide_delay, magnify, reach |
| state | attention, autohide, count, cursor, down, edge, enabled, focused, hide_in, highlighted, hovered, hovered_item, magnify, mirrored, orientation, pointer, pressed_x, pressed_y, reach, revealed, running, serial, visual_focus |
| surface | a dock or taskbar of applications |
| signals | on_pressed, on_released, on_activated, on_launched, on_context, on_revealed |
| keys | Left, Right, Up, Down, Home, End, Return, KP_Enter, space, Menu, shift+F10 |
| slots | background, item, indicator, content |
| widgets | `app_dock`, `taskbar` |

Docks of applications (the AppDock archetype): launchers and running
apps along an edge, the ones near the pointer magnified; a taskbar is the
same drawn as a bar.

```lua
widgets.app_dock {
  items = { { name = "Files", icon = "folder", running = true } },
  focused = 1, edge = "bottom", magnify = 1.5,
  on_activated = function(i) end, on_launched = function(i) end,
  on_context = function(i) end,
}
```

`items` (a list, or a binding of one) are the apps: `name`, `icon`
(symbolic) or `picture` (a file, or an icon theme's name), `running`,
`attention`. The skin draws `background`, `item(i, entry,
s)` for an app and `indicator(i, entry, s)` for its running mark, with
`s.focused()`, `s.running()`, `s.attention()`, `s.cursor()` (the keys
are on it) and `s.scale()` (its magnification, 1 at rest). Each app is
`item_size` (48) square at rest -- `item_width` wide when given (a value
or a binding: a taskbar's button with its title) -- `spacing` (6) apart,
`padding` (8) inside the ground; `item_id(i, entry)` names each (else
`<id>-item-<i>`), and `item_tooltip(i, entry)` gives each its tooltip
(a text, a binding or a spec as `popup.tooltip` takes; nil for none),
opening away from the edge after `tooltip_delay` ms (600). A primary
press activates an app, a middle one opens another window
(`on_launched`), a secondary one or a long press asks for its menu
(`on_context`); `ctl.hold(on)` keeps a hiding dock shown meanwhile.

#### Launcher

| | |
|---|---|
| roles | dialog |
| settings | enabled, mirrored, highlighted, query, count, current, wrap, page, skip, stepping |
| state | count, current, down, empty, enabled, focused, highlighted, hovered, mirrored, page, pressed_x, pressed_y, query, skip, stepping, visual_focus, wrap |
| surface | an application launcher or run prompt |
| signals | on_pressed, on_released, on_query_changed, on_current_changed, on_activated, on_dismissed, on_step_requested |
| keys | Up, Down, Tab, ISO_Left_Tab, ctrl+n, ctrl+p, Page_Up, Page_Down, Return, KP_Enter, Escape |
| slots | background, caption, field, filters, highlight, result, empty, content |
| widgets | `launcher` |

Launchers (the Launcher archetype): a query field over the results it
finds -- an application launcher, a run prompt.

```lua
widgets.launcher {
  results = function() return query:get() == "" and {} or apps end, -- { title, subtitle, icon, picture }
  placeholder = "Search", width = 520, rows = 8,
  on_query_changed = function(text) query:set(text) end,
  on_activated = function(i) launch(i) end,
  on_dismissed = function() close() end,
}
```

Typing goes to the query field, which keeps the keyboard; Up and Down
(Tab, Ctrl+N and Ctrl+P too) walk the results, Page Up and Page Down by
a page, Return opens the current one, Escape clears the query, then
closes. A press on a result opens it. The skin draws `background`,
`caption` (over the field), `field` (the query's box, which the input
goes in, `field_inset` (40) from its start and `field_inset_end` (12)
from its end), `filters` (under the field), `highlight` (on the current
result, at `t.current_y`, `t.current_height` tall), `result(i, entry,
s)` for each result and `empty` (while nothing is found). It lays out
`padding` (12) round, then `caption_height` (0) and `spacing` (8) under
it when there is a caption, `field_height` (44) and `spacing` under
the field, `filters_height` (0) and `spacing` when there are filters,
and the list: `list_height` (a number or a binding), else
`fit(total)` of the rows' whole height, else `rows` (8) of
`row_height` (44). The list scrolls by `t.scroll_y` (`t.scroll` rows
wholly above it, `t.content_height` the rows' whole height), keeping the
current result in view and a skipped one right over it; `t.caption_y`, `t.field_y`, `t.filters_y`, `t.list_y`
and their heights say where the skin draws. Returns the node, the input,
`t` and the control's handle.

A result shows its `picture` (a file, or an icon theme's name) where
that is found, else its `icon`, a symbolic one. Its own `height`, else `row_heights[kind]`, else `row_height`,
sizes its row, `row_spacing` (0) apart. Only the rows in sight, and
`overscan` (3) rows' height either side, are built. Results with a `key`
keep their rows while the key stays, so a skin's entering motion runs for new rows
only; `s.at()` and `s.entry()` say where a kept row is and what it
shows now, and `s.new` whether its result is new to the results (a row
brought into sight by scrolling is not). A result with `skip`, or whose `kind` is in `skip_kinds`
(headings, separators), is never current: the keys and the pointer pass
over it. `step(current, step)` says where a step key goes (`nil`: the
usual step; the launcher raises `on_step_requested` for it).
`on_key(keysym, text, modifiers, repeat, name)` hears every key first,
Return and Escape among them, and keeps those it returns true for;
`on_key_released` and `input` (more of its properties) go to the
query's field, and `list` (more properties: an id, `on_panned`) to the
list's box. `caption` and `filters` are nodes of the
configuration's: a heading over the field, chips under it. The handle
adds `view` (the list's box), `rows()` (`{ index, node, face }` for
each row built, in order) and `scroll_to(y, loose)` (`loose`: past the
ends, as a pull does).

```lua
local caption = require("morf.ui").Item { height = 24 }
widgets.launcher {
  results = { { key = "h", kind = "heading", title = "Apps" }, { key = "files", title = "Files" } },
  skip_kinds = { "heading" }, row_heights = { heading = 28 },
  caption = caption, caption_height = 24,
  on_key = function(_, _, _, _, name) return name == "Tab" end,
}
```

#### Workspaces

| | |
|---|---|
| roles | tab_list |
| settings | enabled, mirrored, highlighted, count, current, occupied, urgent, orientation, wrap, target |
| state | count, current, down, dragged, enabled, focused, highlighted, hovered, hovered_item, mirrored, occupied, orientation, over, pressed_x, pressed_y, target, urgent, visual_focus, wrap |
| surface | a bar's workspace indicator |
| signals | on_pressed, on_released, on_activated, on_reactivated, on_secondary_pressed, on_rename_requested, on_reorder_requested |
| keys | Left, Right, Up, Down, Home, End |
| slots | background, indicator, item, content |
| widgets | `workspace_indicator` |

Workspace indicators (the Workspaces archetype): a mark per workspace,
the current one picked out, those with windows and those asking for
attention marked.

```lua
widgets.workspace_indicator {
  count = 5, current = 2, occupied = { 1, 3 }, urgent = { 4 },
  on_activated = function(i) go_to(i) end,
}
```

A press, the wheel and the arrow keys ask for a workspace
(`on_activated`); `current` is what the compositor answers, and a press
on the current one says `on_reactivated(i)`. The skin draws
`background`, `item(i, s)` for each (`s.current()`, `s.occupied()`,
`s.urgent()`, `s.target()`) and `indicator`, which travels to the
current one's box (`t.current_x`, `t.current_y`, `t.current_width`,
`t.current_height`). An item is `item_width` by `item_height` (24 by
24, values or bindings, so an indicator sized from its screen follows
it), `spacing` (4) apart, `padding` (4) inside; `names` (a list, or a
function of `i` read live) are what a screen reader calls them. A switch
passes the indicator through the kit's `workspace` verb (*Motion
verbs*), which a skin's motion overrides to move its own marks.

`place(i)` stands workspace `i` at a box of its own instead (`x, y,
width, height`, numbers or bindings), the indicator reaching as far as
its farthest box, and `item_content(i, s)` gives a node that rides over
the skin's item, such as a map of the workspace's windows. Each of these is heard only when its handler is given: a
secondary press says `on_secondary_pressed(i, x, y)` (where it was
pressed, on the surface), a double press `on_rename_requested(i)`, and
a drag from one item onto another `on_reorder_requested(from, to)`.
`target` names the workspace something the configuration drags is over
(0 for none); the skin marks it, and the one a drag of the indicator's
own is over, as `s.target()`.

```lua
local over = morf.signal("desks.over", 0)
widgets.workspace_indicator {
  count = 3, current = 1, width = 600, height = 160,
  place = function(i) return (i - 1) * 200, 0, 180, 120 end,
  item_content = function(i) return require("morf.ui").Item { id = "desk-map-" .. i } end,
  target = function() return over:get() end,
  on_rename_requested = function(i) print("rename", i) end,
  on_reorder_requested = function(from, to) print("move", from, "to", to) end,
}
```

#### TrayItem

| | |
|---|---|
| roles | button |
| settings | enabled, mirrored, highlighted, status, item_is_menu, has_menu |
| state | attention, down, enabled, focused, has_menu, highlighted, hovered, item_is_menu, menu_open, mirrored, pressed_x, pressed_y, status, visual_focus |
| surface | a StatusNotifier item in a bar |
| signals | on_pressed, on_released, on_activated, on_secondary_activated, on_menu_requested, on_scrolled |
| keys | Return, KP_Enter, space, Menu, shift+F10 |
| slots | background, icon, badge, content |
| widgets | `tray_icon` |

Tray icons (the TrayItem archetype): a StatusNotifierItem in a bar. A
primary press activates it (or asks for its menu when it is only a
menu), a middle press is its secondary activation, a secondary press
asks for its menu, and the wheel scrolls it.

```lua
widgets.tray_icon {
  icon = "network_wifi", title = "Network", status = "active", has_menu = true,
  on_activated = function() end, on_menu_requested = function() open_menu() end,
}
```

`size` (28) square. The skin draws `background` (its hover and press
wash), `icon` (`spec.icon`), `badge` (while it needs attention) and
`content`, where a `child` the configuration gives goes.
`ctl.menu(open)` tells it its menu opened or closed.

#### Notification

| | |
|---|---|
| roles | status |
| settings | enabled, mirrored, highlighted, urgency, timeout, actions, resident, expanded |
| state | actions, dismissed, down, enabled, expanded, focused, highlighted, hovered, mirrored, paused, pressed_x, pressed_y, remaining, resident, serial, timeout, urgency, visual_focus |
| surface | one notification, a popup's or a centre's |
| signals | on_pressed, on_released, on_activated, on_action_invoked, on_dismissed, on_toggled, on_long_pressed |
| keys | Delete, BackSpace, Escape, Return, KP_Enter, space |
| slots | background, urgency, icon, close, progress, content |
| widgets | `notification_card` |

Notification cards (the Notification archetype): one desktop
notification -- its app, summary, body and actions, its urgency, and a
timeout held while the pointer or the focus is on it.

```lua
widgets.notification_card {
  app = "Mail", icon = "mail", summary = "New mail", body = "Three new messages",
  urgency = "normal", timeout = 6000,
  actions = { { key = "open", label = "Open" } },
  on_action_invoked = function(key) end,
  on_dismissed = function(reason) end,
}
```

A press activates it (`on_activated`), its close button dismisses it
(reason `"closed"`), an action's button invokes its key (and dismisses
it, `"action"`, unless `resident`); Delete, BackSpace and Escape dismiss
it, space and its chevron expand its whole body. `width` (360),
`padding` (12), `icon_size` (32), `close_size` (24), `app` and `time`
over the summary. The skin draws `background`, `urgency` (its mark),
`icon`, `close` (top right; `t.close_hovered`), `progress` (its
timeout running out: `t.remaining` ms from when `t.serial` last moved)
and `content`, where its text and buttons go. `ctl.dismiss(reason)`,
`ctl.expand(on)` and `ctl.show()` (replaced: its timeout starts again)
drive it. The body shows `lines` (2) lines until it is expanded. Ids:
`<id>-app`, `<id>-summary`, `<id>-body`, `<id>-close`, `<id>-expand`,
`<id>-action-<n>`; `names(part)`, given, names each part instead.
`content` (a node), given, stands in the card in place of its text,
buttons, close and chevron, the card as tall as it is: the timeout, the
keys and the signals stay the card's. A long press is `on_long_pressed`,
and `accepted_buttons` the buttons it hears.

#### NotificationList

| | |
|---|---|
| roles | list |
| settings | enabled, mirrored, highlighted, grouped, peek, owned, headers, has_more, undo |
| state | count, cursor, down, enabled, expanded, focused, grouped, groups, has_more, highlighted, hovered, mirrored, peek, pressed_x, pressed_y, rows, serial, taken, undo, visual_focus |
| surface | the notification centre |
| signals | on_pressed, on_released, on_dismissed, on_cleared, on_activated, on_group_toggled, on_undo, on_load_more, on_section_action, on_section_toggled, on_group_action |
| keys | Up, Down, Home, End, Delete, BackSpace, Return, KP_Enter, space, Left, Right |
| slots | background, header, empty, undo, section, group, more, content |
| widgets | `notification_center` |

Notification centres (the NotificationList archetype): notifications
grouped by their app, the newest group first; a group of several shows
its newest under a header until expanded; each goes alone, a group at
once, or all together.

```lua
local node, center = widgets.notification_center {
  width = 380, title = "Notifications",
  on_dismissed = function(id, reason) end, on_activated = function(id) end,
}
local note = center.add { app = "Mail", summary = "New mail", body = "...", icon = "mail" }
center.dismiss(note) center.clear() center.count()
```

A note is a notification card's spec (lib.kit.archetypes.notification),
its `app` the group it joins; in a centre it stays until dismissed. The
keys walk the rows: Delete dismisses one (or a header's group), Return
activates one or expands a group, Left collapses it. `width` (380),
`padding` (12), `header_height` (40), `empty_height` (64), `spacing`
(8). The skin draws `background`, `header` (`spec.title` across the
top, where a Clear button sits unless `clear_button` is false), `empty`
(while there are none) and `content`, where the rows go, and builds
`group(key, s)` (a group's header over `s.rows`, with `s.title()`,
`s.items()`, `s.expanded()`, `s.toggle()`, `s.dismiss()`,
`s.act(name)`, `s.hidden()` and `s.more()`), `section(section, s)`
(a heading: `s.current()` (the section as given now), `s.title()`,
`s.count()`, `s.items()`, `s.collapsed()`,
`s.alone()`, `s.toggle()`, `s.act(name)`), `undo(s)` (`s.label()`,
`s.count()`, `s.restore()`) and `more(s)` (`s.more()`). Ids:
`<id>-clear`, `<id>-note-<n>`, `<id>-group-<n>`,
`<id>-group-<n>-expand`, `<id>-group-<n>-dismiss`,
`<id>-section-<key>`, `<id>-undo`, `<id>-more`.

A centre can show a list its caller keeps instead:

```lua
local list, more = morf.signal("doc.center.notes", {}), morf.signal("doc.center.more", false)
local node, center = widgets.notification_center {
  items = function() return list:get() end,
  sections = { { key = "later", title = "Snoozed", counted = false,
    actions = { { name = "wake", label = "Wake all" } } } },
  headers = "always", page = 6, has_more = function() return more:get() end,
  card = function(key, note) return { app = note.app, summary = note.summary } end,
  on_dismissed = function(key, reason) end, on_cleared = function(keys) end,
  on_undo = function(keys) end, on_load_more = function(group) end,
  on_section_action = function(key, name) end, on_section_toggled = function(key, folded) end,
}
list:set { { key = 7, app = "Mail", summary = "New mail" }, { key = 8, app = "Mail", section = "later", summary = "Later" } }
center.restore()
```

A note's `key` (`key_by`) names it, `group_by` (a field or a function,
`"app"`) its group and `section_by` (`"section"`) its section; the
centre keeps no copy, and a row whose key stays keeps its card. Its ids
end in keys (`<id>-note-<key>`, `<id>-group-<section>-<key>`) and the
handlers hear keys; a dismissal asks the caller, who takes the note out.
Sections head their notes in order, after those in none: one with no
notes shows nothing, one folded (`collapsed`, the caller's, else its
heading's) holds its notes back, and `counted = false` leaves its notes
out of `count`. `headers = "always"` heads a group of one too; `page`
is how many an expanded group shows until `s.more()` (`on_load_more(key)`);
`has_more` says the caller has more (`on_load_more()`). The last
dismissal, a group's or a clear (`on_cleared(keys)`), comes back by the
undo row or `center.restore()` (`on_undo(keys)`); a centre that owns its
notes puts them back itself, and `undo`, given, is how many the caller
can bring back of what it took out (`undo_label` says what). The undo
row shows when the centre is given `on_undo` or `undo`.
`center.card(key)` is the card a row has while it is laid out, and nil
otherwise.

#### Osd

| | |
|---|---|
| roles | meter |
| settings | enabled, mirrored, highlighted, kind, level, maximum, muted, timeout |
| state | down, enabled, focused, fraction, highlighted, hovered, kind, level, maximum, mirrored, muted, over, pressed_x, pressed_y, remaining, serial, visible, visual_focus |
| surface | volume and brightness pop-ups |
| signals | on_pressed, on_released, on_shown, on_hidden |
| keys | none |
| slots | background, icon, track, fill, value_label, content |
| widgets | `level_osd` |

On-screen displays (the Osd archetype): the volume, the brightness or
another level shown for a moment as it changes, then hidden; held while
the pointer is on it.

```lua
local node, t, ctl = widgets.level_osd { kind = "volume", maximum = 1.5 }
ctl.show("volume", 0.4, false)       -- kind, level, muted: a nil one stays
```

`width` (280) by `height` (56); it shows for `timeout` (1500) ms. The
skin draws `background`, `icon` (`spec.icon`, a name or a function of
the kind and whether it is muted, else one for `t.kind`), `track` and
`fill` (`t.fraction` of it; `t.over` past full), `value_label` and
`content`. It is there while `t.visible`; `ctl.hide()` hides it sooner.
Nodes in the spec's array part ride in `content`, over the drawing.

#### QuickTile

| | |
|---|---|
| roles | toggle_button |
| settings | enabled, mirrored, highlighted, active, toggleable, has_detail, detail_open |
| state | active, detail_open, down, enabled, focused, has_detail, highlighted, hovered, mirrored, pressed_x, pressed_y, toggleable, visual_focus |
| surface | quick settings |
| signals | on_pressed, on_released, on_toggled, on_detail_toggled, on_long_pressed |
| keys | space, Return, KP_Enter, Left, Right |
| slots | background, indicator, icon, label, detail, content |
| widgets | `quick_tile` |

Quick-settings tiles (the QuickTile archetype): a toggle -- Wi-Fi,
Bluetooth, Do Not Disturb -- with, when it has details, an arrow that
opens them.

```lua
widgets.quick_tile {
  icon = "wifi", title = "Wi-Fi", subtitle = "Home",
  active = function() return on:get() end, has_detail = true,
  on_toggled = function(v) on:set(v) end,
  on_detail_toggled = function(open) end,
}
```

`width` (176) by `height` (56); the arrow is `detail_width` (40) at its
end, a press there opening and closing the details. The skin draws
`background`, `indicator` (its on mark, and the line before the arrow),
`icon`, `label` (`spec.title` over `spec.subtitle`), `detail` (the
arrow; `t.detail_hovered`) and `content`. Id: `<id>-detail`. A long press
on it is `on_long_pressed`, and does not toggle it.

#### AuthForm

| | |
|---|---|
| roles | form |
| settings | enabled, mirrored, highlighted, fingerprint, max_attempts, lockout |
| state | attempts, down, enabled, error, finger, fingerprint, focused, highlighted, hovered, length, max_attempts, mirrored, phase, pressed_x, pressed_y, remaining, serial, shake, visual_focus |
| surface | the lock screen and a polkit agent |
| signals | on_pressed, on_released, on_submitted, on_accepted, on_rejected, on_locked, on_ready, on_cleared |
| keys | Return, KP_Enter, Escape |
| slots | background, field, dot, spinner, error, fingerprint, content |
| widgets | `lock_form`, `auth_dialog` |

Password forms (the AuthForm archetype): a lock screen's or a polkit
agent's -- a submit that waits for its answer, a shake and a message
when refused, a lockout after too many tries, a fingerprint reader's
state beside the field.

```lua
local node, form = widgets.lock_form {
  placeholder = "Password", fingerprint = true, max_attempts = 5,
  on_submitted = function(password) check(password, form.result) end,
  on_accepted = function() unlock() end,
}
form.result(false, "Wrong password")    -- the answer: accepted, message
```

The password stays in its input (`form.input`); the archetype hears only
its length (`t.length`), which the skin marks: up to `dots` (16) marks
`dot_size` (10) square, `dot_gap` (4) apart from the field's inset,
each drawn by the `dot(i, s)` builder (`s.on()`: typed that far) and
named `<id>-dot-<i>`. Return submits, Escape clears; the input is read
only while an answer is awaited or the form is locked out. `width`
(300), `field_height` (40), `padding` (12), `field_inset` (12),
`font_size` (the body type's: the input's and its placeholder's). The
skin draws `background`, `field` (the input's box, shaking when
`t.shake` moves), `dot`, `spinner` (while `t.phase` is
`"pending"`), `error` (`t.error`), `fingerprint` (by `t.finger`,
when `t.fingerprint`) and `content`. `form.finger(state)` passes on
the reader's state (`"scanning"`, `"no_match"`, `"matched"`),
`form.clear()` empties it (at once, even while it waits; its phase too
when nothing is awaited), `form.ask()` puts another question after a
wait or a verdict. Accepted, it gives way through the kit's `unlock`
verb, and stands again once the phase moves on.

With `length` (a function) the password is the host's: the form takes
no focus and its input stays empty, the placeholder shown while
`length()` is 0; the form follows `length()`, and `form.submit(n)`
submits (`n`, the length, `length()` by default) where Return would.

#### Greeter

| | |
|---|---|
| roles | radio_group |
| settings | enabled, mirrored, highlighted, users, sessions, user, session, wrap |
| state | down, enabled, focused, highlighted, hovered, mirrored, pressed_x, pressed_y, session, sessions, user, users, visual_focus, wrap |
| surface | a display manager's login screen |
| signals | on_pressed, on_released, on_user_changed, on_user_activated, on_session_changed |
| keys | Left, Right, Home, End, alt+Up, alt+Down |
| slots | background, user, session, content |
| widgets | `greeter` |

Greeters (the Greeter archetype): a login screen's choice of user and
session; the password is an auth form's, given as `form`.

```lua
widgets.greeter {
  users = { { name = "Ada", avatar = "/var/lib/AccountsService/icons/ada" } },
  sessions = { "GNOME", "Sway" }, form = (widgets.lock_form {}),
  on_user_changed = function(i) end, on_session_changed = function(i) end,
  on_user_activated = function(i) end,
}
```

The users stand in a row, `user_size` (96) square, `spacing` (16)
apart: a press chooses one, as do Left and Right (Home, End); a press on
the one chosen activates it (`on_user_activated`). Under them goes
`form`; under that, the session, `session_height` (32) tall: a press
goes on to the next, as does Alt+Down (Alt+Up the one before). The skin
draws `background`, `user(i, entry, s)` for each user
(`s.current()`), `session` (the session's name: `t.session_name`) and
`content`. Ids: `<id>-user-<i>`, `<id>-session`. It returns its node,
`t`, its handle and the session's area, which a host may place elsewhere.

#### Keyboard

| | |
|---|---|
| roles | group |
| settings | enabled, mirrored, highlighted, mode, numbers, lock_within |
| state | alt, ctrl, down, enabled, focused, highlighted, hovered, mirrored, mode, numbers, page, pressed_x, pressed_y, shift, super, visual_focus |
| surface | an on-screen keyboard |
| signals | on_pressed, on_released, on_struck |
| keys | none |
| slots | background, key, preview, alternates, content |
| widgets | `osk` |

On-screen keyboards (the Keyboard archetype): lib.shell.osk's board --
its modes, pages, previews, alternates and repeats -- as a control the
skin draws: `background` (the board's ground), `key(key)` for each
key's face (the `key_face` lib.shell.osk describes), `preview()` and
`alternates()` for the grounds of the preview bubble and the
alternates strip, and `content`, where the keys go.

```lua
local node, kb = widgets.osk {
  width = 900, mode = "full", numbers = false,
  send = require("lib.shell.osk").sender(),   -- where keys go
  on_struck = function(value, kind, mods) end, -- each one, as told
}
kb.mode:set("numbers")
```

The rest of `spec` is lib.shell.osk's options (`metrics`, `look`,
`active`, `on_pattern`, `touch`, `action`, `order`, `names`); `kb` is
its handle. `touch` hears every contact on the board, between its keys
too. `mode = "pin"` is a PIN pad: its keys `<id>.key.pin.letters.<place>`,
in `order()`'s places when given (lib.shell.osk's `PIN` names them).

#### WindowSwitcher

| | |
|---|---|
| roles | list_box |
| settings | enabled, mirrored, highlighted, count, current, wrap, columns |
| state | columns, count, current, down, enabled, focused, highlighted, hovered, mirrored, open, pressed_x, pressed_y, visual_focus, wrap |
| surface | Alt+Tab |
| signals | on_pressed, on_released, on_opened, on_current_changed, on_activated, on_canceled |
| keys | Tab, ISO_Left_Tab, Left, Right, Up, Down, Home, End, Return, KP_Enter, Escape |
| slots | background, highlight, item, title, content |
| widgets | `window_switcher` |

Window switchers (the WindowSwitcher archetype): Alt+Tab -- opened on
the window used before the current one, stepped through while the
modifier is held, committed when it is let go.

```lua
local node, t, ctl = widgets.window_switcher {
  windows = { { title = "Inbox", app = "Mail", icon = "mail" }, { title = "Notes" } },
  on_activated = function(i) focus(i) end,
}
ctl.open(1)          -- Alt+Tab; ctl.open(-1) for Alt+Shift+Tab
```

While open it has the keys: Tab and the arrows step, Home and End, Return
commits, Escape cancels (`ctl.cancel()` from elsewhere), and letting go
of Alt or Super commits (`ctl.release()` says so from elsewhere) unless
`hold` (true) is false; a press on a window commits it. The windows
stand in a row, or rows of `columns`, `item_width` by
`item_height` (120 by 120), `spacing` (8) apart, `padding` (16) round,
over a `title_height` (32) line; `place(i)` instead gives window `i`'s
box, `x, y, width, height` (numbers or bindings). The skin draws
`background`, `highlight` (at `t.current_x`, `t.current_y`,
`t.current_width` by `t.current_height`), `item(i, entry, s)` for each
window, `title` (the current one's, `t.title`) and `content`. It is
there while `t.open`. Ids: `<id>-window-<i>`.

#### Backdrop

| | |
|---|---|
| roles | image |
| settings | enabled, mirrored, highlighted, fit, dim, blur, width, height, source_width, source_height |
| state | blur, dim, down, enabled, fit, focused, height, highlighted, hovered, image_height, image_width, mirrored, pressed_x, pressed_y, scale, serial, source_height, source_width, visual_focus, width, x, y |
| surface | the wallpaper |
| signals | on_pressed, on_released, on_changed |
| keys | none |
| slots | background, image, scrim, content |
| widgets | `wallpaper` |

Backdrops (the Backdrop archetype): a wallpaper -- an image laid over
the output by its fit, under a dimming scrim.

```lua
widgets.wallpaper { source = "/usr/share/backgrounds/a.jpg", fit = "fill", dim = 0.2 }
```

Unless the configuration places it, it fills what it is in.
`source_width` and `source_height` say the image's size, read from the
image when left out. The skin draws `background` (round an image that
does not cover), `image` (`spec.source` at `t.x`, `t.y`,
`t.image_width` by `t.image_height`, tiled when `t.fit` is `"tile"`),
`scrim` (`t.dim`) and `content`, where the configuration's `children`
go. A screen reader passes over it unless `accessible_hidden` is false.

### Display widgets

No input, each drawn by the current theme's skin of its name
(`widgets.<name>(spec)`, through `lib.kit.skin.draw`):

| widget | class | variants |
|---|---|---|
| `label` | GtkLabel | title_1, title_2, title_3, title_4, heading, body, caption, caption_heading, monospace, numeric, dim, accent, success, warning, error |
| `image` | GtkImage |  |
| `avatar` | AdwAvatar |  |
| `spinner` | AdwSpinner |  |
| `progress_bar` | GtkProgressBar | osd |
| `level_bar` | GtkLevelBar |  |
| `battery` |  |  |
| `separator` | GtkSeparator | spacer |
| `status_page` | AdwStatusPage | compact, spinner |
| `shortcut_label` | GtkShortcutLabel |  |
| `window_title` | AdwWindowTitle |  |
| `button_content` | AdwButtonContent |  |
| `box` | GtkBox | card, linked, toolbar, osd, boxed_list, view |
| `frame` | GtkFrame |  |

`battery` is morf's own: a battery's charge and state in a `2 * size` by
`size` box (`size`, the body's height, 16 by default). `charge` is 0..1;
`charging` draws the bolt and fills in the `good` role; `plugged` (on
mains) draws the plug while not charging; on battery the fill takes
`warn` at 20 % or less and `bad` at 10 % or less, with the alert mark;
`saver` draws the leaf beside the mark and fills in `info` where nothing
else colours it; `plain` fills in the ink whatever the state; `mark`
names the mark instead (`"bolt"`, `"shield"`, `"plug"`, `"alert"`, or
`""` for none); `color` is the ink. Each may be a binding. The level
moves by the tokens' `charge` motion, the marks by `mark` and the
colours by `tint` (`draw.timing`), and `<id>-level` is the node whose
width the charge sets. A skin draws it as `kit.skins.battery(spec,
look)` from `lib.kit.battery`'s parts; a package's `after` file may
pass a `look` of `{ tone = function(role) return color end }` to give
a role a colour of its own.

```lua
local widgets = require("lib.kit.widgets")
local level = morf.signal("example.battery", 0.64)
local battery = widgets.battery { id = "battery", size = 16, charging = true,
  charge = function() return level:get() end }
```

### Composites

Shared by every theme, built only from archetypes, in
`library/lib/kit/composites/` (`widgets.<name>(spec)`, or
`require("lib.kit.composites").<name>(spec)`).

#### about_dialog (AdwAboutDialog)

Built from Popup, Navigation.

AdwAboutDialog: an application's name, developer, version, icon and
links, with pages for what is new, its credits and acknowledgements, its
legal text and troubleshooting (Popup, dialog + Navigation).

```lua
local node, about = composites.about_dialog {
  id = "about", root = surface_root,
  app_name = "Morf", version = "0.15", icon = "deployed_code",
  comments = "A UI engine for shells and apps.",
  links = { { label = "Website", url = "https://morf.dev" }, { label = "Report an issue", url = "..." } },
  credits = { { title = "Developers", names = { "Ada", "Linus" } }, { title = "Design", names = { "Grace" } } },
  copyright = "© 2026 The Morf authors", license = "MIT",
  legal = "Permission is hereby granted, ...",
  on_link = function(url) end,              -- or on_activate_link(url): true when handled
}
about.open() about.close() about.show("credits") about.page()
about.add_link("Donate", "https://morf.dev/donate") about.add_credit_section("Sponsors", { "Ada" })
about.add_acknowledgement_section("Thanks", { "Grace" })
about.add_legal_section("Fonts", "© 2026 Adwaita", "mit_x11")
```

libadwaita's names work too: `application_name`, `application_icon`,
`developer_name`, `release_notes` and `release_notes_version` (a "What's
New" page), `support_url` and `issue_url` (links), `debug_info` (a
"Troubleshooting" page), `documenters`, `translator_credits`,
`appdata_resource_path` (a metainfo file's fields, under the given ones),
`other_apps` (`{ appid, name, summary }`, under `other_apps_title`,
"Other Apps by <developer>" by default; `add_other_app`),
`license_type`, `acknowledgements` and `legal_sections` (`{ title,
copyright, license_type, license }`). Sections added after it first
opens are not shown. A link opens through lib.kit.uri_launcher unless
`on_activate_link(url)` returns true or `on_link(url)` takes it.

The first page shows the icon, the name, the developer, the version on
an accent pill and the comments, over a boxed list of the links and one
of the other pages -- "whats_new", "credits", "legal",
"troubleshooting" -- a navigation view whose rows push them, each under
a back button and its title. A page with nothing to say is left out.
`show(page)` goes to a page. Escape or the close button closes the
dialog and focus goes back to what opened it. `inline = true` returns
the dialog as a node to place. Other fields: `width` (360), `height`
(as tall as the first page), `developers`, `designers`, `artists`, `translators` (lists of
names, folded into the credits), `website` (a first link),
`on_closed(reason)`. Ids: `<id>-pages`, `<id>-row-<page>`,
`<id>-link-<n>`, `<id>-back-<page>`, `<id>-close`, `<id>-popup`.

#### accordion

Built from Disclosure.

An accordion: sections that open and close under their headers, one
at a time unless `exclusive = false` -- a disclosure (the Disclosure
archetype) per section, sharing one group.

```lua
local node, accordion = composites.accordion { width = 440, expanded = 1, items = {
  { title = "General", icon = "settings", content = node },
}, on_expanded_changed = function(i, open) end }
```

A press on a header, Space or Return toggles its section; Right opens
and Left closes it (the other way right to left); Tab goes from header
to header. `on_expanded_changed(i, open)` (`on_changed`) hears each
section that opens or closes. The skin draws each header
(`kit.skins.accordion`). The handle: `get_expanded(i)` (`is_open`),
`set_expanded(i, open)`, `toggle(i)`. Ids: `<id>`, `<id>-header-<i>`.

#### action_row (AdwActionRow)

Built from Press; variants: property.

AdwActionRow: a boxed-list row with a `title`, a `subtitle` under it,
prefixes (an `icon` first) before them and suffixes after, as the row
frame says (lib.kit.composites.rows). `on_activated` makes the row a
press, with a chevron at its end unless `chevron = false` or it has a
suffix; `activatable_widget` (a function, or a handle with `activate`,
`toggle` or `click`) is what activating it does too. The `property`
variant reads the subtitle as the value and the title as its name.

```lua
local node, row = composites.action_row { title = "About", on_activated = about }
row.set_subtitle("1.0") row.set_title("About Morf")
```

#### activity_timeline

Vertical activity / event timeline with semantic status dots, rail lines,
timestamps, titles, and descriptions.

#### badge

Badge indicator: pill counter, text tag, or status dot, standalone or
anchored over a child node (icon, button, avatar).

#### banner (AdwBanner)

Built from Disclosure, Press.

AdwBanner: a strip across the top of a page with a `title` (markup with
`use_markup`) and, when given, a button -- `button_style` "default" or
"suggested" (AdwBannerButtonStyle) -- that calls `on_button_clicked`; it
pours into view while `revealed` (a binding) says so, and drains away
again (Disclosure + Press). `title`, `button_label` and `button_style`
may be bindings: an empty or nil label hides the button. `use_underline`
underlines the button's mnemonic letter.

```lua
local node = composites.banner { id = "offline", width = 480, title = "You are offline",
  button_label = "Retry", on_button_clicked = retry, revealed = function() return offline:get() end }
```

Ids: `<id>`, `<id>-button`.

#### bar_chart

Built from Selection.

A bar chart: a bar per entry of `data` (`{ label, value, tone }`) over
grid lines -- a selection (the Selection archetype) of the bars.

```lua
local node, chart = composites.bar_chart { width = 420, height = 200, unit = " ms",
  data = { { label = "A", value = 10 } }, on_activated = function(i, item) end }
```

The pointer over a bar shows its value; Left and Right move between the
bars (their sense following the text direction), Home and End to the
ends, each read out as "label: value"; a press, Return or a double
press activates one: `on_activated(i, item)` (`on_selected`).
`on_current_changed(i)` hears the keys move. `max_value`,
`show_values`, `tone`. Ids: `<id>`, `<id>-bar-<i>`.

#### breadcrumb

Built from Press.

Clickable path / breadcrumb navigation bar with chevron separators.

#### button_row (AdwButtonRow)

Built from Press.

AdwButtonRow: a row that is one centred press, 44 px, its `title` in
bold; `start_icon_name` and `end_icon_name` (or `start_icon`,
`end_icon`) beside it, `on_activated`. `variant` "suggested" fills it
with the accent, "destructive" writes it in the destructive ink.

#### calendar (GtkCalendar)

Built from Selection, Press.

GtkCalendar (composite: Selection days + Navigation months), inline.

```lua
local node, cal = composites.calendar {
  id = "planner", width = 280,
  value = function() return day:get() end,        -- "YYYY-MM-DD"
  on_date_changed = function(date) day:set(date) end,  -- the current day moved
  on_activated = function(date) end,              -- a click or Return chose it
  marked = function(date) return count(date) > 0 end,
}
cal.step(1) ; cal.show("2026-12") ; cal.month() --> "2026-10"
cal.select("2026-12-24") ; cal.get_selected() --> "2026-12-24"
```

The days are a `day_grid` (a Selection: the arrows walk the days,
typing a number jumps to it, Return picks), one per month, in a
view stack that slides one month in as the other goes. The arrows walk
across a month's edge into the next; Page Up and Page Down turn the
month (Shift: the year), keeping the day; Home and End go to the first
and last of the month. A finger across the days carries the month with
it (the skin's `dismiss` verb) and, past a fifth of its width, turns it.

`month` (a month index -- year * 12 + month - 1 -- or "YYYY-MM", or a
binding to either) makes the shown month the configuration's: the
arrows by the title then only ask, through `on_month_changed(month, delta)`.
`first_weekday` (1 Monday .. 7 Sunday), `cell_height`, `header_height`,
`band` (a binding to `from, to` dates drawn as a run, for a range) and
`press_activates` (a click picks, not only moves) are optional; the
calendar is as tall as the month's weeks unless `fit = false`. Ids:
`<id>-previous`, `<id>-next`, `<id>-month-title`, `<id>-day-<date>`.

#### chip

Built from Press.

A chip: a filter, a choice or a tag -- a press (the Press archetype),
checkable while `selectable`, with an optional leading `icon` and, when
`closable`, a remove button.

```lua
local node, chip = composites.chip { label = "Wayland", selected = true,
  on_selected_changed = function(on) end, closable = true, on_removed = function() end }
```

Space and Return toggle a selectable chip (or click it); Delete and
BackSpace remove a closable one. `selected` (`checked`) may be a
binding; `on_selected_changed(on)` (`on_toggled`) hears each change;
`tone` ("accent", "success", "warning", "error", "destructive") tints
it. The handle: `get_selected()`, `set_selected(on)`. Ids: `<id>`,
`<id>-remove`.

#### code_view

Built from Press.

Monospace code block viewer with header bar, language badge, line numbers,
and a one-click Copy button with temporary copied feedback.

#### color_chooser (GtkColorChooserWidget)

Built from Plane, Range, Selection, TextField.

GtkColorChooserWidget (composite: Plane + Range hue + Range alpha +
TextField hex + Selection swatches; in a popover when asked).

```lua
local node, chooser = composites.color_chooser {
  id = "tint", width = 320, height = 300,
  value = function() return tint:get() end,     -- any color notation
  on_value_changed = function(hex) tint:set(hex) end, -- "#rrggbb" ("#rrggbbaa" with alpha)
  alpha = true, swatches = { "#e53935", ... },  -- or values / bindings
}
```

A `color_plane` (a Plane) holds saturation across and value up, under a
hue scale and an alpha scale (dragged, or stepped by the arrows once
focused); a hex entry (Return takes what is typed, Escape gives it back)
beside a sample of the color; and a `swatch_grid` (a Selection: the
arrows walk it, a click or Return takes a swatch). Without `swatches` it
offers twelve hues and greys. `trailing` (a node) goes at the end of the
hex row; `popup = true` makes it a button showing the color that opens
it in a popover. Ids: `<id>-plane`, `<id>-hue`, `<id>-alpha`, `<id>-hex`,
`<id>-swatches`, `<id>-swatch-<i>`, `<id>-field`, `<id>-popup`.

#### combo_row (AdwComboRow)

Built from Press, Popup, Selection.

AdwComboRow: a row with a drop-down at its end; `items` (or `model`),
`selected`, `on_selected_changed(index, item)`, `enable_search` (a search entry
over the list, filtering by `search_match_mode`), `expression` (the text an
item shows: a function of it, or its field's name; `label(item)` too),
`use_subtitle` (the chosen item as the subtitle, the
drop-down a chevron alone), `drop_width` (as wide as the longest label
unless given, at most 55% of the row), `list_width`, `factory(item, index)`
(the chosen item's node on the row), `list_factory(item, index)` (an
entry's node in the list), `header_factory(section)` (a heading before
each run of items with the same `section`). A press anywhere on the row opens it. The handle adds `drop`, `get_selected()`, `get_selected_item()`,
`set_selected(index)`, `set_model(list)` and `set_expression(e)` to the frame's.

#### command_palette

Built from Popup, TextField, Scroll.

Modal searchable command palette (Ctrl+K style): fuzzy-filters commands,
shows icons and keyboard shortcut badges, and runs the chosen action.

#### context_menu

Built from Popup.

A context menu: an area round `child` whose secondary press opens a
popover menu of `items` where it was pressed.

```lua
local node, menu = composites.context_menu { child = node, width = 240, height = 120,
  items = { { label = "Copy", on_clicked = copy } } }
```

The Menu key or Shift+F10, on the area or on what has focus inside it,
opens the menu at the area's middle; the area is a Tab stop of its own
(`focus_policy`). `on_opened`, `on_closed`; a primary press calls
`on_clicked(x, y, button)`. The handle: `open_at(x, y)`, `close()`,
`is_open()`. Ids: `<id>`, `<id>-menu`.

#### date_picker

Built from Press, Popup, Selection.

A date picker and a date range picker (composite: Press + Popup +
Selection days + Navigation months): a calendar opened from a button.

```lua
local node, picker = composites.date_picker {
  id = "due", width = 200,
  value = function() return due:get() end,       -- "YYYY-MM-DD" or ""
  on_date_changed = function(date) due:set(date) end,
}
composites.date_picker { id = "trip", range = true,
  from = "2026-10-03", to = "2026-10-09",
  on_date_changed = function(from, to) end }
picker.open() picker.close() picker.get_value() picker.get_range()
```

The button shows the date (`format`, strftime's, "%d %b %Y";
`placeholder` while there is none) and opens a popover of the month
round it -- a calendar (lib.kit.composites.calendar): the arrows walk
the days and across months, Page Up and Page Down turn the month, Home
and End go to its ends, Return or a click picks and closes, Today goes
back to today. A range picker takes two picks, the first its start
(`on_started(date)`), and draws the run between. `inline = true` gives
the calendar alone, picking in place; `compact = true` makes the button
an icon (beside a field the date is also typed in). Ids: `<id>-field`
(the button), `<id>-popup`, `<id>-today`, and the calendar's under
`<id>` (`<id>-day-<date>`, `<id>-next`, ...).

#### donut_chart

A donut chart: `data` (`{ label, value, tone }`) as a ring's arcs, a
summary in its middle (`center_value`, `center_label`) and a legend
beside it; a figure to a screen reader, each entry's share read out.

```lua
local node = composites.donut_chart { width = 360, height = 176,
  data = { { label = "Used", value = 60 }, { label = "Free", value = 40 } } }
```

#### drawing_canvas

Built from Canvas, Press.

Interactive 2D vector drawing canvas composite with freehand pen, geometric
shapes, palette swatches, stroke thickness, undo/redo, and clear controls.

#### drop_down (GtkDropDown)

Built from Press, Popup, Selection.

GtkDropDown: a button showing the selected item that opens a list of
them (Press + Popup + Selection); with `search = true` it is a search
entry that filters the list as it is typed into (TextField + Popup +
Collection).

```lua
local node, drop = composites.drop_down {
  id = "size", width = 220, items = { "Small", "Medium", "Large" },
  selected = 2,                     -- or a binding (then follow it in on_selected_changed)
  on_selected_changed = function(index, item) end,
  variant = "flat",                 -- a button's: flat for a row's end
  placeholder = "Choose…", search = false,
  search_match_mode = nil,          -- "exact", "prefix", "substring"; fuzzy unless given
  search_in_popup = false,          -- GtkDropDown's: the button as usual, the entry over the list
}
drop.open() drop.close() drop.get_selected() drop.set_selected(3)
```

Items are strings or tables (`label`, `icon`, ...). The button opens on a
press, Space, Return and Alt+Down; the list's arrows move, Return or a
click picks, Escape closes, and focus goes back to the button. Other
fields: `x`, `y`, `height` (34), `icon` (leading), `item_height` (36),
`visible_items` (8), `list_width`, `placement` ("bottom"; the list
hangs from a beak, `has_arrow = false` leaves it out),
`header` (a node over the list), `passive = true` (the field drawn on
no button, for a row that opens it), `label_align = "end"` (the chosen
item's name against the chevron), `label_visible = false` (the chevron
alone), `item_id(index, item)` (each entry's
id; `<id>-item-<index>` otherwise), `except` (nodes a press on which
does not close the list), `accessible_name`, `on_opened`,
`on_closed(reason)`.

#### drop_zone

Built from Press.

A drop zone: a dashed area to drop or browse for files, and the files
taken so far as removable chips under it -- a press (the Press
archetype) that browses.

```lua
local node, zone = composites.drop_zone { width = 420,
  on_browse = function(add) add("report.pdf") end, on_files_changed = function(files) end }
```

A press, Space or Return calls `on_browse(add)`, which adds what it
found with `add(name)`; a chip's remove button, or Delete on it, takes
a file out. `on_files_changed(files)` hears each change. `title`,
`subtitle`, `icon`, `files`. The handle: `get_files()`, `add(name)`,
`remove(index)`. Ids: `<id>`.

#### emoji_chooser (GtkEmojiChooser)

Built from TextField, Selection, Popup.

GtkEmojiChooser (composite: TextField search + Selection category toggles
+ Selection grid of emoji).

```lua
local node, chooser = composites.emoji_chooser {
  id = "emoji", width = 340, height = 320,
  on_activated = function(emoji, name) insert(emoji) end,
}
```

A search entry over a toggle group of categories (each its icon) and an
`emoji_grid` (a Selection: the arrows walk it, a click or Return picks)
in a scrolled window, with the emoji the grid is on named under it.
Typing searches every category by name and keywords, fuzzily; Down from
the search goes to the grid, Return there picks the first match. `emoji`
replaces the built-in table (below): a list of `{ key, name, icon, list
= { { emoji, name, keywords }, ... } }`. Ids: `<id>-search`,
`<id>-categories`, `<id>-category-<key>`, `<id>-grid`, `<id>-emoji-<i>`,
`<id>-name`.

#### entry_row (AdwEntryRow)

Built from TextField.

AdwEntryRow: the title over a text field, both in the row; `text`,
`placeholder`, `validator` (or `input_purpose`: `"number"`, `"digits"`,
`"email"`, `"url"`), `max_length`, `on_text_changed(text)`,
`on_entry_activated(text)` (Return; `on_accepted` too; with
`activates_default`, the open dialog's default widget after), and
`show_apply_button` with `on_apply(text)`: a button at its end once the
text differs from what was last applied, which Return presses too.
`prefix` and `suffix` (a node or a list, `suffix_width` px across)
sit at its ends. `widget` names the field ("entry"; a password entry
row says "password_entry"). A pencil at the end says it can be edited
while it is not. The handle: `node`, `input`, `t`,
`text()`, `length()`, `set_text(s)`, `apply()`, `grab_focus_without_selecting()`,
`add_prefix`, `add_suffix`, `remove`. `attributes` (Pango's names:
`weight`, `style`, `family`, `size`, `foreground`, `underline`) dress
the text; `input_hints` (GtkInputHints: `lowercase`, `uppercase_chars`,
`uppercase_words`, `uppercase_sentences`, `no_emoji`, ...) shape what is
typed; `enable_emoji_completion` offers emoji for `:name`.

#### expander_row (AdwExpanderRow)

Built from Disclosure, Press.

AdwExpanderRow: a row that opens on `rows` (nodes, or row specs with
`kind`) under it; `title`, `subtitle`, `title_lines`, `subtitle_lines`,
`expanded`, `on_expanded`, `on_collapsed`, `prefix` and `suffix` (a
node or a list, at the header's ends), `enable_expansion` and
`show_enable_switch` (a switch in the header that allows it: off, the
row shuts and stays shut; on, it opens), `on_enable_expansion(on)`. The
handle: `node`, `t`, `add_row`, `add_prefix`, `add_suffix`, `remove`,
`set_expanded`, `set_enable_expansion`. Ids: `<id>-switch`.

#### file_chooser (GtkFileChooserWidget)

Built from Shell, Collection, Navigation, TextField.

GtkFileChooserWidget (composite: Shell + Collection of files + Navigation
of folders + TextField path and name).

```lua
local node, chooser = composites.file_chooser {
  id = "open", width = 640, height = 420,       -- numbers or bindings
  mode = "open",                                -- "save", "folder"; or a binding
  root = "/",                                   -- nothing above it is shown
  path = "~/Pictures",                          -- where it starts (root otherwise)
  name = "capture.png",                         -- save: the name it suggests
  filters = { { name = "Images", patterns = { "png", "jpg", "webp" } }, { name = "All files" } },
  places = { { label = "Home", path = "~", icon = "home" }, ... },   -- the sidebar's
  on_accepted = function(path, info) end,       -- info: { folder, name, is_dir }
  on_cancelled = function() end,
}
chooser.navigate("/tmp") ; chooser.path() ; chooser.get_selected() ; chooser.accept()
```

The window is an `application_window` (a Shell): the places in its
sidebar, which narrower than `collapse_below` becomes a drawer over the
files (F9, Ctrl+B or the header's press open it; Escape or a press
outside shuts it; F6 moves between the places and the files). Its header
holds Back, Up, the path as a flat button per folder (a press goes to
that folder) and the path as an entry (Return goes there). Each folder is
a page of a `navigation_view` (going into a folder pushes it, Back and
Alt+Left pop, a folder's button or a place goes straight there), and
lists its entries in a `list_view` (a Collection: the arrows walk it,
typing jumps, a click chooses, Return or a double click opens a folder
or accepts a file; BackSpace goes up). Under the files: the name to save
as (save), the filter (a drop-down) and Cancel and the accepting button.
Folders list first, then files the filter lets through (none in folder
mode). The filesystem is read with `morf.fs.list`; a folder that cannot
be read says why.
Ids: `<id>-sidebar-toggle`, `<id>-back`, `<id>-up`, `<id>-crumbs`,
`<id>-crumb-<i>`, `<id>-path`, `<id>-places`, `<id>-place-<i>`,
`<id>-folders`, `<id>-files` (each folder's list), `<id>-entry-<name>`,
`<id>-name`, `<id>-filter`, `<id>-status`, `<id>-cancel`, `<id>-accept`.

#### floating_button

Built from Press; variants: suggested, destructive, card, osd.

A floating action button: a press (the Press archetype) standing over
the content, with an optional `label` beside its `icon`, and with
`actions` a speed dial that its press opens above it.

```lua
local node, fab = composites.floating_button { icon = "add",
  on_clicked = function() end }
```

Space and Return press it as a click does; Escape shuts an open dial.
`size` ("small", "normal", "large"), `variant` ("suggested",
"destructive", "card", "osd"). The handle: `open()`, `close()`,
`toggle()`, `is_open()`. Ids: `<id>`, `<id>-action-<i>`.

#### floating_toolbar

Built from Press; variants: osd.

Floating elevated or OSD toolbar pill/bar for hovering over canvases, media,
and documents. Supports icon buttons, toggle buttons, labels, and dividers.

#### font_chooser (GtkFontChooserWidget)

Built from TextField, Collection.

GtkFontChooserWidget (composite: TextField search + Collection + a
sample).

```lua
local node, chooser = composites.font_chooser {
  id = "font", width = 360, height = 320,
  fonts = { "Inter", "IBM Plex Mono", ... },   -- or a binding
  value = function() return font:get() end,
  on_activated = function(family) font:set(family) end,
}
```

A search entry over the families, a list view (a Collection: the arrows
walk it, typing jumps, Return or a click picks) whose rows set each
family's name in the theme's face and a line in the family itself, and
under them the family the list is on in a larger sample (`sample =
false` leaves it out). The families are `fonts`, or `morf.text.families()`
where the engine lists them. The search ranks them fuzzily (`filter =
false` leaves the list as given and only calls `on_search(query)` -- a
configuration that pages its own list); Return in the search picks the
first. An empty name keeps a row's place, empty. `status` (a binding) is
said while the list is empty. Ids: `<id>-search`, `<id>-list`,
`<id>-option-<i>`, `<id>-preview-<i>`, `<id>-sample`.

#### infinite_canvas

Built from Canvas, Press.

Batteries-included infinite pan/zoom canvas composite: wraps the Canvas
archetype with a floating tool bar, floating zoom/fit pill, live minimap
overview, grid switcher, and floating action button to create items.

#### info_bar (GtkInfoBar)

Built from Press.

Contextual inline callout / info bar with semantic tones (info, success,
warning, error, neutral), optional action button, and optional dismiss control.

#### kanban

Built from Press.

Multi-column Kanban workflow board with priority badges, add-card button,
and left/right card movement between lanes.

#### media_controls (GtkMediaControls)

Built from Press, Range.

GtkMediaControls: transport buttons, a seek scale between the position
and the length, and a volume scale (Press + Range).

```lua
local node = composites.media_controls {
  id = "player", width = 480,
  playing = function() return state.playing end,
  position = function() return state.position end,   -- seconds
  length = function() return state.length end,       -- seconds
  volume = function() return state.volume end,       -- 0..1
  on_play_pause = toggle, on_previous = prev, on_next = next,
  on_seek = function(seconds) end, on_volume = function(v) end,
}
```

The buttons are `<id>-previous`, `<id>-play`, `<id>-next`; the seek
scale `<id>-seek` (it seeks on the release; the arrows step it) and the
volume `<id>-volume`. Leave out `on_volume` (or `volume = false`) for
no volume scale. `height` is the transport row's (48).

#### menu_bar

Built from Selection, Popup.

A menu bar: the titles of `menus` in a row, each opening its popover
menu -- a selection (the Selection archetype) of the titles.

```lua
local node, bar = composites.menu_bar { width = 420, menus = {
  { label = "File", items = { { label = "New", on_clicked = new } } },
} }
```

A press on a title, Return, Space or Down opens its menu; Left and Right
move between the titles (their sense following the text direction),
and while a menu is open the pointer over another title opens that one.
The handle: `open(i)`, `close()`, `get_open()` (the open menu's
index, 0 for none). Ids: `<id>`, `<id>-item-<i>` (or a menu's `id`),
`<id>-menu-<i>`.

#### menu_button (GtkMenuButton)

Built from Press, Popup; variants: flat, circular, pill, suggested.

GtkMenuButton: a button that opens a popover menu under it (Press +
Popup); its variants are a button's (flat, circular, pill, suggested).

```lua
local node, menu = composites.menu_button {
  id = "file", label = "File", icon = "description", width = 140,
  items = {
    { label = "New", icon = "add", on_clicked = new },
    { label = "Wrap lines", checked = function() return wrap:get() end, on_toggled = set_wrap },
  },
}
menu.open() menu.close() menu.is_open()
```

The button opens on a press, Space, Return and Alt+Down; the menu's own
keys walk it, Return runs an item, Escape closes it and focus goes back
to the button. Items are a popover menu's (lib.kit.archetypes.popup:
`label`, `icon`, `on_clicked`, `checked`/`on_toggled`, `group`, `submenu`, `id`;
`<id>-item-<index>` otherwise). Other fields: `x`, `y`, `height` (34),
`menu_width` (200), `placement` ("bottom"), `on_opened`,
`on_closed(reason)`, `accessible_name`. `menu(spec, anchor)` is the
menu half alone, for a split button.

#### overlay (GtkOverlay)

Overlay container (GtkOverlay): stacks floating child nodes over a primary
child at standard edge/corner alignments with configurable margins.

#### pagination

Built from Press.

Numbered pagination strip (prev, page buttons with smart ellipsis, next).

#### password_entry_row (AdwPasswordEntryRow)

Built from TextField.

AdwPasswordEntryRow: an entry row whose text is hidden, with a button
that shows it; the entry row's fields otherwise.

#### pin_input

Built from TextField.

A PIN or one-time code: `length` (6, 3 to 8) cells, a character in each
-- a text field (the TextField archetype) drawn as cells.

```lua
local node, pin = composites.pin_input { length = 6, on_completed = function(code) end,
  on_value_changed = function(code) end }
```

It takes focus as a text field does (a press, Tab) and the keys as one:
typing fills the next cell, BackSpace empties the last. Digits only
unless `numeric = false`; `masked` shows dots and is read as a
password. `on_value_changed(code)` (`on_changed`) hears each change,
`on_completed(code)` a full one. The handle: `get_value()`,
`set_value(code)`, `clear()`. Ids: `<id>`, `<id>-input`,
`<id>-cell-<i>`.

#### preferences_dialog (AdwPreferencesDialog)

Built from Popup, Navigation, Selection.

AdwPreferencesDialog: preference pages in a dialog, a view switcher
across its top when there is more than one, a search over every page's
rows, subpages pushed over it, and toasts at its foot (Popup + Navigation
+ Selection).

```lua
local node, prefs = composites.preferences_dialog {
  id = "prefs", root = surface_root, title = "Preferences", search_enabled = true,
  pages = {
    { name = "General", icon = "tune", groups = { { title = "Look", rows = { ... } } } },
    { name = "Sound", icon = "volume_up", groups = { ... } },
  },
}
prefs.open() prefs.close() prefs.show("Sound") prefs.page()
prefs.push_subpage { title = "Advanced", content = node } prefs.pop_subpage()
prefs.add_toast { title = "Saved" } prefs.search("volume")
```

Each page is a preferences page (lib.kit.composites.rows: `groups` of
rows); the switcher (a press, Ctrl+Tab) changes the page, which
cross-fades. The search finds rows by title and subtitle across the
pages, and a result shows its page. A subpage (`{ title, content }`,
content a node or a builder) slides over with a back button; Escape or
Alt+Left goes back. Escape or the close button closes the dialog and
focus goes back to what opened it. Other fields: `width` (560),
`height` (520), `presentation`, `on_closed(reason)`. A page's `title`
(`use_underline`) and `icon_name` show it in the switcher, `name` names
it, `banner` lies over it. `add(page)` and `remove(page or name)` change
the pages (shown from its next opening); `get_visible_page_name`,
`set_visible_page_name`, `get_visible_page` (its spec and handle). Ids:
`<id>-close`, `<id>-switcher`, `<id>-pages`, `<id>-search`,
`<id>-search-button`, `<id>-result-<n>`, `<id>-back`, `<id>-popup`, a toast's
`<id>-toasts-toast-<key>`.

#### preferences_group (AdwPreferencesGroup)

Built from Collection.

AdwPreferencesGroup: a `title` and a `description` over `rows` (nodes,
or row specs with `kind`) boxed on the card with hairlines between, or
each on its own card with `separate_rows`; `header_suffix` a node at the
title's end, else the skin's `section_mark` (`caption` its words). The
handle: `node`, `add(row)`, `remove(node)`, `get_row(i)`,
`bind_model(list, create_row)` (rows made from a list or a binding of
one, again when it changes; `model` and `create_row` in the spec too).

#### preferences_page (AdwPreferencesPage)

Built from Scroll.

AdwPreferencesPage: `groups` (nodes, or group specs) scrolled in a
column clamped to 600 px and centred, 12 px in from the sides; `gap`
(24) between them and at the top and the foot. Scrolled, a shade lies
along its top edge (`variant`, "undershoot_top" by default).
`description` (`use_markup`) is a paragraph over the groups, from the
start unless `description_centered`. `banner` (a node) lies across the
top. `title`, `icon_name`, `name` and `use_underline` are what a
preferences dialog shows it by. The handle: `node`, `flick`, `add(group)`,
`insert(group, index)`, `remove(group)`, `get_group(i)`,
`scroll_to_top()`, `set_banner(node)`.

#### preferences_row (AdwPreferencesRow)

AdwPreferencesRow: the row every other row is: its `title` (markup with
`use_markup`; text a pointer can select with `title_selectable`),
nothing at its ends unless given (`prefix`, `suffix`), as the row frame
says (lib.kit.composites.rows).

```lua
local node, row = composites.preferences_row { title = "Plain" }
```

#### progress_ring

Determinate circular progress ring / gauge (0..1) with crisp vector arc and center label.

#### range_slider

Built from Range.

A range slider: two handles on one track, `low` and `high` between
`from` (0) and `to` (100) -- a range (the Range archetype) holding a
pair.

```lua
local node, range = composites.range_slider { from = 0, to = 100, low = 20, high = 80,
  on_value_changed = function(low, high) end }
```

A press moves the nearer handle there and a drag follows; the handles
never cross. The keys move the handle last pressed (their sense
following the text direction); Tab passes from the low handle to the
high one before focus leaves, Shift+Tab back. `step` (1) snaps.
`low` and `high` may be bindings; `on_value_changed(low, high)`
(`on_changed`) hears each change. The skin draws it
(`kit.skins.range_slider`). The handle: `get_low()`, `get_high()`,
`set_range(low, high)`. Ids: `<id>`, `<id>-low`, `<id>-high`.

#### rating

Built from Range.

A rating: `max` stars (5), the value among them -- a range (the Range
archetype) from 0 to `max` in whole steps.

```lua
local node, rating = composites.rating { value = 3, on_value_changed = function(v) end }
```

A press on a star sets it; the pointer over the stars shows what a press
would set. The arrows step it (their sense following the text
direction), Home and End go to the ends; `read_only` takes no input.
`value` may be a binding; `on_value_changed(v)` (`on_changed`) hears
each change. `size` (24), `gap` (4), `filled_icon`, `empty_icon`,
`tone` (a colour token): the skin draws the stars with them
(`kit.skins.rating`). The handle: `get_value()`, `set_value(v)`.
Ids: `<id>`, `<id>-star-<i>`.

#### search_bar (GtkSearchBar)

Built from TextField, Disclosure.

GtkSearchBar: a search entry that slides into view on Ctrl+F (or its
toggle) and away on Escape (TextField + Disclosure).

```lua
local node, bar = composites.search_bar {
  id = "find", width = 480, placeholder = "Search",
  on_search = function(text) end,           -- as it is typed
  on_accepted = function(text) end,         -- Return
  revealed = false, toggle = true,          -- a search button beside a title
  title = "Files",                          -- the strip the toggle sits in
}
bar.reveal() bar.hide() bar.revealed()
```

Ctrl+F reveals it and puts the keys in it (from anywhere on the surface
unless `scope = "local"`, when only from inside it); Escape clears it,
hides it and gives focus back to what had it. `on_revealed(open)`
follows. Other fields: `x`, `y`, `height` (the entry's, 34), `text`.

#### shortcuts_dialog (AdwShortcutsDialog)

Built from Popup, Collection, TextField.

AdwShortcutsDialog: an application's keys, grouped, with a search that
narrows them, in a dialog (Popup + Collection, grouped + TextField).

```lua
local node, keys = composites.shortcuts_dialog {
  id = "keys", title = "Keyboard shortcuts", root = surface_root,
  groups = {
    { title = "General", shortcuts = {
      { keys = "Ctrl+K", description = "Command palette" },
      { keys = "Ctrl+K Ctrl+S", description = "Save all" },      -- a sequence
    } },
  },
}
keys.open() keys.close() keys.is_open() keys.filter("save")
```

`sections` is the Adw form of `groups`: `{ title, items = { { title,
accelerator } } }`, as lib.kit.composites.shortcuts_section takes.

Each shortcut's `keys` is a chord (`"Ctrl+Shift+P"`), a sequence of
chords apart by spaces, or a list of either (alternatives); every key is
drawn as a shortcut label's keycap, and each group's shortcuts are a
boxed list under its title, the search field above them in the header
beside the close button (`title` names the dialog to assistive
technology). The search ranks the shortcuts fuzzily by
description and keys and keeps them under their groups. Escape closes
the dialog and focus goes back to what opened it; the list scrolls with
the wheel and walks with the arrows once it has focus (Down from the
search goes to it). `open_key` (e.g. `"ctrl+?"`) on `root` opens it.
`inline = true` returns the dialog as a node to place. Other fields:
`width` (480), `height` (440), `placeholder`, `on_closed(reason)`. Ids:
`<id>-search`, `<id>-list`, `<id>-row-<g>-<n>` (group, shortcut),
`<id>-close`, `<id>-popup`.

#### shortcuts_item (AdwShortcutsItem)

AdwShortcutsItem: one shortcut as a row, its title (and subtitle) at
the start and its keys as keycaps at the end.

```lua
local node = composites.shortcuts_item {
  title = "Save", subtitle = "The open file", accelerator = "Ctrl+S",
  width = 360,
}
```

`accelerator` takes the shortcuts dialog's forms: a chord, a sequence
of chords apart by spaces, alternatives apart by `|` or as a list.
`direction` ("ltr", "rtl") keeps the item to one direction only, "none"
(the default) shows it in both;
`action_name` without an accelerator shows the action's (lib.kit.actions).

#### shortcuts_section (AdwShortcutsSection)

Built from Collection.

AdwShortcutsSection: a titled group of shortcuts, each an
AdwShortcutsItem (lib.kit.composites.shortcuts_item), one under another.

```lua
local node = composites.shortcuts_section {
  title = "General", width = 360,
  items = { { title = "Save", accelerator = "Ctrl+S" }, { title = "Quit", accelerator = "Ctrl+Q" } },
}
```

An entry of `items` is an item's spec or a node made already. The same
sections, as `sections`, fill a shortcuts dialog. The handle: `add(item)`,
`get_n_items()`, `get_item(i)`.

#### side_sheet

Built from Popup, Press.

Slide-over side sheet / inspector drawer anchored to left or right edge
of a root surface, with backdrop scrim, header bar, and Escape dismissal.
The sheet and its scrim lie over exactly the root's box, their outer
corners rounded to the `window_radius` token.

#### sidebar (AdwSidebar)

Built from Selection, Disclosure.

AdwSidebar (composite: Selection items + Disclosure sections).

```lua
local node, side = composites.sidebar {
  id = "nav", width = 240, height = 340,
  sections = {
    { title = "Library", items = {
      { key = "inbox", title = "Inbox", icon_name = "inbox", badge = 4 },  -- badge: a count, a word or a binding
      { key = "sent", title = "Sent", icon_name = "send", subtitle = "2 queued",
        suffix = node, tooltip = "Sent mail" } } },
    { title = "Labels", collapsible = true, expanded = false, items = { ... } },
  },
  current = "inbox",                     -- a key, or a binding; or `selected`, an index
  on_selected_changed = function(key, item) end,
  mode = "sidebar",                      -- or "page": rows that activate, nothing kept chosen
  on_activated = function(key, item) end,
  filter = function(item) return true end, -- may read state: shown again as it changes
  placeholder = node,                    -- shown when no item is
  collapsed = false,                     -- icon-only; a binding, or the toggle's
  on_collapsed = function(collapsed) end,
  toggle = false,                        -- no fold toggle, and no row for it
}
side.select("sent") ; side.select_index(2) ; side.get_selected() ; side.get_selected_item()
side.collapse(true) ; side.current() ; side.expanded(2)
local more = widgets.sidebar_section { title = "More", items = { { key = "trash", title = "Trash" } } }
side.append(more) ; side.remove(more) ; side.insert(more, 2) ; side.remove_all()
side.get_item(3) ; side.get_section(1) ; side.setup_drop_target({ "text" })
side.set_filter(function(item) return item.key ~= "trash" end)
```

`prefix` and `suffix` are nodes before and after the items; a
section's `suffix` ends its heading. `menu_model` (a section's, else
the sidebar's: items, or `function(item)` giving them) is an item's
right-click menu, `on_setup_menu(item)` running as it opens and
`on_setup_menu(nil)` once it closes. `setup_drop_target(keys)` (or
`drop_keys`) takes drops on the items: `on_drop_enter(index, x, y)`,
`on_drop(index, value)` and, with `drop_preload`,
`on_drop_value_loaded(index, value)`; an item with
`drag_motion_activate` is chosen when a drag rests on it. An item may
carry a `prefix` node, an `icon_paintable` (a node, or a builder)
instead of its icon, and `title_lines` / `subtitle_lines` (unset: one,
elided; 0: as many as it takes). Sections from `widgets.sidebar_section`
and items from `widgets.sidebar_item` change in place: `append`,
`prepend`, `insert`, `remove`, `remove_all`, `bind_model`;
`item.get_index()` and `item.get_section_index()` place an item.

Laid out as AdwSidebar: 42 px rows 2 px apart, 6 px in from the sides,
6 px above the first and 4 below the last; a 16 px icon 14 px in, the
title 12 px after it. A titled section opens with its title as a
heading 12 px around (none above the first); an untitled one after
another, with a separator. `collapsible = true` makes a titled section
an `expander` (a Disclosure: a press, Space or Return folds it, Left and
Right close and open), `expanded` its start. Each section's rows are a
`sidebar_list` (a Selection: the arrows walk it, typing jumps, a press
chooses). An item (AdwSidebarItem's names, or morf's `label`/`icon`) is
its icon, title and subtitle, then its `suffix` and `badge`;
`enabled = false` dims it past choosing, `visible = false` and the
`filter` leave it out. Which item is chosen, and the arrows' walk across
the sections, are morf-kit's Sidebar archetype's (sidebar.rs). The
toggle at the top folds the whole sidebar to its icons -- one list of
every item -- and back, the width easing between. Ids: `<id>-toggle`,
`<id>-section-<s>`, `<id>-list-<s>`, `<id>-item-<key>`, `<id>-rail`,
`<id>-rail-<key>`, `<id>-placeholder`.

#### skeleton

Animated loading placeholder skeleton (rect, circle, text, or card preset).

#### sparkline

A sparkline: `values` (a list, or a binding of one) as a line with a
soft fill under it and a dot at its end, `tone` its colour; an image
to a screen reader, read as where it starts and ends.

```lua
local node = composites.sparkline { width = 140, height = 40, values = { 1, 3, 2, 5 } }
```

#### spin_row (AdwSpinRow)

Built from Range.

AdwSpinRow: a row with a spin button at its end; `value` (a number or a
binding), `from`, `to`, `step`, `page_step`, `digits`, `climb_rate`,
`numeric`, `snap_to_ticks` (false unless true), `update_policy`
(`"always"` or `"if_valid"`), `wrap` (`wrapped` too) with
`on_wrapped()` when a step goes round, `on_value_changed(value)`, `spin_width`,
`output(v)` (`on_output`, or `format`) writing the value and `input(text)`
(`on_input`) reading typed text (nil refuses it), `adjustment` (`{ value, lower, upper,
step_increment, page_increment }`). The handle adds `get_value()`, `set_value(v)`,
`set_range`, `get_adjustment`, `set_adjustment`, `configure(adjustment,
climb_rate, digits)`, `set_digits`, `set_climb_rate`, `update()` to
the frame's.

#### split_button (AdwSplitButton)

Built from Press, Popup; variants: suggested, destructive, flat.

AdwSplitButton: a primary action and, joined to it, an arrow that opens
a popover menu of the other ones (Press + Popup); its variants are a
button's (suggested, destructive, flat). The two halves are presses of
their own; what goes between them is morf-kit's SplitButton (split.rs):
Left and Right move between the halves (mirrored right to left), Alt+Down
or the arrow's own direction on the arrow opens the menu, Escape shuts it.

```lua
local node, split = composites.split_button {
  id = "save", label = "Save", on_clicked = save, width = 140,
  items = { { label = "Save As…", on_clicked = save_as } },
  direction = "down", tooltip = "Save the file", dropdown_tooltip = "More ways to save",
}
split.open() split.close() split.focus("arrow") split.direction()
```

Without a `width` the main half is as wide as its `label`, `icon` or
`child` (a button_content), and the arrow 24 px; a `flat` one draws a
divider between the halves.

The menu is a menu button's (lib.kit.composites.menu_button: `items`,
`menu_width`, `on_opened`, `on_closed`; `menu_model` is `items`' other
name, `popover` a node shown instead of a menu); `icon_name` is
`icon`'s other name and `can_shrink` lets the main half elide.
`split.activate()` presses the main half as a click would, and
`split.popup()` / `split.popdown()` open and close the menu. `direction` (`"down"`, `"up"`,
`"left"`, `"right"`) sets where it opens and the arrow. Ids: `<id>`,
`<id>-arrow`, `<id>-menu`.

#### stepper

Built from Selection.

A stepper: a wizard's steps in a row, those done checked, the current
one lit, rails between -- a selection (the Selection archetype) of the
`steps`.

```lua
local node, stepper = composites.stepper { steps = { "Account", "Profile", "Done" },
  current = 2, on_current_changed = function(i, step) end }
```

A press on a step makes it current, as do the arrows (their sense
following the text direction), Home and End; `clickable = false` takes
no input. `current` may be a binding; `on_current_changed(i, step)`
(`on_changed`) hears each change. The handle: `get_current()`,
`set_current(i)` (`go`), `next()`, `prev()`. Ids: `<id>`,
`<id>-step-<i>`.

#### switch_row (AdwSwitchRow)

Built from Press.

AdwSwitchRow: a row with a switch at its end; `active` (a value or a
binding), `on_toggled(on)`. A press on the row toggles it too. The
handle adds `get_active()` and `set_active(on)` to the frame's.

#### tab_bar (AdwTabBar)

Built from Selection, Drag, Press.

AdwTabBar: the tabs of a tab view (lib.kit.archetypes.tabs) as a strip
-- pinned tabs first, narrow, then the rest -- each its icon, title,
indicator, a spinner while loading, an accent line while it needs
attention and a close button, and a button that adds one (Selection +
Drag reorder + Press).

```lua
local pages, view = widgets.tab_view { width = 520, height = 300, tabs = { ... }, on_add = new_tab }
local bar = composites.tab_bar { id = "docs", view = view, width = 520,
  autohide = true, expand_tabs = true, inverted = false,
  start_action_widget = node, end_action_widget = node }
```

The strip is a view switcher over the tabs (the arrows walk it; Alt+Left
and Alt+Right, or a drag along the strip, move the current tab within
its part); the view's shortcuts work from the bar too. `autohide` hides the bar while the view has one tab or none
and nothing pinned; `expand_tabs` shares the width among the tabs;
`inverted` puts the close button first. `closable` (true) gives each tab
its close button unless the tab says otherwise; `addable` (true) the add
button; `end_widget` a node at the strip's end (a tab overview's
button). An indicator is pressed when `indicator_activatable`. A tab
dragged off the strip is carried (a drag of `tabs.MIME`) to the tab bar
it is dropped on, which takes the page where it lands; dropped where no
bar takes it, its view's `create_window` is asked for a new one.
`handle.drop(token, x)` takes a carried tab as a drop at `x` does;
`handle.tabs_revealed()` and `handle.is_overflowing()` ask. A right
press on a tab opens its view's `menu_model`; a pinned tab with no icon
shows the view's `default_icon`. Ids:
`<id>-tabs`, `<id>-pinned`, `<id>-tab-<i>`, `<id>-close-<i>`,
`<id>-indicator-<i>`, `<id>-add`, `<id>-drop`.

#### tab_overview (AdwTabOverview)

Built from Collection, Popup.

AdwTabOverview: the tabs of a tab view (lib.kit.archetypes.tabs) as a
grid of cards over it while it is open -- each the page itself, scaled
down, live -- a search over their titles and keywords, and a new-tab
button; a press or Return on a card opens that tab and closes the
overview (Collection).

```lua
local overview_node, overview = composites.tab_overview { id = "docs", view = view,
  width = 520, height = 300, enable_search = true, enable_new_tab = true, child = content,
  inverted = false, secondary_menu = { { label = "New Window", on_clicked = function() end } },
  show_start_title_buttons = true, show_end_title_buttons = true,
  extra_drag_keys = { "text" }, on_extra_drag_drop = function(page, value) return true end,
  on_create_tab = function() return view.add { title = "New" } end }
overview.open() ; overview.close() ; overview.toggle() ; overview.is_open() ; overview.search("mail")
overview.search_active() ; overview.setup_extra_drop_target({ "text" })
```

`button(spec)` makes the button that toggles it (AdwTabButton: the count
of open tabs, and a dot while one needs attention), for a tab bar's end
or a header bar. A card shows its page as the view would, cropped to
the card by the page's `thumbnail_xalign` and `thumbnail_yalign`
(0.5 and 0), with a close button -- an unpin one for a pinned page --
at its end, or its start when `inverted`. The header holds the search,
the new-tab button, the `secondary_menu` and, with a `window`, its
title buttons. `child` is the node under the overview. Other fields:
`columns` (3), `card_height`, `empty_text`. Ids: `<id>-grid`,
`<id>-card-<i>`, `<id>-close-<i>`, `<id>-search`, `<id>-new`,
`<id>-menu`, `<id>-overview` (the button).

#### tag_input

Built from TextField, Press.

Multi-tag input combining removable chips with an inline text entry.

#### time_picker

Built from Press.

Interactive HH:MM time picker with steppers, optional 12h/24h mode, and presets.

#### toast_overlay (AdwToastOverlay)

Built from Popup, Press.

AdwToastOverlay and AdwToast: one toast at a time at the bottom centre
of a surface, on the dark pill -- its title, a button when it has a
label, and a close button -- the rest waiting their turn in morf-kit's
Toasts queue (toasts.rs): a high-priority toast shows at once and sends
the shown one back to the head. A pointer over the shown toast holds its
timeout; let go, it starts again.

```lua
local node, toasts = composites.toast_overlay { id = "toasts", root = surface_root }
local toast = toasts.toast { title = "Copied", button_label = "Undo",
  on_button_clicked = undo, timeout = 5, priority = "normal" }
toasts.add_toast(toast)
toast.dismiss()  toasts.dismiss_all()
```

A toast is `{ title, custom_title (a node), use_markup, button_label,
action (a function), timeout (seconds; 0 until dismissed), priority
("normal" or "high"), on_dismissed, on_button_clicked, action_name,
action_target }` (`action_name` is lib.kit.actions'; `set_detailed_action_name`). `notify` takes
the notification stack's toasts (`{ title, timeout (ms), actions }`).
Given `child` (or no `root`), it is AdwToastOverlay's box, `width` by
`height`, the toasts `toast_height` tall over its child, which
`set_child` sets at any time.
Ids: `<id>-toast-<key>`, `<id>-button-<key>`, `<id>-close-<key>`.

### Shell widgets

What a desktop shell needs that libadwaita lacks, each for the surface that
needs it.

#### notification

For the notification popups and centre; built from Popup, Collection, Notification.

A desktop shell's notifications (the shell group's `notification`):
cards that come in at the top, newest first, stay for a while and go --
by a swipe, their close button or their timeout -- in a non-modal
overlay at a corner of the surface (Popup + Collection, swiped away
through the kit's `dismiss` verb by lib.kit.gesture; each card a
notification card, lib.kit.archetypes.notification).
With `mode = "toast"` it is a toast overlay
(lib.kit.composites.toast_overlay) instead.

```lua
local node, stack = composites.notification {
  id = "notes", root = surface_root, width = 360,
  timeout = 6000,                        -- ms; 0 keeps them until dismissed
  on_activated = function(note) end, on_dismissed = function(note, reason) end,
}
local key = stack.notify { title = "Mail", body = "Three new messages", icon = "mail",
  app = "Mail", actions = { { label = "Open", on_clicked = open_mail } } }
stack.dismiss(key) stack.clear() stack.count() stack.expand(key)
```

A note is `{ title, body, icon, app, time, urgency ("critical" stays),
timeout, actions, key }`. Its card shows the icon, the app and the time,
the title, the body's first line and its actions; the chevron expands
it to the whole body. Its timeout is held while the pointer is on it.
A press on the card is `on_activated`. A
drag sideways past `swipe_distance` (80 px) or a fling dismisses it; let
go short and it springs back. The overlay opens with the first note and closes
with the last; it never takes focus or a press outside it. `inline =
true` returns the stack as a node to place instead. Other fields:
`max_visible` (4) -- how many cards the stack is tall --
`anchor` + `placement` (a corner node of the caller's; by default the
root's top right, "bottom-end"),
`notifications` (shown at once). Ids: `<id>-list`, `<id>-note-<key>`,
`<id>-close-<key>`, `<id>-expand-<key>`, `<id>-action-<key>-<n>`.

#### osd

For volume and brightness pop-ups; built from Osd.

A desktop shell's on-screen display (the shell group's `osd`): the volume
or the brightness shown for a moment as it changes -- a level OSD (the
Osd archetype, lib.kit.archetypes.osd) over a surface, in its centre.

```lua
local node, osd = composites.osd { id = "volume", root = surface_root,
  icon = function() return muted:get() and "volume_off" or "volume_up" end,
  value = function() return level:get() end }    -- 0..1
osd.show()                                         -- for `timeout` ms (1500)
```

It stays while the pointer is on it. `width` (280), `kind` ("volume"),
`maximum`, `muted`, `anchor` and `placement` ("center"). The handle's
`show()`, `hide()`, `is_open()`, and `t` and `ctl`, the OSD's. Ids:
`<id>`, `<id>-level` (the OSD).

#### tray_item

For a StatusNotifier item in a bar; built from TrayItem, Popup.

A desktop shell's tray item (the shell group's `tray_item`): a
StatusNotifier item in a bar -- a tray icon (the TrayItem archetype,
lib.kit.archetypes.tray_item); a press is `on_activated`, a middle press
`on_secondary_activated`, a right press opens the item's own menu (read
over the bus by lib.services.tray_menu) in a popover menu.

```lua
local node = composites.tray_item { address = ":1.42/StatusNotifierItem",
  icon = function() return "volume_up" end, title = "Volume", on_activated = activate }
```

`size` (28) is the icon's square; a `child` (the item's own picture)
rides in its content, and `status` is the item's (`"active"`,
`"passive"`, `"needs_attention"`); `on_scrolled(delta, orientation)`
hears the wheel. Ids: `<id>`, `<id>-menu`.

### Shell controls

Drawings every skin gives by name, `kit.skins.<name>(...)`, for a shell's own
controls (`t` a Press's state where a control has one, `spec` its settings):

| control | called with | draws |
|---|---|---|
| `shell_icon` | name, size, color, props | an icon by name |
| `shell_state_ink` | spec | a toggle tile's ink as a binding, by `spec.on` |
| `shell_card` | spec | a card that holds a group of controls |
| `shell_tile` | spec | a quick-settings toggle tile |
| `shell_tabs` | t, spec | a tab bar |
| `shell_button` | t, spec | a button, as the skin's Press draws one |
| `shell_switch` | t, spec | a switch, as the skin's Press draws one |
| `shell_slider` | t, spec | a slider with its icon and reading |

### The editor group

The Canvas and Dock archetypes, for editor-like applications; a theme may
skip the group (`morf check --kit` warns of what it lacks).

#### Canvas

| | |
|---|---|
| roles | group, image |
| settings | enabled, mirrored, highlighted, zoom, view_x, view_y, min_zoom, max_zoom, zoom_step, axes, bounds, grid, snap, tool, items, ports, port_radius, selection, multi_select, movable, wheel_zooms, fit_padding, resizable, min_item, hit_tolerance |
| state | connect_from, connect_to, connect_x, connect_y, down, draft, enabled, focused, gesture, grid, highlighted, hovered, hovered_handle, hovered_port, mirrored, move_dx, move_dy, pointer_inside, pointer_x, pointer_y, pressed_x, pressed_y, resize_id, selected_count, selection, tool, view_x, view_y, viewport_height, viewport_width, visual_focus, zoom, zoom_x, zoom_y |
| tools | select, pan, point, line, rect, ellipse, polyline, polygon, freehand, connect, brush, zoom |
| signals | on_pressed, on_released, on_view_changed, on_selection_changed, on_hovered, on_moving, on_moved, on_resized, on_drawn, on_connected, on_connect_dropped, on_activated, on_context, on_brushed, on_deleted |
| keys | Left, Right, Up, Down, plus, equal, KP_Add, minus, KP_Subtract, 0, KP_0, Home, ctrl+a, BackSpace, Delete, Return, KP_Enter, Escape, Tab, ISO_Left_Tab |
| slots | background, grid, content, item, wires, selection, draft, band, crosshair, overlay, grip |
| widgets | `zoomable_canvas`, `node_graph`, `whiteboard`, `diagram`, `map_view`, `image_viewer`, `chart_inspector`, `timeline_track`, `drawing_board` |

Canvases (the Canvas archetype): a world a viewport looks into, panned
and zoomed, holding items that are picked, selected, moved, connected
and drawn. A node graph, a whiteboard, a map, an image viewer, a
zoomable chart and a timeline are each one drawn differently.

```lua
local node, view = canvas.make("node_graph", {
  width = 800, height = 600,
  items = function() return graph.nodes end,   -- { id, x, y, w, h, shape?, ... }, world units
  ports = function() return graph.ports end,   -- { id, item, x, y, kind = "in" | "out" }
  wires = function() return graph.edges end,   -- { id, from = port id, to = port id }
  delegate = function(item, s) return ui.Rect { anchors = { fill = true }, ... } end,
  content = world_drawing,                     -- nodes in world units, under the items
  overlay = zoom_buttons,                      -- nodes in screen units, over everything
  tool = "select", grid = 16, snap = true,
  on_moved = function(ids, dx, dy) end, on_connected = function(from, to) end,
  on_drawn = function(tool, points) end, on_deleted = function(ids) end,
  resizable = true, on_resized = function(id, x, y, w, h) end,  -- the one selected box, by its handles
})
view.fit()  view.zoom_by(2)  view.center_on(x, y)  view.select { "a" }
view.to_screen(x, y)  view.to_world(x, y)
```

The world is one node under a transform, so panning and zooming move a
drawing that stays drawn; the items are laid in it at their world
boxes (a rect or an ellipse at x, y, w, h; a line, polygon or point at
the origin, drawing its own points). A delegate draws an item -- it
takes no pointer: the canvas picks -- and is told `s.item()`,
`s.selected()`, `s.hovered()` and `s.zoom()`. Without a delegate the
skin's `item` builder draws it from its fields (`fill`, `stroke`,
`label`). Selected items move with a drag before the configuration
hears `on_moved` and moves them.

The skin draws `background` and `grid` under the world and `wires`
(a builder: a wire between two world points), `selection` (a builder:
the outline round a selected item, in screen units), `draft`, `band`,
`crosshair` and `overlay` over it.

#### Dock

| | |
|---|---|
| roles | group |
| settings | enabled, mirrored, highlighted, layout, floating, fixed, edge, min_ratio |
| state | down, dragging, drop_target, drop_zone, enabled, focused, focused_panel, highlighted, hovered, maximized, mirrored, panel_count, pressed_x, pressed_y, visual_focus |
| signals | on_pressed, on_released, on_layout_changed, on_focus_changed, on_maximized, on_activated, on_closed |
| keys | ctrl+Page_Down, ctrl+Page_Up, ctrl+w, ctrl+shift+m, F6, Escape |
| slots | background, tab, stack, divider, floating, drop_indicator, content |
| widgets | `dock_area`, `shelf_dock`, `tabbed_container`, `document_tabs`, `tool_windows` |

Docks (the Dock archetype): panels in a tree of splits and tab stacks
that the user rearranges -- a tab dragged onto a stack's middle joins
it, onto an edge splits beside it, out of the dock floats -- and
maximises, closes, and walks by keys.

```lua
local node, dock = lib.kit.archetypes.dock.make("dock_area", {
  width = 1200, height = 800,
  panels = {
    files = { title = "Files", icon = "folder", content = file_tree },
    editor = { title = "main.lua", content = editor, closable = false },
    log = { title = "Log", content = function() return log_view() end },  -- built when first shown
  },
  layout = { orientation = "horizontal", ratios = { 0.2, 0.8 }, children = {
    { panels = { "files" } },
    { orientation = "vertical", ratios = { 0.7, 0.3 }, children = {
      { panels = { "editor" } }, { panels = { "log" } } } } } },
  on_layout_changed = function(tree, floating) save(tree, floating) end,
  on_closed = function(panel) end,
})
dock.activate("log")  dock.close("log")  dock.maximize("editor")  dock.float("files", x, y, w, h)
dock.dock("files", stack_id, "left")  dock.layout()
```

A panel's content is made once and kept: a stack shows its current and
parks the rest, so a panel moved, hidden or floated keeps its state.
The skin draws `tab` (a builder: one tab, told `s.title`, `s.icon`,
`s.current()`, `s.focused()`, `s.hovered()`, `s.closable`, `s.close()`),
`stack` (a builder: the frame round a stack, told `s.focused()`),
`divider` (a builder: the handle between two parts, told
`s.orientation`, `s.hovered()`, `s.dragging()`), `floating` (a builder:
a floating panel's frame, told `s.title`; its top `tab_height` is the
bar it is moved by) and `drop_indicator` (where a dragged tab would
land: a node over the whole dock, shown while a tab is dragged over a
stack, that puts its plate at `spec.drop_box()` -- x, y, w, h -- and
may move it there as it likes).
