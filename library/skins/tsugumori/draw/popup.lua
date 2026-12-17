-- The tsugumori skin's popups, halo's Tsugumori: square grounds edged in
-- the primary's tint under a soft shadow, a menu's top lit in the primary,
-- no beak. A panel arrives as a unit: clipped in from its left under a
-- cover of the primary naming it (カゲロウ, コンゴウ, ...), which uncovers
-- to the right; it leaves the same way back (skins.tsugumori.fx). A
-- tooltip or a toast opens from a band across its middle.
local morf = require("morf")
local ui = require("morf.ui")
local fx = require("skins.tsugumori.fx")

return function(S, theme, draw)
  local P, R, fade = theme.P, theme.radius, draw.fade
  local function shade() local p = P() return morf.color("#000000"):alpha(p.dark and 0.44 or 0.16) end

  local function ground(o)
    local node = ui.Rect { anchors = { fill = true }, color = o.color or function() return P().popover_bg end,
      border_width = o.width or 1, border_color = function() return P().line_strong end,
      shadow_color = o.flat and nil or shade, shadow_blur = (not o.flat) and 26 or nil,
      shadow_offset_y = (not o.flat) and 8 or nil }
    if o.lit then
      ui.reparent(ui.Rect { anchors = { left = true, right = true, top = true }, height = 2,
        color = function() return P().accent_fill end }, node)
    end
    return node
  end
  local function stack(...) return ui.Item { anchors = { fill = true }, ... } end
  -- One hover for a whole menu (`spec.liquid`): a plate put on the row under
  -- the pointer that reads in there (draw.motion.hover).
  local function hover_plate(spec)
    local liquid = spec.liquid
    if not liquid then return nil end
    return draw.motion.hover { radius = 0, color = function() return P().hover end,
      at = function()
        local i = liquid.hovered()
        if i ~= 0 then return liquid.box(i), i end
      end }
  end
  local function none() return ui.Item {} end

  -- Each panel's unit: { name, code, size, hold }.
  local UNIT = {
    popover_menu = { "カゲロウ", "004  /  KAGEROU" }, popover_menu_bar = { "カゲロウ", "004  /  KAGEROU" },
    popover = { "ハヤブサ", "005  /  HAYABUSA", 18 }, dropdown = { "ライデン", "002  /  RAIDEN" },
    dialog = { "コンゴウ", "009  /  KONGOU", 32, 185 }, alert_dialog = { "コンゴウ", "009  /  KONGOU", 32, 185 },
    about_dialog = { "ツクヨミ", "001  /  TSUKUYOMI", 32, 185 },
    preferences_dialog = { "シラヌイ", "003  /  SHIRANUI", 32, 185 },
    shortcuts_dialog = { "ハガネ", "006  /  HAGANE", 32, 185 },
    bottom_sheet = { "アマテラス", "007  /  AMATERASU" }, notification = { "ライデン", "002  /  RAIDEN" },
  }
  local LOCKED = { tooltip = true, toast = true }
  --- The slot that brings `node` (the popup) in and takes it out as `t.open`
  --- turns; built open, it is already there.
  local function entrance(t, widget, spec, node)
    local play
    if LOCKED[widget] then
      play = fx.lock(node)
    else
      local unit = UNIT[widget] or UNIT.popover_menu
      play = fx.cover(node, { unit = spec.unit or unit[1], code = "TS  /  " .. (spec.unit_code or unit[2]),
        size = unit[3] or 24, hold = unit[4] or 140, font = theme.caption_font or theme.font, mono = theme.font,
        fill = function() return P().accent_fill end, on_fill = function() return P().accent_ink end,
        bar = function() return P().ink end })
    end
    local holder = ui.Item { on_destroyed = function() play.stop() end }
    local was = t.open == true
    morf.effect("tsugumori.popup.arrive." .. tostring(holder), function()
      local open = t.open == true
      if open == was then return end
      was = open
      if theme.reduced then play.stop() return end
      play.play(open)
    end, { owner = holder })
    return holder
  end

  local LOOK = {}
  function LOOK.popover_menu(_, spec) return stack(ground { lit = true }, hover_plate(spec)) end
  LOOK.popover_menu_bar = LOOK.popover_menu
  function LOOK.dropdown() return ground { lit = true } end
  function LOOK.popover() return ground { lit = true } end
  function LOOK.tooltip()
    return ground { flat = true, width = 0, color = function() local p = P() return p.tooltip_bg or p.surface_inverse end }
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
  function LOOK.bottom_sheet() return ground { lit = true } end
  function LOOK.toast()
    return ground { flat = true, width = 0, color = function() local p = P() return p.toast_bg or p.surface_inverse end }
  end
  function LOOK.notification() return ground {} end

  for widget, look in pairs(LOOK) do
    S[widget] = function(t, spec, node)
      local slots = { background = look(t, spec), dim = none() }
      if widget == "bottom_sheet" then
        slots.content = ui.Rect { anchors = { top = true, horizontal_center = true, top_margin = 10 }, width = 32,
          height = 3, z = 5, color = function() return P().accent_fill end }
      end
      if node then slots.enter = entrance(t, widget, spec, node) end
      return slots
    end
  end

  --- Any other popup: the popover's ground.
  function S.Popup(t, spec, node)
    return { dim = none(), background = ground { lit = true }, enter = node and entrance(t, "popup", spec, node) or nil }
  end
end
