-- Adwaita draw overrides replacing base liquid SDF widgets with clean,
-- understated libadwaita geometry and subtle timed transitions.
local morf = require("morf")
local ui = require("morf.ui")

return function(S, theme, draw)
  local fade = draw.fade
  local P = theme.P
  local R = theme.radius
  local get, quick, ring = draw.get, draw.quick, draw.ring

  local function shade(a) return morf.color("#000000"):alpha(a) end
  local function hairline() local p = P() return p.strong and p.border or fade(p.shade, p.dark and 0.9 or 0.55) end
  local function edge() return P().strong and 2 or 1 end
  local function raised() return P().popover_bg end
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
  local function ground(o)
    local c = type(o.corners) == "table" and o.corners or { o.corners, o.corners, o.corners, o.corners }
    return ui.Rect(shadow({ anchors = { fill = true },
      top_left_radius = c[1], top_right_radius = c[2], bottom_right_radius = c[3], bottom_left_radius = c[4],
      color = o.color or raised, border_width = o.width or edge, border_color = o.border or hairline,
      behavior = { color = { duration = theme.duration.small } } }, o.depth or 1))
  end

  local has = require("lib.kit.archetypes.press").has

  local function add_knob_specular(knob, size)
    ui.reparent(ui.Rect {
      anchors = { fill = true, margins = 1 }, z = 2, radius = size / 2 - 1,
      color = "transparent", border_width = 1,
      border_color = function()
        return P().strong and shade(0) or morf.color("#ffffff"):alpha(0.75)
      end,
    }, knob)
    ui.reparent(ui.Rect {
      anchors = { top = true, horizontal_center = true, top_margin = 2 }, z = 3,
      width = 6, height = 1.5, radius = 0.75,
      color = function()
        return P().strong and shade(0) or morf.color("#ffffff"):alpha(0.60)
      end,
    }, knob)
  end

  local function style_button_edge(t, spec, bg)
    if has(spec, "flat") or has(spec, "titlebutton") or has(spec, "osd") or has(spec, "toast") then return end
    local suggested, destructive, opaque = has(spec, "suggested"), has(spec, "destructive"), has(spec, "opaque")
    local raised = has(spec, "raised")
    local tinted = has(spec, "tinted") or (destructive and not opaque and (theme.extra or {}).destructive_tint ~= false)
    local filled = (suggested or destructive or opaque) and not tinted
    local round = has(spec, "pill") or has(spec, "circular")
    local corners = spec.corners
    local function btn_h() return (t.height and t.height > 0) and t.height or theme.control_height end
    local rad = round and function() return btn_h() / 2 end
      or (has(spec, "response") and (R.large or 12) or (R.small or 9))
    local function outer_color()
      local p = P()
      if p.strong then return shade(0) end
      return shade(p.dark and (filled and 0.26 or 0.28) or 0.12)
    end
    local function sheen_grad()
      local p = P()
      if p.strong then return { angle = 180, stops = { shade(0), shade(0) } } end
      local top_a = p.dark and (filled and 0.045 or 0.03) or (filled and 0.035 or 0.025)
      local bot = p.dark and shade(0) or shade(0.015)
      return { angle = 180, stops = { morf.color("#ffffff"):alpha(top_a), bot } }
    end
    if corners ~= nil then
      local function corner(i, inset)
        return function()
          local c = get(corners)
          local v = type(c) == "table" and (c[i] or 0) or 0
          return math.max(0, v - (inset or 0))
        end
      end
      ui.reparent(ui.Rect {
        anchors = { fill = true, margins = 1 }, z = 3, gradient = sheen_grad,
        top_left_radius = corner(1, 1), top_right_radius = corner(2, 1),
        bottom_right_radius = corner(3, 1), bottom_left_radius = corner(4, 1),
      }, bg)
      if not raised then
        ui.reparent(ui.Rect {
          anchors = { fill = true }, z = 4, color = "transparent", border_width = 1,
          border_color = outer_color,
          top_left_radius = corner(1), top_right_radius = corner(2),
          bottom_right_radius = corner(3), bottom_left_radius = corner(4),
        }, bg)
      end
      ui.reparent(ui.Rect {
        anchors = { fill = true, margins = 1 }, z = 5, color = "transparent", border_width = 1,
        border_color = function()
          local p = P()
          if p.strong then return shade(0) end
          local a = p.dark and (filled and 0.16 or 0.075) or (filled and 0.26 or 0.55)
          return morf.color("#ffffff"):alpha(a)
        end,
        top_left_radius = corner(1, 1), top_right_radius = corner(2, 1),
        bottom_right_radius = corner(3, 1), bottom_left_radius = corner(4, 1),
      }, bg)
      return
    end
    local inner_rad = type(rad) == "function"
      and function() return math.max(0, (rad() or 0) - 1) end
      or math.max(0, rad - 1)
    ui.reparent(ui.Rect {
      anchors = { fill = true, margins = 1 }, z = 3, radius = inner_rad, gradient = sheen_grad,
    }, bg)
    if not raised then
      ui.reparent(ui.Rect {
        anchors = { fill = true }, z = 4, radius = rad,
        color = "transparent", border_width = 1, border_color = outer_color,
      }, bg)
    end
    draw.bevel(bg, {
      radius = rad, z = 5, top = false,
      dark_alpha = filled and 0.16 or 0.075,
      light_alpha = filled and 0.26 or 0.55,
    })
  end

  -- Clean GtkSwitch, GtkCheckButton, radio, and dual-line button edges.
  local base_press = S.Press
  function S.Press(t, spec)
    if spec.widget == "switch" then
      local TW, TH, K = 46, 24, 20
      local function oy() return math.floor(((t.height and t.height > 0 and t.height or 32) - TH) / 2) end
      local function ox() return math.floor(((t.width and t.width > 0 and t.width or 52) - TW) / 2) end
      local slide = theme.reduced and { duration = 0 } or { duration = 170, easing = "out_cubic" }
      local function right() return (t.checked == true) ~= (t.mirrored == true) end
      local knob = ui.Rect {
        x = function() return ox() + (right() and (TW - K - 2) or 2) end,
        y = function() return oy() + math.floor((TH - K) / 2) end,
        width = K, height = K, radius = K / 2,
        color = function()
          local p = P()
          if p.strong then return t.checked and morf.color("#ffffff") or (p.knob or morf.color("#ffffff")) end
          return morf.color("#fafafa")
        end,
        gradient = function()
          local p = P()
          if p.strong then
            local c = t.checked and morf.color("#ffffff") or (p.knob or morf.color("#ffffff"))
            return { angle = 180, stops = { c, c } }
          end
          return { angle = 180, stops = { morf.color("#ffffff"), morf.color(p.dark and "#e8e8ec" or "#f2f2f5") } }
        end,
        border_width = 1,
        border_color = function()
          local p = P()
          if p.strong then return p.window_fg or p.ink end
          return shade(p.dark and 0.36 or 0.22)
        end,
        shadow_color = function()
          local p = P()
          return p.strong and shade(0) or shade(p.dark and 0.48 or 0.22)
        end,
        shadow_blur = 5, shadow_offset_y = 1.5,
        behavior = { x = slide, color = quick() },
      }
      add_knob_specular(knob, K)
      local trough = ui.Rect {
        x = ox, y = oy, width = TW, height = TH, radius = TH / 2,
        color = function()
          local p = P()
          local ac = p.accent_bg or p.accent_fill
          if t.checked then return t.hovered and ac:mix(p.accent_fg or p.accent_ink, 0.10) or ac end
          local off = p.dark and 0.18 or 0.16
          return fade(p.window_fg or p.ink, t.hovered and (off + 0.05) or off)
        end,
        border_width = 1,
        border_color = function()
          local p = P()
          if p.strong then return p.border end
          return shade(p.dark and (t.checked and 0.24 or 0.34) or (t.checked and 0.12 or 0.16))
        end,
        behavior = { color = quick(), border_color = quick() },
      }
      draw.recess(trough, { radius = TH / 2, dark_alpha = 0.30, bottom_alpha = 0.07 })
      ui.reparent(ui.Rect {
        x = function() return t.mirrored and (TW - 11.5) or 10 end,
        y = math.floor((TH - 8) / 2), width = 1.5, height = 8, radius = 0.75, z = 3,
        color = function()
          local p = P()
          return (p.accent_fg or p.accent_ink):alpha(t.checked and 0.65 or 0)
        end,
        behavior = { color = quick() },
      }, trough)
      ui.reparent(ui.Rect {
        x = function() return t.mirrored and 9 or (TW - 16) end,
        y = math.floor((TH - 7) / 2), width = 7, height = 7, radius = 3.5, z = 3,
        color = "transparent", border_width = 1.4,
        border_color = function()
          local p = P()
          return (p.window_fg or p.ink):alpha(t.checked and 0 or 0.32)
        end,
        behavior = { border_color = quick() },
      }, trough)
      return {
        background = trough,
        indicator = ui.Item { anchors = { fill = true }, knob },
        badge = ring(t, TH / 2),
      }
    end
    if spec.widget ~= "check_button" then
      local slots = base_press(t, spec)
      local w = spec.widget
      if slots and slots.background and w ~= "link_button" and w ~= "menu_item" and w ~= "tab_button" then
        style_button_edge(t, spec, slots.background)
      end
      return slots
    end
    local radio = spec.group ~= nil
    local S0 = 20
    local R0 = radio and S0 / 2 or math.min(6, R.small)
    local function on() return t.checked or (not radio and t.partial) end
    local fade_t = theme.reduced and { duration = 0 } or { duration = 150, easing = "out_cubic" }
    local box = ui.Rect { x = 3, width = S0, height = S0, radius = R0,
      y = function() return math.floor((((t.height and t.height > 0) and t.height or 26) - S0) / 2) end,
      color = function()
        local p = P()
        if on() then return t.hovered and p.accent_bg:mix(p.accent_fg, 0.1) or p.accent_bg end
        if t.down then return fade(p.window_fg, 0.20) end
        return fade(p.window_fg, t.hovered and 0.07 or 0)
      end,
      border_width = 2,
      border_color = function()
        local p = P()
        if on() then return fade(p.accent_bg, 0) end
        if p.strong then return fade(p.window_fg, 1) end
        return fade(p.window_fg, t.down and 0.35 or (t.hovered and 0.28 or 0.22))
      end,
      behavior = { color = fade_t, border_color = fade_t } }
    local mark
    if radio then
      mark = ui.Rect { anchors = { center_in = true }, width = 8, height = 8, radius = 4,
        color = function() return P().accent_fg end,
        opacity = function() return t.checked and 1 or 0 end,
        behavior = { opacity = fade_t } }
    else
      mark = draw.icon(function() return t.partial and "remove" or "check" end, 14, function() return P().accent_fg end,
        { anchors = { center_in = true }, font_weight = 700,
          opacity = function() return on() and 1 or 0 end,
          behavior = { opacity = fade_t } })
    end
    ui.reparent(mark, box)
    local slots = { background = box, badge = ring(t, radio and 12 or math.min(6, R.small)) }
    if spec.label then
      slots.content = ui.Row { gap = 4, align = "center",
        ui.Item { width = 26, height = 26 },
        draw.text { text = spec.label, elide = "right" } }
    end
    return slots
  end

  -- Clean popovers, tooltips, bottom sheets, and toasts without SDF melting.
  local FLIP = { bottom = "top", top = "bottom", left = "right", right = "left" }
  local function placement(t)
    local side, align = tostring(t.placement or "center"):match("^(%a+)%-?(%a*)$")
    side = side or "center"
    local ok, flipped = pcall(function() return t.flipped end)
    if ok and flipped == true and FLIP[side] then side = FLIP[side] end
    return side, (align ~= nil and align ~= "") and align or "center"
  end

  local function crisp_beaked(t, o)
    local rad = o.radius or R.popover or R.large
    local body = ground { corners = rad, color = o.color, border = o.border, width = o.width, depth = o.depth or 1 }
    if o.beak == false then return body end
    local function tip()
      local side, align = placement(t)
      local w, h = t.width or 0, t.height or 0
      local function along(len) return align == "start" and 22 or (align == "end" and len - 22 or len / 2) end
      if side == "bottom" then return along(w) - 9, -8, "M0 9 L9 0 L18 9 Z", "M0 9 L9 0 L18 9" end
      if side == "top" then return along(w) - 9, h - 1, "M0 0 L9 9 L18 0 Z", "M0 0 L9 9 L18 0" end
      if side == "right" then return -8, along(h) - 9, "M9 0 L0 9 L9 18 Z", "M9 0 L0 9 L9 18" end
      if side == "left" then return w - 1, along(h) - 9, "M0 0 L9 9 L0 18 Z", "M0 0 L9 9 L0 18" end
    end
    local function vertical() local s = placement(t) return s == "bottom" or s == "top" end
    local arrow = ui.Item {
      visible = function() return tip() ~= nil end,
      x = function() local x = tip() return x or 0 end,
      y = function() local _, y = tip() return y or 0 end,
      width = function() return vertical() and 18 or 9 end,
      height = function() return vertical() and 9 or 18 end,
      ui.Path { anchors = { fill = true },
        d = function() local _, _, d = tip() return d or "M0 0" end,
        fill_color = o.color or raised },
      ui.Path { anchors = { fill = true },
        d = function() local _, _, _, s = tip() return s or "M0 0" end,
        fill_color = "transparent", stroke_width = o.width or edge, stroke_color = o.border or hairline } }
    return ui.Item { anchors = { fill = true }, body, arrow }
  end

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

  local POP, TIP = R.popover or R.large, R.tooltip or R.small
  local function none() return ui.Item {} end
  local function stack(...) return ui.Item { anchors = { fill = true }, ... } end

  function S.popover_menu(t, spec)
    local bg = spec.has_arrow == false and ground { corners = POP } or crisp_beaked(t, { radius = POP })
    return { dim = none(), background = stack(bg, hover_plate(spec)) }
  end
  function S.dropdown(t, spec)
    local bg = (spec.has_arrow == false) and ground { corners = R.medium } or crisp_beaked(t, { radius = POP })
    return { dim = none(), background = bg }
  end
  function S.popover(t, spec)
    local bg = spec.has_arrow == false and ground { corners = POP } or crisp_beaked(t, { radius = POP })
    return { dim = none(), background = bg }
  end
  function S.tooltip()
    return { dim = none(), background = ground { corners = TIP, depth = 0,
      width = function() return P().tooltip_bg and 1 or 0 end,
      border = function() return P().tooltip_border or "transparent" end,
      color = function() local p = P() return p.tooltip_bg or (p.strong and p.window_fg or shade(0.82)) end } }
  end
  function S.bottom_sheet()
    local handle = ui.Rect { anchors = { top = true, horizontal_center = true, top_margin = 10 }, width = 40, height = 4,
      radius = 2, z = 5, color = function() local p = P() return fade(p.window_fg, p.strong and 0.8 or 0.25) end }
    return { dim = none(), background = ground { corners = { R.window, R.window, 0, 0 }, depth = 2,
      color = function() return P().dialog_bg end }, content = handle }
  end
  function S.toast()
    local color = function() local p = P() return p.toast_bg or (p.strong and p.window_fg or shade(0.84)) end
    return { dim = none(), background = ui.Rect(shadow({ anchors = { fill = true }, radius = 999, color = color,
      border_width = function() return P().strong and 1 or 0 end,
      border_color = function() return P().border end }, 2)) }
  end

  -- Clean text-field focus border without SDF circle flood.
  local FOOT = 22
  local function plain_ring(t, spec, radius)
    local function H() return math.max(0, (t.height or 0) - (spec.supporting and FOOT or 0)) end
    local function bad() return not t.acceptable and not t.empty end
    local fade_t = theme.reduced and { duration = 0 } or { duration = 150, easing = "out_cubic" }
    return ui.Rect { anchors = { left = true, right = true, top = true }, z = 6, height = H,
      radius = radius or R.small, color = "transparent", border_width = 2,
      border_color = function()
        local p = P()
        if bad() then return p.error_bg end
        return p.strong and p.accent_bg or p.focus
      end,
      opacity = function() return (t.focused or bad()) and 1 or 0 end,
      behavior = { opacity = fade_t, border_color = quick() } }
  end
  for _, name in ipairs { "entry", "password_entry", "search_entry", "text_view", "editable_label", "entry_row" } do
    local base_fn = S[name]
    if base_fn then
      S[name] = function(t, spec, node, send)
        local slots = base_fn(t, spec, node, send)
        if slots and slots.error then
          ui.destroy(slots.error, true)
          slots.error = plain_ring(t, spec, name == "text_view" and R.medium or R.small)
        end
        return slots
      end
    end
  end

  -- Clean discrete carousel dots without SDF smooth_union merging.
  function S.carousel_indicator_dots(t, spec)
    local fade_t = theme.reduced and { duration = 0 } or { duration = 160, easing = "out_cubic" }
    local slots = {
      background = ui.Item {},
      indicator = ui.Item {},
      item = function(_, _, s)
        return ui.Item { anchors = { fill = true },
          ui.Rect { anchors = { center_in = true },
            width = function() return s.current() and 8 or 6 end,
            height = function() return s.current() and 8 or 6 end,
            radius = function() return s.current() and 4 or 3 end,
            color = function()
              local p = P()
              if s.current() then return fade(p.window_fg, p.strong and 1 or 0.85) end
              return fade(p.window_fg, s.hovered() and 0.5 or (p.strong and 0.6 or 0.25))
            end,
            behavior = { width = fade_t, height = fade_t, radius = fade_t, color = fade_t } } }
      end,
    }
    if spec.delegate and not spec.plate then slots.indicator = ui.Item {} end
    return slots
  end

  -- Clean AdwSlider/GtkScale without knob squash-stretch or overshoot scale spring.
  local base_range = S.Range
  function S.Range(t, spec, node, send)
    local slots = base_range(t, spec, node, send)
    if slots and slots.handle and spec.widget == "scale" then
      slots.handle.stretch = nil
      slots.handle.scale = 1
    end
    return slots
  end
end
