# Lattice

A whole skin written in Lua over `base`, with a shape of its own in WGSL
(docs/UI.md, "Shapes written in WGSL"): buttons, toggle buttons and
panels are hexagonal plates, flat along the top and bottom, pointed at the
ends.

| file | what it holds |
|---|---|
| `skin.lua` | the manifest |
| `palette.lua` | base's palette grown from a teal seed unless the appearance names one |
| `tokens.lua` | chamfered corners and seams, a heavier stroke, `extra.slant` (how far a plate's ends reach in, as a share of its height) |
| `shape.lua` | `lattice_hex`, registered with `ui.sdf_shape`: its distance in WGSL, the same in Lua as its `cpu` twin, `outside(x, y, width, height, slant)` and `region(box)`, an input region of the hexagon |
| `draw.lua` | the press plates and the panel's background as surfaces whose every layer is `lattice_hex`; a press plate holds an area that takes the presses landing off the hexagon, so the control hears only those on it |
| `motion.lua` | base's verbs, with the controls tracking the pointer the plates read |

A shape is compiled when the renderer starts, so choose the skin before
the program starts (the appearance file or `MORF_SKIN=lattice`), with the
folder on a module root as for any package:

```sh
cargo run --release -p morf --example gallery lattice
```

A bar can take the hexagon as its input region:

```lua
morf.surface.mask = require("skins.lattice.shape").region { width = 1280, height = 44 }
```

`examples/skins/tests/lattice_spec.lua` builds the gallery's Buttons and
Inputs pages and a bar in it, and checks its tokens, that every layer of
the plates is the hexagon, that a toggle ignores a press on its box's
corner and takes one in its middle, and the bar's region row by row:

```sh
MORF_SPEC_FILTER=lattice_spec cargo test -p morf --test example_specs
```
