# Dial

A skin package over `base` that replaces an archetype (docs/UI.md,
"Archetypes in Lua"): its ranges behave as rotary knobs, and its scales
are drawn as dials.

| file | what it holds |
|---|---|
| `skin.lua` | the manifest |
| `range.lua` | the Range archetype written in Lua. It keeps morf-kit's settings, signals, keys, slots and state fields, so every range (scale, spin button, scroll bar, range slider, rating) still works, and turns a knob: a press or drag on a square track sets the value by its angle round the centre, from `angle_from` (-135, from twelve o'clock) through `angle_sweep` (270); the arrows step, Page Up and Down page, Home and End go to the ends, and a screen reader can set, increment and decrement it |
| `draw.lua` | registers `range.lua` as `Range` (`lib.kit.archetype.define`, which `kit.archetype` calls) and draws a scale as a field: a round body, a pip at the value's angle, the focus ring while the keyboard holds it, the value beside it |

The archetype is registered for the process: a skin chosen after it draws
the same Lua ranges in its own look. Put the folder on a module root and
choose it:

```sh
cargo run --release -p morf --example gallery dial
```

`examples/skins/tests/dial_spec.lua` builds the gallery's Inputs page in
it and checks the scale's dial, its value by the angle of a press, its
keys, and what a screen reader reads and asks of it:

```sh
MORF_SPEC_FILTER=dial_spec cargo test -p morf --test example_specs
```
