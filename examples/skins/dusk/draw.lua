-- Dusk's button: its background slot a surface (draw.surface) whose
-- plate and state layers are notched at the tokens' `extra.plate_notch`,
-- with the press verb over it. Every other press control, and every slot
-- but the background, is adwaita's.
local ui = require("morf.ui")
local has = require("lib.kit.archetypes.press").has

local PLAIN = { button = true }

return function(S, theme, draw)
  local P = theme.P
  local parent = S.Press
  function S.Press(t, spec, node)
    local slots = parent(t, spec, node)
    if not PLAIN[spec.widget or "button"] or has(spec, "flat") or has(spec, "circular") or has(spec, "osd")
      or has(spec, "titlebutton") then
      return slots
    end
    local notch = theme.extra.plate_notch or 10
    local function ground()
      local p = P()
      if has(spec, "suggested") then return p.accent_bg end
      if has(spec, "destructive") then return p.destructive_bg end
      return p.view_bg
    end
    local function pressed() return P().window_fg:alpha(0.14) end
    local plate = draw.surface { id = "dusk-plate", anchors = { fill = true }, t = t, control = node, focus = true,
      fill = ground, border = { width = 1 },
      states = { hover = function() return P().window_fg:alpha(0.07) end, press = pressed },
      draw.motion.press(t, function() return notch end, pressed, ground) }
    for _, layer in pairs(draw.surface_of(plate).layers) do layer.corner, layer.radius = "notch", notch end
    if type(slots.background) == "userdata" then ui.destroy(slots.background, true) end
    slots.background = plate
    return slots
  end
end
