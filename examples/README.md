# Examples

Two kinds: **shells**, whole desktops you can run as your own, and **demos**,
one file each, showing one thing the engine does. Both use the Lua library in
[`../library`](../library), which `require("lib.…")` finds from here without
installing anything.

```
examples/
  shells/NAME/         a whole shell, laid out as ~/.config/morf/NAME is
    shell/init.lua     the shell (and lock/, greet/ when it has them)
    tests/             its specs
    README.md
  demos/TOPIC/*.lua    one-file demos: sdf, motion, render, text, desktop
  demos/assets/        the demos' pictures
  demos/tests/         the demos' specs, and specs of the engine's own behaviour
  skins/probe/         a skin package written outside the library
  skins/desk.lua       a desktop's bar on the live skin
  skins/tests/         the probe's spec
```

The library's own specs are in [`../library/tests`](../library/tests).

## Running

```sh
morf examples/demos/sdf/sdf-blobs.lua              # a demo
morf examples/shells/impasto/shell/init.lua        # a shell, from here
morf test examples/demos/tests/counter_spec.lua    # a spec
morf check examples/shells/impasto/shell/init.lua  # load it headless, report errors
```

To make a shell yours -- copied to `~/.config/morf/NAME` and run by a bare
`morf` -- after `make install`:

```sh
make apply --example impasto       # then: morf, or morf -c impasto
```

## Shells

| | |
|---|---|
| [`chillpill`](shells/chillpill) | a port of ChillPill-Shell, the pill bar for Hyprland |
| [`impasto`](shells/impasto) | a port of andreumassanet/impasto: an island, a dock, a desk |
| [`panacea`](shells/panacea) | a port of Panacea: one capsule at the top edge is the whole shell |

## Skins

[`skins/probe`](skins/probe) is a skin package written outside morf's
library: square corners, one monospace face, a fixed palette, a `travel`
that jumps and a `press` that flashes, and its own switch and button. Put
it on a module root to use it:

```sh
morf check --skin examples/skins/probe                     # its checks
cp -r examples/skins/probe ~/.local/share/morf/site/skins/
MORF_SKIN=probe morf examples/skins/desk.lua               # a bar drawn in it
```

[`skins/desk.lua`](skins/desk.lua) is a desktop's bar that follows the
appearance's skin live; `tests/probe_spec.lua` installs the probe in a
scratch site folder and turns the bar and the Adwaita gallery to it and
back by writing the appearance file.

## Demos

**sdf** -- distance fields: shapes that blend, morph and melt.
`sdf-gallery`, `sdf-foundation`, `sdf-field`, `sdf-compound`, `sdf-drawings`,
`sdf-glyph-morph`, `sdf-loaders`, `sdf-metaballs`, `sdf-blobs` (and its
`-blur`, `-chroma`, `-crt`, `-mouse` variants), `sdf-gravity`, `morph-stack`,
`m3shapes`, `path`, `masks`, `blend-compare`.

**motion** -- tweens, springs, keyframes and forces.
`motion-lab`, `keyframe-lab`, `physics-lab`, `transform`, `fluid-transform`,
`exit`, `drawers`.

**render** -- shaders, colour and the compositor.
`shader-gallery`, `lua-shader`, `crt-terminal`, `frosted-panel`,
`capture_gpu`, `material`, `palette`.

**text** -- type, input and terminals.
`font_axes`, `text-input`, `keyboard`, `terminal`, `fzf_launcher`.

**desktop** -- the pieces of a desktop.
`notifications`, `tray`, `audio`, `clipboard-history`, `overview`, `polkit`,
`greeter` (a login and lock screen), `crash` (what is shown when the shell
dies).
