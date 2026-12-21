-- The pixel skin's popups, halo's Pixel: grounds cut in grid steps,
-- edged in the strong line and raised on a hard shadow two grid steps
-- deep, no beak; tooltips and toasts on the inverse ground; a menu's hover
-- a plate that jumps from row to row. Each forms through a rain of blocks
-- from its top with an ink band at its front (skins.pixel.fx) and goes back
-- up the same way. Every popup is drawn here, by widget, through the
-- Popup archetype.
local morf = require("morf")
local ui = require("morf.ui")
local fx = require("skins.pixel.fx")

local POPUPS = { "popover_menu", "popover_menu_bar", "dropdown", "popover", "tooltip", "dialog", "about_dialog",
  "preferences_dialog", "shortcuts_dialog", "alert_dialog", "bottom_sheet", "toast", "notification" }

return function(S, theme, draw)
  local P, R = theme.P, theme.radius
  local px = require("skins.pixel.parts")(theme, draw)

  function S.popup_motion(widget, spec, state) return draw.motion.appear(widget, spec, state) end

  local function inverse() local p = P() return p.tooltip_bg or p.surface_inverse end
  local function float(props) return px.ground("float", props) end
  local function stack(...) return ui.Item { anchors = { fill = true }, ... } end
  local function none() return ui.Item {} end

  -- One hover for a whole menu (`spec.liquid`): a plate that jumps from
  -- row to row in held steps (draw.motion.hover).
  local function hover_plate(spec)
    local liquid = spec.liquid
    if not liquid then return nil end
    return draw.motion.hover { radius = R.toggle or 2, color = function() return P().accent_soft end,
      at = function()
        local i = liquid.hovered()
        if i ~= 0 then return liquid.box(i), i end
      end }
  end

  -- How each forms: the rain's depth and its ink band.
  local FORM = { tooltip = { 48 }, toast = { 48, true } }
  local FULL = { 96, true }
  --- The slot that brings `node` (the popup) in and takes it out as
  --- `t.open` turns; built open, it is already there.
  local function entrance(t, widget, node)
    local how = FORM[widget] or FULL
    local form = fx.form(node, { wave = how[1], ink = how[2] and function() return P().accent_fill end or nil })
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
  function LOOK.popover_menu(_, spec) return stack(float(), hover_plate(spec)) end
  function LOOK.popover_menu_bar(_, spec)
    return stack(float { radius = { 0, 0, R.popover, R.popover } }, hover_plate(spec))
  end
  function LOOK.dropdown() return float() end
  function LOOK.popover() return float() end
  function LOOK.tooltip() return px.ground("osd", { size = "small", fill = inverse }) end
  function LOOK.toast() return px.ground("osd", { size = "small", fill = inverse, depth = px.shadow() }) end
  function LOOK.notification() return px.ground("card") end
  local function dialog(t, spec, radius)
    radius = radius or R.window
    local function foot() return t.presented == "bottom_sheet" and 0 or radius end
    local plain = float { size = "large", radius = { radius, radius, foot, foot },
      fill = function() return P().dialog_bg end }
    if spec.pour then
      return draw.motion.pour(t, spec, { radius = radius, plain = plain, color = function() return P().dialog_bg end,
        dress = function(props) return props end })
    end
    return plain
  end
  LOOK.dialog, LOOK.about_dialog, LOOK.preferences_dialog, LOOK.shortcuts_dialog = dialog, dialog, dialog, dialog
  function LOOK.alert_dialog(t, spec) return dialog(t, spec, R.alert or R.window) end
  function LOOK.bottom_sheet() return float { size = "large", radius = { R.window, R.window, 0, 0 } } end

  for _, widget in ipairs(POPUPS) do S[widget] = nil end

  --- The ground popup `widget` is drawn on, alone.
  function px.popup(widget, t, spec) return (LOOK[widget] or LOOK.popover)(t or {}, spec or {}) end

  --- Every popup, by its widget; one this skin does not know of is the
  --- popover's ground.
  function S.Popup(t, spec, node)
    local widget = spec.widget
    local look = LOOK[widget] or LOOK.popover
    local slots = { background = look(t, spec), dim = none() }
    if widget == "bottom_sheet" then
      slots.content = draw.surface { anchors = { top = true, horizontal_center = true, top_margin = 10 }, width = 32,
        height = 4, z = 5, size = "none", fill = function() return P().line_strong end }
    end
    if node then slots.enter = entrance(t, widget, node) end
    return slots
  end
end
