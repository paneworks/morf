-- Lattice's drawings: a button's and a toggle button's background, and a
-- panel's, as surfaces whose every layer is the lattice hexagon
-- (skins.lattice.shape). A control is hit by its plate, so it only hears
-- presses on the hexagon.
local ui = require("morf.ui")
local has = require("lib.kit.archetypes.press").has
local shape = require("skins.lattice.shape")

local PLATED = { button = true, toggle_button = true }

return function(S, theme, draw)
  local P = theme.P
  local share = theme.extra.slant or 0.35

  local function hex(node, slant)
    for _, layer in pairs(draw.surface_of(node).layers) do
      layer.shape = shape.NAME
      layer.slant, layer.id = slant, "lattice-hex"
    end
    return node
  end

  local parent = S.Press
  function S.Press(t, spec, node)
    local slots = parent(t, spec, node)
    if not PLATED[spec.widget or "button"] or has(spec, "flat") or has(spec, "circular") or has(spec, "osd")
      or has(spec, "titlebutton") then
      return slots
    end
    local function slant() return (t.height or 0) * share end
    local function ground()
      local p = P()
      if has(spec, "suggested") then return p.accent_bg end
      if has(spec, "destructive") then return p.destructive_bg end
      return p.view_bg
    end
    local plate = hex(draw.surface { id = "lattice-plate", anchors = { fill = true }, t = t, control = node,
      focus = true, fill = ground, border = {},
      states = { hover = function() return P().window_fg:alpha(0.08) end,
        checked = function() return P().view_bg:mix(P().accent_bg, 0.4) end,
        press = function() return P().window_fg:alpha(0.16) end } }, slant)
    if type(slots.background) == "userdata" then ui.destroy(slots.background, true) end
    slots.background = plate
    return slots
  end

  function S.Panel.background(t)
    return hex(draw.surface { id = "lattice-panel", anchors = { fill = true }, border = {},
      fill = function() return P().headerbar_bg end }, function() return (t.height or 0) * share end)
  end
end
