-- Dial: base, with its ranges behaving as rotary knobs (a Range archetype
-- written in Lua) and its scales drawn as distance-field dials.
return {
  api = 1, id = "dial", name = "Dial", about = "scales as rotary knobs: a Range written in Lua, drawn as a field",
  draw = { "skins.dial.draw" },
}
