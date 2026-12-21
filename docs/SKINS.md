# Skins

A skin is how the kit looks and moves: the colours every role takes, the
type, the shapes, every control's drawing and every motion verb. One is
picked in the appearance and dresses the desktop and every application
drawn with the kit, live. This guide is the contract a skin fills, the
tokens that cut its shapes, and the five ways to change one, from a
setting to a whole skin written in Lua. [UI.md](UI.md) (section 7,
"Skins", "Skin packages", "Motion verbs") documents each piece in full.

## The contract

`lib.kit.contract` lists what a skin draws, in three sections. A skin
draws an **archetype** (a behaviour such as Press or Range) by filling
its **slots**; the widgets made from an archetype (`button`, `switch`,
`check_button`) share its drawing unless the skin gives one an alias.

| section | what it holds | where |
|---|---|---|
| widgets | the controls (Press, Range, Plane, Selection, TextField, Scroll, Collection, Disclosure, Drag, Navigation), the display widgets drawn from a spec (`label`, `icon`, `spinner`, ...), the composites built from them, and the editor's Canvas and Dock | `contract.widgets` |
| windows | Popup and Shell (popovers, menus, dialogs, header bars, split views), the window's own pieces as `Window`'s slots (`contract.windows.chrome`: shadow, frame, the header bar's ground, title buttons, resize edges, the grounds popups are drawn on), and composites such as the preferences dialog | `contract.windows` |
| shell | a desktop's bars, docks, launcher, workspaces, tray, notifications, OSDs, quick settings, lock and login screens, on-screen keyboard, window switcher and wallpaper, and the named drawings a shell asks for (`shell_icon`, `shell_card`, ...) | `contract.shell` |

```lua
local contract = require("lib.kit.contract")
local function slots(section)
  local names = {}
  for name in pairs(section.archetypes) do names[#names + 1] = name end
  table.sort(names)
  for _, name in ipairs(names) do
    morf.log("info", name .. ": " .. table.concat(section.archetypes[name].slots, ", "))
  end
end
slots(contract.widgets)
slots(contract.windows)
slots(contract.shell)
morf.log("info", "Window: " .. table.concat(contract.windows.chrome.slots, ", "))
```

### Slots

Every archetype has `background` (laid beneath the control's own
children) and `content`, and adds its own: a range's `track`, `fill` and
`handle`, a press's `indicator`, `icon`, `label` and `badge`, a
navigation's `transition`. A drawing is either a function of the
control's live state `t` and its `spec`, returning a table of slot nodes,
or a table holding one such function per slot; a slot given as a function
is built only when first needed. `t` is read in bindings, so a drawing
is built once and follows the state from then on. A display widget's
drawing is a function of its spec returning its node.

A skin that does not draw an archetype or a widget keeps its parent's
drawing, and in the end `base`'s, which draws every slot of every
section; a drawing that replaces its parent's may hand the slots it does
not change to the one it replaced (3, below).

### Verbs

A drawing never animates on its own: it calls the kit's motion verbs
(`lib.kit.motion`), which a skin may replace one at a time. Each replaced
verb is given the one beneath it (its parent's, in the end base's) as its
first argument, `base`.

| verbs | what moves |
|---|---|
| `travel`, `body`, `hover` | a node carried between two boxes; a liquid plate that travels and rests (a selection, a switch's knob); a plate following the pointer |
| `press`, `feedback`, `focus` | the pressed tone poured from the press; what a control wears under the pointer and while pressed; the focus ring |
| `appear`, `pour` | a popup coming in and going (its exit too: `linger`); a dialog poured from the press that opened it |
| `reveal`, `edge`, `swap`, `morph`, `text_morph` | content shown as its control grows; a drawer's leading edge; one page giving way to the next; digits and text melting into new ones |
| `busy`, `busy_bar`, `stretch` | a spinner and a busy bar's slug; how a moving body squashes |
| `change_skin` | the old look drained away as a new skin or scheme comes in |
| `dismiss`, `overscroll`, `arrive` | a surface swiped away; a view pulled past its end; a surface's parts arriving in turn |
| `drag`, `page`, `notify`, `unlock`, `workspace` | the field verbs: something held and carried; a paged view turning; a notification arriving; a lock giving way; a workspace indicator's mark moving |

Two flags go beside them: `needs_pointer` (the skin's drawings read the
pointer's place) and `has_feedback` (its `feedback` draws something).

The five field verbs, like `dismiss`, `overscroll` and `arrive`, take
`(target, o)`: `o.progress` says where a gesture or the kit holds the thing
now (0 at rest, 1 done), and `o.release`, once given, where it goes when
let go. A gesture feeds its progress into the same verb the kit calls,
so a drag, a swipe between pages and a notification arriving move the
same way whether a finger or the program moves them. The target is a
control's node or a surface handle; the base skin animates the field
parameters of the layers `draw.surface` names (`plate`'s corners,
displacement, seams, outline).

**Timing belongs to the tokens and the verbs.** A skin's drawings take
durations, easings and springs from `theme.duration`, `theme.motion` and
the verbs, never as numbers of their own, so the appearance's `motion`
preset, `speed` and `reduce_motion` reach every movement in one place
(`lib.kit.motion`'s `style`). `draw.timing(name)` gives a named motion of
the tokens as a behaviour takes it -- a spring, or a tween `{ duration,
easing }` with no length and its curve kept when motion is reduced -- and
falls back to base's when a skin's tokens lack the name: `pop`, `glide`,
`slide`, `lift`, `fade`, `flood`, `pour`, `settle`, `row_enter`,
`row_exit`, `shake`, `countdown`, the battery's `charge`, `mark` and
`tint`, and the rest of `skins/base/tokens.lua`.
A skin restyles one by naming it in its own `tokens.motion`. `check.skin`
notes each place a drawing writes timing inline.

## Shape tokens

A skin's `tokens.shape` says how every surface is cut, edged, joined,
outlined and lifted; `draw.surface` reads it for each layer it draws.
`contract.shape` lists the words each field takes.

| field | takes |
|---|---|
| `corner` | for each size (`none`, `small`, `medium`, `large`, `full`) a `{ kind, radius }`; `kind` one of `round`, `chamfer`, `notch`, `square`, `steps` (`steps` cuts in steps of `edge_grid`); `full` takes a radius past half the shorter side. `corners(kind, radii)` of `skins.base.tokens` builds the table |
| `edge`, `edge_grid` | `smooth`, `hard` or `grid`; the grid in px a `grid` edge snaps to |
| `seam` | `{ profile, blend }`: how shapes join (`quadratic`, `circular`, `chamfer`, `stairs`, `groove`) and the radius of the join |
| `stroke` | `{ width, dash, dash_offset, trim_start, trim_end }`: the outline's width, its dash and gap lengths, where along them it starts, the part drawn |
| `depth` | `shadow`, `glow` and `inner`, each `{ offset_y, blur, spread, opacity }` (its `depth(offset_y, blur, spread, opacity)` builds one) |
| `window_radius`, `dialog_radius`, `card_radius`, `button_radius`, `popover_radius` | radii in px |
| `border_opacity`, `dim_opacity`, `focus_ring_width` | a border's and a dimmed control's opacity, the focus ring's width |
| `pill` | how what is round-ended or round is cut: `round` (base), `cut` (a pill control or a title button at its size class's corner, a menu's radio square) or `square` (pills, discs, dots, bar ends and check boxes square) |
| `lift` | how a card and a boxed list stand off their ground: `shade` (base: a soft shade under a faint edge) or `outline` (a line, no shade) |
| `field` | how a search entry and a spin button are cut: `box` (base) or `pill` |
| `fab` | how a floating action button is cut: `disc` (base) or `box` (at the small, medium or large size class's corner, by the button's size) |

The appearance's `corners` scales every radius, so a person can square
or round any skin.

```lua
local tokens = require("skins.base.tokens")
local shape = {
  corner = tokens.corners("chamfer", { small = 4, medium = 8, large = 12 }),
  edge = "smooth", edge_grid = 1,
  seam = { profile = "chamfer", blend = 6 },
  stroke = { width = 1.5 },
  depth = { shadow = tokens.depth(2, 8, 0, 0.2), glow = tokens.depth(0, 0, 0, 0), inner = tokens.depth(0, 0, 0, 0) },
}
morf.log("info", shape.corner.medium.kind .. " " .. shape.corner.medium.radius)
```

## Five ways to change a skin

From the least to the most work: a setting, a package that extends
another, one slot or one verb, a whole skin, a new archetype.

### 1. Settings

The appearance (`lib.kit.appearance`) is what a person sets, and every
skin follows it live: the skin itself, the scheme, contrast, the seed a
palette grows from, an accent, density, a scale on every radius and on
type, the faces, and the motion's preset, speed and reduction.

```lua
local appearance = require("lib.kit.appearance")
appearance.override {
  skin = "adwaita", scheme = "dark", contrast = "auto", seed = "#c2410c",
  density = "compact", corners = 0.5, text_scale = 1.1,
  motion = "calm", speed = 0.8, reduce_motion = "auto",
}
morf.log("info", appearance.get("skin") .. ", " .. appearance.get("motion"))
```

`override` holds for this process; `save` writes the user's file, which
every process follows. The motion preset (`calm`, `balanced`, `playful`)
slows or quickens every duration and spring and changes how much the
springs overshoot; `speed` multiplies it, and reduced motion lands
everything at once. Running controls restyle without being rebuilt.

### 2. A package that extends another

A skin is a folder `skins/<id>/` on a module root (the configuration's
folder, `$XDG_DATA_HOME/morf/site`, the installed library). Its manifest
names a module for each layer it changes and inherits the rest. Here
`ember` keeps base's drawings and motion, and changes its accent, its
face, its radii and how its shapes are cut:

```lua
-- skins/ember/skin.lua
return {
  api = 1, id = "ember", name = "Ember", extends = "base",
  palette = "skins.ember.palette",
  tokens = "skins.ember.tokens",
}
```

The palette is a function from the inputs (`dark`, `strong`, `seed`,
`variant`, `accent`) to every colour role; growing base's and changing
a few is the short way:

```lua
-- skins/ember/palette.lua
local morf = require("morf")
local base = require("skins.base.palette")
return function(inputs)
  local roles = base.make(inputs)
  roles.accent_fill = morf.color(inputs.dark and "#ff8a50" or "#c2410c")
  roles.accent_text = roles.accent_fill
  roles.accent_ink = morf.color(inputs.dark and "#1c0a00" or "#ffffff")
  return roles
end
```

Tokens are laid over the parent's; `shape`, `type`, `space` and `extra`
(the skin's own choices, read by its drawings) key by key, every other
field whole:

```lua
-- skins/ember/tokens.lua
local base = require("skins.base.tokens")
local radius = { small = 4, medium = 8, large = 12, window = 12, popover = 8, tooltip = 4 }
return {
  font = "Inter, IBM Plex Sans, sans-serif",
  radius = radius,
  shape = {
    window_radius = radius.window, card_radius = radius.large, button_radius = radius.small,
    popover_radius = radius.popover,
    corner = base.corners("chamfer", radius),
    seam = { profile = "chamfer", blend = 6 },
  },
}
```

Check it with `morf check --skin ember` and choose it with
`appearance.save { skin = "ember" }`. A package whose palette fails the
contrast ratios, whose chain is broken or whose kit fails the contract is
refused, and base stands in.

### 3. One slot or one verb

A package's `draw` names drawing modules, each a function
`(S, theme, draw)` run after its parent's: it replaces what it names in
`S` and may hand the rest to what was there. This one gives a range's
handle a diamond and keeps the range's other slots:

```lua
-- skins/ember/draw/range.lua
local ui = require("morf.ui")
local tokens = require("lib.kit.tokens")
return function(S)
  local parent = S.Range
  S.Range = function(t, spec)
    local slots = parent(t, spec)
    slots.handle = ui.Sdf { width = 18, height = 18, fill_color = tokens.role("accent_fill"),
      ui.SdfShape { shape = "box", radius = 2, rotation = 45, width = 12, height = 12, x = 3, y = 3 } }
    return slots
  end
end
```

A configuration can try a drawing before it is a package's:
`lib.kit.skin_package`'s `make` takes drawings to run past the
package's as `extend`:

```lua
local tokens = require("lib.kit.tokens")
local packages = require("lib.kit.skin_package")
package.loaded.kit = packages.make("base", { extend = { function(S, theme, draw)
  local parent = S.Press
  S.Press = function(t, spec)
    local slots = parent(t, spec)
    if spec.widget == nil or spec.widget == "button" then
      slots.background = draw.flat { anchors = { fill = true }, color = tokens.role("surface_raised") }
    end
    return slots
  end
end } })
local widgets = require("lib.kit.widgets")
widgets.button { label = "Square" }
```

A verb is replaced the same way, in the module the manifest names as
`motion`; a verb it does not name stays its parent's. This one brings
notifications in from the top, whatever edge the shell asks for, and
leaves how they move to the verb beneath:

```lua
-- skins/ember/motion.lua
local M = {}
function M.notify(base, target, o)
  local from_top = { from = "top" }
  for k, v in pairs(o) do if k ~= "from" then from_top[k] = v end end
  return base(target, from_top)
end
return M
```

The two modules join ember's manifest as
`draw = { "skins.ember.draw.range" }` and `motion = "skins.ember.motion"`.

A theme defined in a configuration takes its verbs beside its drawings:

```lua
local skin = require("lib.kit.skin")
skin.define("ember-calm", { skins = require("kit").skins, motion = {
  travel = function(base, node, from, to, duration) return base(node, from, to, duration * 1.5) end,
} })
skin.use("ember-calm")
```

### 4. A whole skin in Lua

Every shipped skin is Lua: `base` draws every slot of every section
and the others extend it. A skin of one's own can redraw as much as it
likes, down to shapes of its own: `ui.sdf_shape(name, { wgsl, params, cpu })`
registers a distance function any layer then names in `shape`, which
morphs, blends and takes outlines like the built-in ones. A ticket skin
whose buttons are cut with a bite out of each side:

```lua
-- skins/ticket/skin.lua
return {
  api = 1, id = "ticket", name = "Ticket", extends = "base",
  palette = "skins.ticket.palette",
  tokens = "skins.ticket.tokens",
  motion = "skins.ticket.motion",
  draw = { "skins.ticket.draw.shapes", "skins.ticket.draw.press" },
}
```

Shapes are compiled when the renderer starts, so the shape is registered
at the top of a drawing module, which runs as the kit is made while the
configuration loads; a configuration that may switch to the skin later
requires that module as it loads (`require("skins.ticket.draw.shapes")`):

```lua
-- skins/ticket/draw/shapes.lua
local ui = require("morf.ui")
ui.sdf_shape("ticket", {
  wgsl = [[
    let q = abs(p) - half;
    let box = length(max(q, vec2<f32>(0.0))) + min(max(q.x, q.y), 0.0);
    let bite = length(vec2<f32>(half.x - abs(p.x), p.y)) - notch;
    return max(box, -bite);
  ]],
  params = { notch = 6 },
  cpu = function(x, y, params)
    local qx, qy = math.abs(x) - params.half_width, math.abs(y) - params.half_height
    local box = math.sqrt(math.max(qx, 0) ^ 2 + math.max(qy, 0) ^ 2) + math.min(math.max(qx, qy), 0)
    local bite = math.sqrt((params.half_width - math.abs(x)) ^ 2 + y ^ 2) - params.notch
    return math.max(box, -bite)
  end,
})
return function() end
```

The press drawing cuts a button's ground as a ticket and keeps the
press's other slots; its colours come from roles, its movement from the
verbs the slots it keeps already call:

```lua
-- skins/ticket/draw/press.lua
local ui = require("morf.ui")
local tokens = require("lib.kit.tokens")
local ground, pressed = tokens.role("surface_raised"), tokens.role("accent_soft")
return function(S)
  local parent = S.Press
  S.Press = function(t, spec)
    local slots = parent(t, spec)
    if spec.widget == nil or spec.widget == "button" or spec.widget == "toggle_button" then
      slots.background = ui.Sdf { anchors = { fill = true },
        fill_color = function() return (t.down or t.checked) and pressed() or ground() end,
        ui.SdfShape { shape = "ticket", notch = 6, anchors = { fill = true } } }
    end
    return slots
  end
end
```

Its palette, tokens and motion modules are written as in 2 and 3. A
drawing that wants a box flat, with no shape, writes it
`draw.flat(props)`; every other `ui.Rect` is counted by the report
below as a drawing not yet on `draw.surface`.

### 5. A new archetype in Lua

`kit.archetype(name, impl)` registers a behaviour written in Lua: its
settings, signals, keys, slots and state, and handlers for presses,
drags, keys and focus. Its widgets are then made by
`widgets.<name>` like any other, and any skin draws its slots. A tally
counter that counts up when clicked and down with the Down key:

```lua
local ui = require("morf.ui")
local tokens = require("lib.kit.tokens")
local packages = require("lib.kit.skin_package")
local kit = packages.make("base", { extend = { function(S)
  S.Tally = {
    count = function(t)
      return ui.Text { anchors = { center_in = true }, color = tokens.role("ink"),
        text = function() return tostring(t.count) end }
    end,
  }
end } })
package.loaded.kit = kit

local function set(a, count)
  if count == a.state.count or count < 0 then return end
  a.state.count = count
  a:raise("changed", count)
end
kit.archetype("Tally", {
  settings = { "count" },
  signals = { "changed" },
  keys = { "Up", "Down", "Home" },
  slots = { "count" },
  role = "button",
  state = { count = 0 },
  widgets = { "tally" },
  click = function(a) set(a, a.state.count + 1) end,
  key = function(a, name)
    if name == "Up" then set(a, a.state.count + 1) return true end
    if name == "Down" then set(a, a.state.count - 1) return true end
    if name == "Home" then set(a, 0) return true end
    return false
  end,
  actions = { click = function(a) set(a, a.state.count + 1) return true end },
})

local widgets = require("lib.kit.widgets")
widgets.tally { width = 48, height = 32, count = 3,
  on_changed = function(count) morf.log("info", "tally " .. count) end }
```

A skin that leaves a slot of a Lua archetype undrawn is not refused;
`check.slots(kit)` and `morf check --skin` list it as a warning.

## Checking a skin

`morf check --skin <id>` (`lib.kit.check.skin(id)` in Lua) makes the
package's kit in its light, dark and high-contrast variants and holds each
to the contract, to the contrast ratios and to the verbs, and each
composite it draws by name (an accordion, a rating, a range slider) to
draw something (`check.empty`); it notes the
chain, missing faces, the shell's coverage and each place a drawing
writes timing inline. `lib.kit.check_report.report(id)` (in Rust
`morf::testing::skin_report`) says how far a package has come, per
skin: the slots each section draws and lacks (the windows section
counting `Window`'s), the verbs it lacks, each text under 4.5:1 (body)
or 3:1 (large), the `ui.Rect`s left in each drawing (flat fills apart
from shaped ones, given a radius, border or shadow, which no shipped skin
has left), the Lua instructions
each control costs to build, and the inline timing:

```lua
local check = require("lib.kit.check")
local problems, notes = check.skin("base")
morf.log("info", #problems .. " problems, " .. #notes .. " notes")
local check_report = require("lib.kit.check_report")
for _, line in ipairs(check_report.lines(check_report.report("base"))) do morf.log("info", line) end
```

The `skin_checks` test prints that report for every shipped skin.
