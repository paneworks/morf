-- The material skin's popups, M3's: menus on the container tone with 16 px
-- corners and an elevation shade, no beak, one liquid hover for all their
-- rows (draw.motion.hover); plain tooltips and snackbars on the inverse
-- surface; dialogs on the high container with 28 px corners, poured out of
-- the press that opened them (draw.motion.pour); a bottom sheet round at
-- the top with a drag handle; a notification a raised card. Each is the
-- Popup drawing's, chosen by the widget; how it comes in is the appear
-- verb's.
local ui = require("morf.ui")

return function(S, theme, draw)
  local P, fade = theme.P, draw.fade
  local R = theme.radius
  local effects = theme.motion.effects or theme.motion.spring
  local SHEET = R.alert or 28
  local LIFT = { "shadow", offset_y = 2, blur = 8, opacity = 0.2 }
  local HIGH = { "shadow", offset_y = 4, blur = 16, opacity = 0.24 }

  --- A ground filling the popup: `size`, `radius` (one or four),
  --- `fill`, `depth` (false: none).
  local function ground(o)
    return draw.surface { anchors = { fill = true }, size = o.size or "medium", radius = o.radius,
      fill = o.fill or function() return P().surface_float end, fill_motion = effects,
      depth = o.depth ~= false and (o.depth or LIFT) or nil,
      border = { width = function() return P().strong and 2 or 0 end, color = function() return P().ink end } }
  end
  local function inverse() local p = P() return p.toast_bg or p.surface_inverse end

  --- One hover for a whole menu (`spec.liquid`), running from row to row.
  local function hover_plate(spec)
    local liquid = spec.liquid
    if not liquid then return nil end
    return draw.motion.hover { radius = R.small, color = function() return fade(P().ink, 0.08) end,
      at = function()
        local i = liquid.hovered()
        if i ~= 0 then return liquid.box(i), i end
      end }
  end
  local function stack(...) return ui.Item { anchors = { fill = true }, ... } end

  local LOOK = {}
  function LOOK.popover_menu(_, spec)
    return { background = stack(ground { radius = R.popover }, hover_plate(spec)) }
  end
  function LOOK.popover_menu_bar(_, spec)
    return { background = stack(ground { radius = { 4, 4, R.popover, R.popover } }, hover_plate(spec)) }
  end
  function LOOK.dropdown(_, spec) return LOOK.popover_menu(_, spec) end
  function LOOK.popover() return { background = ground { radius = R.popover } } end
  function LOOK.tooltip()
    return { background = ground { size = "small", radius = R.tooltip, fill = inverse, depth = false } }
  end

  --- A dialog on the high container, square at its foot as a bottom
  --- sheet; poured out of its press when `spec.pour` says so.
  local function dialog(t, spec, radius)
    radius = radius or SHEET
    local function foot() return t.presented == "bottom_sheet" and 0 or radius end
    local plain = ground { size = "large", radius = { radius, radius, foot, foot }, depth = HIGH,
      fill = function() return P().surface_top end }
    if not spec.pour then return { background = plain } end
    return { background = draw.motion.pour(t, spec, { radius = radius, plain = plain,
      color = function() return P().surface_top end,
      dress = function(props)
        props.shadow_color = function() local p = P() return p.strong and p.shade:alpha(0) or p.shade end
        props.shadow_blur, props.shadow_offset_y = HIGH.blur, HIGH.offset_y
        return props
      end }) }
  end
  LOOK.dialog, LOOK.about_dialog, LOOK.preferences_dialog, LOOK.shortcuts_dialog = dialog, dialog, dialog, dialog
  function LOOK.alert_dialog(t, spec) return dialog(t, spec, SHEET) end

  --- M3's bottom sheet: round at the top, on the low container, its drag
  --- handle a short pill.
  function LOOK.bottom_sheet()
    return { background = ground { size = "large", radius = { SHEET, SHEET, 0, 0 }, depth = HIGH,
        fill = function() return P().surface_side end },
      content = draw.surface { anchors = { top = true, horizontal_center = true, top_margin = 12 }, width = 32,
        height = 4, size = "full", z = 5, fill = function() return fade(P().ink_dim, 0.5) end } }
  end
  --- M3's snackbar: the inverse surface, small corners, lifted.
  function LOOK.toast() return { background = ground { size = "small", radius = R.small, fill = inverse } } end
  function LOOK.notification()
    return { background = ground { size = "medium", radius = R.large, depth = HIGH,
      fill = function() return P().surface_raised end } }
  end

  for widget in pairs(LOOK) do S[widget] = nil end

  function S.Popup(t, spec)
    local look = LOOK[spec.widget]
    local slots = look and look(t, spec) or { background = ground { radius = R.popover } }
    slots.dim = ui.Item {}
    return slots
  end
end
