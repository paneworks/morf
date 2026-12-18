-- The default kit's Popup skin, in the Adwaita manner: raised grounds with
-- a hairline and a soft shadow; popovers from a button with a beak
-- filleted into their body (one distance field); dark translucent tooltips
-- and toasts; dialogs with the window's 15 px corners; a bottom sheet flush
-- with the edge it comes from. Each comes in from where it hangs -- a menu
-- grows out of its button, a sheet slides, a toast rises out of the
-- window's foot as a drop -- on
-- critically damped springs (none with motion reduced). What a popup holds
-- and how it behaves are not the skin's.
--
-- `S.popup_motion(widget, spec, state)` is how a popup comes in, which
-- lib.kit.archetypes.popup asks the skin for when it builds one.
local morf = require("morf")
local ui = require("morf.ui")

return function(S, theme, draw)
  local fade = draw.fade
  local P = theme.P
  local R = theme.radius
  local X = theme.extra or {}
  local get = draw.get
  local function shade(a) return morf.color("#000000"):alpha(a) end

  -- ------------------------------------------------------------ motion --

  local FLIP = { bottom = "top", top = "bottom", left = "right", right = "left" }
  local function is_flipped(t)
    local ok, v = pcall(function() return t.flipped end)
    return ok and v == true
  end
  --- The side of its anchor a popup hangs on and where along it.
  local function placement(t)
    local side, align = tostring(t.placement or "center"):match("^(%a+)%-?(%a*)$")
    side = side or "center"
    if is_flipped(t) and FLIP[side] then side = FLIP[side] end
    return side, (align ~= nil and align ~= "") and align or "center"
  end
  --- How a popup comes in (lib.kit.archetypes.popup asks for it).
  function S.popup_motion(widget, spec, state) return draw.motion.appear(widget, spec, state) end

  -- ----------------------------------------------------------- grounds --

  local function hairline() local p = P() return p.strong and p.border or fade(p.shade, p.dark and 0.9 or 0.55) end
  local function edge() return P().strong and 2 or 1 end
  local function raised() return P().popover_bg end
  --- A shadow `depth` (1 a menu, 2 a dialog, 3 a palette) under a ground.
  local function shadow(props, depth)
    props.shadow_color = function()
      local p = P()
      if p.strong then return shade(0) end
      return shade((p.dark and 0.36 or 0.09) + depth * 0.02)
    end
    props.shadow_blur = 3 + depth * 3
    props.shadow_offset_y = depth
    return props
  end

  --- A ground: `corners` (one radius, or { tl, tr, br, bl }), `color`,
  --- `border` (a colour binding), `width` (the border's), `depth`.
  local function ground(o)
    local c = type(o.corners) == "table" and o.corners or { o.corners, o.corners, o.corners, o.corners }
    return ui.Rect(shadow({ anchors = { fill = true },
      top_left_radius = c[1], top_right_radius = c[2], bottom_right_radius = c[3], bottom_left_radius = c[4],
      color = o.color or raised, border_width = o.width or edge, border_color = o.border or hairline,
      behavior = { color = { duration = theme.duration.small } } }, o.depth or 1))
  end

  -- A beak's box: the field's triangle is inscribed in it, its base sunk
  -- 3 px into the body and its tip 10.5 px out, towards the anchor.
  local BEAK, ROOM = 18, 24
  --- A body with a beak filleted into it as one distance field, its edge
  --- and shadow drawn round both: `radius`, `color`, `border`, `width`,
  --- `depth`, `beak = false` (none: only the neck). The beak sits on the
  --- side facing the anchor. Opening, a
  --- strip at the beak's tip joins the field and the seam is wide, so the
  --- body pours out of its button through a thick neck that thins to the
  --- beak; shutting, it melts back.
  local function beaked(t, o)
    local function at()
      local side, align = placement(t)
      local w, h = t.width or 0, t.height or 0
      local function along(len) return align == "start" and 22 or (align == "end" and len - 22 or len / 2) end
      if side == "bottom" then return along(w) - 9, -10.5, 0 end
      if side == "top" then return along(w) - 9, h - 7.5, 180 end
      if side == "right" then return -10.5, along(h) - 9, -90 end
      if side == "left" then return w - 7.5, along(h) - 9, 90 end
    end
    local function neck()
      local side, align = placement(t)
      local w, h = t.width or 0, t.height or 0
      local function along(len) return align == "start" and 22 or (align == "end" and len - 22 or len / 2) end
      -- With no beak to reach through, a stub out of the body itself.
      if o.beak == false then
        if side == "bottom" then return along(w) - 8, -6, 16, 10 end
        if side == "top" then return along(w) - 8, h - 4, 16, 10 end
        if side == "right" then return -6, along(h) - 8, 10, 16 end
        if side == "left" then return w - 4, along(h) - 8, 10, 16 end
        return
      end
      if side == "bottom" then return along(w) - 18, -12, 36, 2 end
      if side == "top" then return along(w) - 18, h + 10, 36, 2 end
      if side == "right" then return -12, along(h) - 18, 2, 36 end
      if side == "left" then return w + 10, along(h) - 18, 2, 36 end
    end
    local pour = theme.reduced and { duration = 0 } or { duration = 380, easing = "out_cubic" }
    local field = ui.Sdf(shadow({ anchors = { fill = true, margins = -ROOM }, blend_profile = "circular",
      blend = function() return (t.open or theme.reduced) and 6 or 18 end, behavior = { blend = pour },
      fill_color = o.color or raised, stroke_color = o.border or hairline, stroke_width = o.width or edge,
      ui.SdfShape { shape = "box", anchors = { fill = true, margins = ROOM }, radius = o.radius or R.large },
      ui.SdfShape { shape = "triangle", operation = "smooth_union", width = BEAK, height = BEAK,
        visible = function() return o.beak ~= false and at() ~= nil end,
        x = function() local x = at() return (x or 0) + ROOM end,
        y = function() local _, y = at() return (y or 0) + ROOM end,
        rotation = function() local _, _, r = at() return r or 0 end },
      ui.SdfShape { shape = "box", operation = "smooth_union", radius = o.beak == false and 5 or 2,
        visible = function() return neck() ~= nil end,
        x = function() local x = neck() return (x or 0) + ROOM end,
        y = function() local _, y = neck() return (y or 0) + ROOM end,
        width = function() local _, _, w = neck() return w or 0 end,
        height = function() local _, _, _, h = neck() return h or 0 end,
        opacity = function() return (t.open or theme.reduced) and 0 or 1 end,
        behavior = { opacity = theme.reduced and { duration = 0 } or { duration = 300, easing = "in_quad" } } },
    }, o.depth or 1))
    return ui.Item { anchors = { fill = true }, field }
  end

  local function stack(...) return ui.Item { anchors = { fill = true }, ... } end
  --- One hover for a whole menu (`spec.liquid`): a liquid plate that runs
  --- from row to row under the pointer and fades away off the rows (a
  --- moment late, so passing from one row to the next is one journey).
  local function hover_plate(spec)
    local liquid = spec.liquid
    if not liquid then return nil end
    return draw.motion.hover { radius = R.small,
      color = function() local p = P() return fade(p.window_fg, p.wash.hover) end,
      at = function()
        local i = liquid.hovered()
        if i ~= 0 then return liquid.box(i), i end
      end }
  end
  -- The archetype's dim slot would lay a shade over the popup itself; the
  -- layer's own scrim dims what is under it.
  local function none() return ui.Item {} end
  local function handle()
    return ui.Rect { anchors = { top = true, horizontal_center = true, top_margin = 10 }, width = 36, height = 4,
      radius = R.small == 0 and 0 or 2, z = 5,
      color = function() local p = P() return fade(p.window_fg, p.strong and 0.8 or 0.24) end }
  end

  -- ------------------------------------------------------------- looks --

  local LOOK = {}

  -- A popover menu from a button wears the beak; one from the pointer or
  -- a bar (`has_arrow = false`) does not.
  local POP, ALERT, TIP = R.popover or R.large, R.alert or R.window, R.tooltip or R.small
  function LOOK.popover_menu(t, spec)
    if spec.has_arrow == false then return { background = stack(ground { corners = POP }, hover_plate(spec)) } end
    return { background = stack(beaked(t, { radius = POP }), hover_plate(spec)) }
  end
  function LOOK.popover_menu_bar(_, spec)
    -- Hung from the bar: square where it meets it.
    return { background = stack(ground { corners = { R.small / 2, R.small / 2, POP, POP } }, hover_plate(spec)) }
  end
  function LOOK.dropdown(t, spec)
    if spec.has_arrow == false or X.dropdown_beak == false then return { background = ground { corners = R.medium } } end
    return { background = beaked(t, { radius = POP }) }
  end
  function LOOK.popover(t, spec)
    if spec.has_arrow == false then return { background = ground { corners = POP } } end
    return { background = beaked(t, { radius = POP }) }
  end
  -- A tooltip buds off what it tells of: no beak, but the neck it pours
  -- through, which lets go once it is out.
  function LOOK.tooltip(t)
    return { background = beaked(t, { radius = TIP, beak = false, depth = 0,
      width = function() return P().tooltip_bg and 1 or 0 end,
      border = function() return P().tooltip_border or "transparent" end,
      color = function() local p = P() return p.tooltip_bg or (p.strong and p.window_fg or shade(0.82)) end }) }
  end

  -- Dialogs, on the dialog's ground; square at the foot as a bottom sheet.
  local function dialog(t, spec, radius)
    radius = radius or R.window
    local foot = function() return t.presented == "bottom_sheet" and 0 or radius end
    local plain = ground { corners = { radius, radius, foot, foot }, depth = 2,
      color = function() return P().dialog_bg end }
    local frame = ui.Rect { anchors = { fill = true }, z = 40,
      top_left_radius = radius, top_right_radius = radius, bottom_right_radius = foot, bottom_left_radius = foot,
      color = "transparent", border_width = edge, border_color = hairline }
    return {
      background = spec.pour and draw.motion.pour(t, spec, { radius = radius, plain = plain, frame = frame,
        color = function() return P().dialog_bg end,
        dress = function(props)
          props.stroke_width, props.stroke_color = edge, hairline
          return shadow(props, 2)
        end }) or plain,
      enter = frame,
    }
  end
  LOOK.dialog, LOOK.about_dialog = dialog, dialog
  function LOOK.alert_dialog(t, spec) return dialog(t, spec, ALERT) end
  LOOK.preferences_dialog, LOOK.shortcuts_dialog = dialog, dialog

  -- AdwBottomSheet: flush with the bottom, a drag handle at its top. Its
  -- ground is one field with a strip under the root's foot: rising, the
  -- seam is wide and the sheet flares into the edge as it leaves it; up,
  -- the seam and the strip are gone.
  function LOOK.bottom_sheet(t, spec)
    if not spec.root then
      return { background = ground { corners = { R.window, R.window, 0, 0 }, depth = 2 }, content = handle() }
    end
    local body = ui.Item { anchors = { fill = true } }
    local lower = ui.Item { anchors = { left = true, right = true, bottom = true },
      height = function() return (t.height or 0) / 2 end }
    local floor = ui.Item { anchors = { left = true, right = true, bottom = true, bottom_margin = -14 }, height = 12,
      accessible_hidden = true }
    ui.reparent(floor, spec.root)
    local up = function() return t.open or theme.reduced end
    local settle = theme.reduced and { duration = 0 } or { duration = 400, easing = "in_out_quad" }
    local field = ui.Sdf(shadow({ anchors = { fill = true, margins = -96 }, fill_color = raised,
      stroke_color = hairline, stroke_width = edge,
      blend = function() return up() and 0 or 56 end, behavior = { blend = settle },
      ui.SdfShape { shape = "box", track = body, radius = R.window },
      ui.SdfShape { shape = "box", track = lower },
      ui.SdfShape { shape = "box", track = floor, operation = "smooth_union",
        opacity = function() return up() and 0 or 1 end, behavior = { opacity = settle } } }, 2))
    return { background = ui.Item { anchors = { fill = true },
      on_destroyed = function() ui.destroy(floor, true) end, body, lower, field }, content = handle() }
  end

  -- AdwToast: words alone on the dark pill, which rises out of the
  -- window's bottom edge like a drop: the pill and a strip under that edge
  -- are one field, its seam wide while the toast is shut and gone once it
  -- is up, so the neck between them thins and lets go; shut, it sinks and
  -- the edge takes it back. Without a window root, the pill alone.
  local SEAM = 26
  function LOOK.toast(t, spec)
    local color = function() local p = P() return p.toast_bg or (p.strong and p.window_fg or shade(0.84)) end
    local pill = ui.Item { anchors = { fill = true } }
    local edge = spec.root and ui.Item { anchors = { left = true, right = true, bottom = true, bottom_margin = -6 },
      height = 6, accessible_hidden = true } or nil
    if edge then ui.reparent(edge, spec.root) end
    local field = ui.Sdf { anchors = { fill = true, margins = -56 }, fill_color = color,
      blend = function() return (t.open or theme.reduced) and 0 or SEAM end,
      behavior = { blend = { duration = theme.reduced and 0 or 620, easing = "in_quad" } },
      ui.SdfShape { shape = "box", track = pill, radius = R.small == 0 and 0 or 999 },
      edge and ui.SdfShape { shape = "box", track = edge, operation = "smooth_union" } or nil }
    return { background = ui.Item { anchors = { fill = true },
      on_destroyed = function() if edge then ui.destroy(edge, true) end end, pill, field } }
  end
  -- A desktop notification: a raised card.
  function LOOK.notification() return { background = ground { corners = R.large, depth = 2 } } end

  for widget, look in pairs(LOOK) do
    S[widget] = function(t, spec)
      local slots = look(t, spec)
      slots.dim = none()
      return slots
    end
  end

  --- Any other popup: the popover's ground.
  function S.Popup()
    return { dim = none(), background = ground { corners = POP } }
  end
end
