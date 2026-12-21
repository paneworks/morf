-- Lattice's drawings: a button's and a toggle button's background, and a
-- panel's, as surfaces whose every layer is the lattice hexagon
-- (skins.lattice.shape). A press plate holds an area that takes presses
-- landing off the hexagon, so the control only hears those on it.
local morf = require("morf")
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

  -- Enabled while the pointer, last seen by the control or by this area,
  -- is on the box off the hexagon.
  local function guard(t, slant)
    local at = morf.state { x = -1, y = -1 }
    local area = ui.MouseArea { id = "lattice-guard", anchors = { fill = true },
      enabled = function()
        return at.x >= 0 and shape.outside(at.x, at.y, t.width or 0, t.height or 0, slant())
      end,
      on_position_changed = function(_, _, _, _, x, y) at.x, at.y = x, y end,
      on_exited = function() at.x, at.y = -1, -1 end }
    morf.effect("lattice.guard." .. tostring(area), function()
      local x, y = t.pointer_x or -1, t.pointer_y or -1
      if x >= 0 then at.x, at.y = x, y end
    end, { owner = area })
    return area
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
        checked = function() return P().accent_bg end,
        press = function() return P().window_fg:alpha(0.16) end },
      guard(t, slant) }, slant)
    if type(slots.background) == "userdata" then ui.destroy(slots.background, true) end
    slots.background = plate
    return slots
  end

  function S.Panel.background(t)
    return hex(draw.surface { id = "lattice-panel", anchors = { fill = true }, border = {},
      fill = function() return P().headerbar_bg end }, function() return (t.height or 0) * share end)
  end
end
