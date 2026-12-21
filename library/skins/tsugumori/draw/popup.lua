-- The tsugumori skin's popups, halo's Tsugumori: one Popup drawing that
-- routes each popup by its widget, every ground a surface (draw.surface)
-- cut as a large one -- chamfered, edged in the primary's tint, under a
-- deep soft shade, a menu's top lit within in the primary, no beak. How
-- one boots in is the popup verb's (skins.tsugumori.motion, `appear`).
local ui = require("morf.ui")

return function(S, theme, draw)
  local P = theme.P
  local function edge() return P().strong and 2 or 1 end
  local function accent() return P().accent_fill end

  --- A ground: `o.color` (the popover's), `o.size` ("large"); `o.flat`
  --- without edge or shade, `o.lit` with the primary along its top.
  local function ground(o)
    local depth
    if not o.flat then depth = o.lit and { "shadow", { "inner", color = accent } } or "shadow" end
    return draw.surface { anchors = { fill = true }, size = o.size or "large",
      fill = o.color or function() return P().popover_bg end, fill_motion = draw.quick(),
      border = not o.flat and { width = edge, color = function() return P().line_strong end } or nil, depth = depth }
  end
  local function stack(...) return ui.Item { anchors = { fill = true }, ... } end
  -- One hover for a whole menu (`spec.liquid`): a plate put on the row under
  -- the pointer, which brackets lock onto (draw.motion.hover).
  local function hover_plate(spec)
    local liquid = spec.liquid
    if not liquid then return nil end
    return draw.motion.hover { size = "small", color = function() return P().hover end,
      at = function()
        local i = liquid.hovered()
        if i ~= 0 then return liquid.box(i), i end
      end }
  end
  local function none() return ui.Item {} end

  local LOOK = {}
  function LOOK.popover_menu(_, spec) return stack(ground { lit = true }, hover_plate(spec)) end
  LOOK.popover_menu_bar = LOOK.popover_menu
  function LOOK.popover() return ground { lit = true } end
  LOOK.dropdown, LOOK.bottom_sheet = LOOK.popover, LOOK.popover
  function LOOK.tooltip()
    return ground { flat = true, size = "small", color = function() local p = P() return p.tooltip_bg or p.surface_inverse end }
  end
  function LOOK.toast()
    return ground { flat = true, size = "small", color = function() local p = P() return p.toast_bg or p.surface_inverse end }
  end
  local function dialog(t, spec)
    local plain = ground { color = function() return P().dialog_bg end }
    if spec.pour then
      return draw.motion.pour(t, spec, { radius = 0, plain = plain, color = function() return P().dialog_bg end,
        dress = function(props) return props end })
    end
    return plain
  end
  for _, name in ipairs { "dialog", "alert_dialog", "about_dialog", "preferences_dialog", "shortcuts_dialog" } do
    LOOK[name] = dialog
  end
  function LOOK.notification() return ground {} end

  --- Every popup, by its widget; any other has the popover's ground.
  function S.Popup(t, spec)
    local widget = spec.widget
    local slots = { background = (LOOK[widget] or LOOK.popover)(t, spec), dim = none() }
    if widget == "bottom_sheet" then
      slots.content = draw.surface { anchors = { top = true, horizontal_center = true, top_margin = 10 }, width = 32,
        height = 3, z = 5, size = "none", fill = accent }
    end
    return slots
  end
end
