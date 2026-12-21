# Dusk

A skin package that extends `adwaita` and changes it at two layers
(docs/UI.md, "Skins"): its tokens, and one drawing and one verb by name.

| file | what it changes |
|---|---|
| `skin.lua` | the manifest: `extends = "adwaita"`, its modules |
| `tokens.lua` | the palette (plum grounds, an amber accent kept whatever accent the desktop asks for) and the shape tokens (chamfered corners and seams, `extra.plate_notch`) |
| `draw.lua` | a plain button's `background` slot: a `draw.surface` whose plate and state layers are notched; every other slot and press control stays adwaita's |
| `motion.lua` | the `press` verb: adwaita's tone under a shade that sinks the plate while it is held |

To use it, put the folder on a module root, `$XDG_DATA_HOME/morf/site/skins/dusk`
(or add `examples` to `MORF_RUNTIME_PATH`), and choose it:

```sh
cargo run --release -p morf --example gallery dusk
```

`examples/skins/tests/dusk_spec.lua` installs it in a scratch site folder,
builds the gallery's Buttons page in it, and checks its tokens, the
button's field and its layers, and the verb running under a press:

```sh
MORF_SPEC_FILTER=dusk_spec cargo test -p morf --test example_specs
```
