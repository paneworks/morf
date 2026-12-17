-- The pixel skin's popups, halo's Pixel: flat grounds edged in the strong
-- line with no shadow, square-cornered, no beak; each forms through a rain
-- of blocks from its top with an ink band at the edge (skins.pixel.fx) in
-- sixteen steps, and goes back up the same way in twelve.
local morf = require("morf")
local ui = require("morf.ui")
local fx = require("skins.pixel.fx")

return function(S, theme, draw)
  local P, R, fade = theme.P, theme.radius, draw.fade

  local function ground(o)
    local c = type(o.corners) == "table" and o.corners or { o.corners, o.corners, o.corners, o.corners }
    return ui.Rect { anchors = { fill = true },
      top_left_radius = c[1], top_right_radius = c[2], bottom_right_radius = c[3], bottom_left_radius = c[4],
      color = o.color or function() return P().popover_bg end, border_width = o.width or 1,
      border_color = o.border or function() return P().line_strong end }
  end
  local function stack(...) return ui.Item { anchors = { fill = true }, ... } end
  -- One hover for a whole menu (`spec.liquid`): a plate that jumps from row
  -- to row in steps (draw.motion.hover).
  local function hover_plate(spec)
    local liquid = spec.liquid
    if not liquid then return nil end
    return draw.motion.hover { radius = R.toggle or 3,
      color = function() return P().accent_soft end,
      at = function()
        local i = liquid.hovered()
        if i ~= 0 then return liquid.box(i), i end
      end }
  end
  local function none() return ui.Item {} end

  -- How each forms: { wave, steps in, ms in, ink band }.
  local FORM = { tooltip = { 48, 8, 160 }, toast = { 48, 14, 300, true } }
  local FULL = { 96, 16, 320, true }
  --- The slot that brings `node` (the popup) in and takes it out as `t.open`
  --- turns; built open, it is already there.
  local function entrance(t, widget, node)
    local how = FORM[widget] or FULL
    local form = fx.form(node, { wave = how[1], steps = how[2], duration = how[3], out_steps = 12, out_duration = 230,
      ink = how[4] and function() return P().accent_fill end or nil })
    local holder = ui.Item { on_destroyed = function() form.stop() end }
    local was = t.open == true
    morf.effect("pixel.popup.form." .. tostring(holder), function()
      local open = t.open == true
      if open == was then return end
      was = open
      if theme.reduced then form.stop() return end
      form.play(open)
    end, { owner = holder })
    return holder
  end

  local LOOK = {}
  local POP, TIP = R.popover or R.small, R.tooltip or 3
  function LOOK.popover_menu(_, spec) return stack(ground { corners = POP }, hover_plate(spec)) end
  function LOOK.popover_menu_bar(_, spec)
    return stack(ground { corners = { 0, 0, POP, POP } }, hover_plate(spec))
  end
  function LOOK.dropdown() return ground { corners = POP } end
  function LOOK.popover() return ground { corners = POP } end
  function LOOK.tooltip()
    return ground { corners = TIP, width = 0,
      color = function() local p = P() return p.tooltip_bg or p.surface_inverse end }
  end
  local function dialog(t, spec, radius)
    radius = radius or R.window
    local foot = function() return t.presented == "bottom_sheet" and 0 or radius end
    local plain = ground { corners = { radius, radius, foot, foot }, color = function() return P().dialog_bg end }
    if spec.pour then
      return draw.motion.pour(t, spec, { radius = radius, plain = plain, color = function() return P().dialog_bg end,
        dress = function(props) return props end })
    end
    return plain
  end
  LOOK.dialog, LOOK.about_dialog, LOOK.preferences_dialog, LOOK.shortcuts_dialog = dialog, dialog, dialog, dialog
  function LOOK.alert_dialog(t, spec) return dialog(t, spec, R.alert or R.window) end
  function LOOK.bottom_sheet() return ground { corners = { R.window, R.window, 0, 0 } } end
  function LOOK.toast()
    return ground { corners = TIP, width = 0, color = function() local p = P() return p.toast_bg or p.surface_inverse end }
  end
  function LOOK.notification() return ground { corners = R.large } end

  for widget, look in pairs(LOOK) do
    S[widget] = function(t, spec, node)
      local slots = { background = look(t, spec), dim = none() }
      if widget == "bottom_sheet" then
        slots.content = ui.Rect { anchors = { top = true, horizontal_center = true, top_margin = 10 }, width = 32,
          height = 4, z = 5, color = function() return P().line_strong end }
      end
      if node then slots.enter = entrance(t, widget, node) end
      return slots
    end
  end

  --- Any other popup: the popover's ground.
  function S.Popup(t, _, node)
    return { dim = none(), background = ground { corners = POP }, enter = node and entrance(t, "popup", node) or nil }
  end
end
