-- The adwaita skin's Popup drawings, libadwaita's: a popover's ground and
-- its arrow one surface with one hairline round both, 15 px corners and a
-- soft shadow; menus washing the row under the pointer; the dark tooltip;
-- dialogs on the dialog's ground (an alert's corners 18 px); a bottom
-- sheet flush with the foot, its drag handle; the toast's dark pill; a
-- desktop notification as GNOME Shell's banner. How each comes in is the
-- `appear` verb's.
local ui = require("morf.ui")

return function(S, theme, draw)
  local A = require("skins.adwaita.parts")(theme, draw)
  local P, R, fade = theme.P, theme.radius, draw.fade
  local POP, ALERT, TIP, WIN = R.popover or 15, R.alert or 18, R.tooltip or 9, R.window or 15

  local FLIP = { bottom = "top", top = "bottom", left = "right", right = "left" }
  --- The side of its anchor a popup hangs on and where along it.
  local function placement(t)
    local side, align = tostring(t.placement or "center"):match("^(%a+)%-?(%a*)$")
    side = side or "center"
    local ok, flipped = pcall(function() return t.flipped end)
    if ok and flipped == true and FLIP[side] then side = FLIP[side] end
    return side, (align ~= nil and align ~= "") and align or "center"
  end

  -- The arrow: 24 px across its foot and 12 px out, GtkPopover's tail.
  local TAIL, OUT, ROOM = 24, 12, 16
  --- Where the arrow's box sits and how it turns, in the ground's space.
  local function tail(t)
    local side, align = placement(t)
    local w, h = t.width or 0, t.height or 0
    local function along(len) return align == "start" and 26 or (align == "end" and len - 26 or len / 2) end
    if side == "bottom" then return along(w) - TAIL / 2, -OUT, 0 end
    if side == "top" then return along(w) - TAIL / 2, h + OUT - TAIL, 180 end
    if side == "right" then return -OUT, along(h) - TAIL / 2, -90 end
    if side == "left" then return w + OUT - TAIL, along(h) - TAIL / 2, 90 end
  end

  --- A popover's ground: the body and, unless `beak` is false, its arrow
  --- joined in one field, edged and shadowed together.
  local function popover(t, beak, radius)
    local body = ui.Item { anchors = { fill = true, margins = ROOM } }
    local ground = A.ground("popover", { anchors = { fill = true, margins = -ROOM }, plate = false,
      ui.Item { anchors = { fill = true } } })
    local field = draw.surface_of(ground).field
    ui.reparent(draw.box({ track = body, fill_color = function() return P().popover_bg end }, "large", radius or POP), field)
    if beak ~= false then
      ui.reparent(ui.SdfShape { shape = "triangle", width = TAIL, height = TAIL, operation = "union",
        fill_color = function() return P().popover_bg end,
        visible = function() return tail(t) ~= nil end,
        x = function() local x = tail(t) return (x or 0) + ROOM end,
        y = function() local _, y = tail(t) return (y or 0) + ROOM end,
        rotation = function() local _, _, r = tail(t) return r or 0 end }, field)
    end
    return ui.Item { anchors = { fill = true }, body, ground }
  end

  --- A menu's rows washed under the pointer (the hover verb's), when it says
  --- which row is where (`spec.liquid`).
  local function rows(spec)
    local liquid = spec.liquid
    if not liquid then return nil end
    return draw.motion.hover { radius = R.small, color = A.ink(0.07),
      at = function()
        local i = liquid.hovered()
        if i ~= 0 then return liquid.box(i), i end
      end }
  end
  local function stack(...) return ui.Item { anchors = { fill = true }, ... } end
  local function none() return ui.Item {} end

  --- A dialog on the dialog's ground: `radius` its corners, square at the
  --- foot when presented as a bottom sheet; the hairline over its content.
  local function dialog(t, spec, radius)
    local function foot() return t.presented == "bottom_sheet" and 0 or radius end
    local corners = { radius, radius, foot, foot }
    local plain = A.ground("dialog", { radius = corners, border = false })
    local frame = draw.surface { anchors = { fill = true }, z = 40, size = "large", radius = corners, plate = false,
      border = { width = A.edge, color = A.hairline() } }
    return { background = spec.pour and draw.motion.pour(t, spec, { radius = radius, plain = plain, frame = frame,
      color = function() return P().dialog_bg end, dress = function(props) return props end }) or plain, enter = frame }
  end

  local LOOK = {}
  function LOOK.popover_menu(t, spec) return { background = stack(popover(t, spec.has_arrow), rows(spec)) } end
  function LOOK.popover_menu_bar(_, spec)
    return { background = stack(A.ground("popover", { radius = { R.small / 2, R.small / 2, POP, POP } }), rows(spec)) }
  end
  function LOOK.popover(t, spec) return { background = popover(t, spec.has_arrow) } end
  function LOOK.dropdown(t, spec)
    if spec.has_arrow == false then return { background = A.ground("popover", { size = "medium" }) } end
    return { background = popover(t, true) }
  end
  function LOOK.tooltip() return { background = A.ground("tooltip", { radius = TIP }) } end
  function LOOK.dialog(t, spec) return dialog(t, spec, WIN) end
  function LOOK.alert_dialog(t, spec) return dialog(t, spec, ALERT) end
  LOOK.about_dialog, LOOK.preferences_dialog, LOOK.shortcuts_dialog = LOOK.dialog, LOOK.dialog, LOOK.dialog
  function LOOK.bottom_sheet()
    return { background = A.ground("dialog", { radius = { WIN, WIN, 0, 0 } }),
      content = draw.surface { anchors = { top = true, horizontal_center = true, top_margin = 6 }, width = 40, height = 4,
        z = 5, size = "full", fill = function() local p = P() return fade(p.window_fg, p.strong and 0.8 or 0.25) end } }
  end
  function LOOK.toast()
    return { background = A.ground("toast", { border = { width = function() return P().strong and 1 or 0 end,
      color = function() return P().border end } }) }
  end
  function LOOK.notification()
    return { background = A.ground("card", { radius = 16, shadow = { offset_y = 2, blur = 8, spread = 2, color = A.shade(0.12) } }) }
  end

  --- Every popup, by its widget; any other on the popover's ground.
  function S.Popup(t, spec)
    local look = LOOK[spec.widget]
    local slots = look and look(t, spec) or { background = A.ground("popover", { radius = POP }) }
    slots.dim = none()
    return slots
  end
end
