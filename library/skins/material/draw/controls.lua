-- The material skin's shell controls, M3 Expressive's: an icon in the
-- rounded symbols; a card raised on the content tone; a quick-settings
-- tile that is a pill off and squares toward a rounded square on, in the
-- primary; the tab bar of a navigation bar, its indicator a liquid pill
-- (draw.motion.body) that runs between the tabs; the skin's own button
-- and switch; a slider whose thick track splits round an upright handle.
local morf = require("morf")
local ui = require("morf.ui")

return function(S, theme, draw)
  local H = require("skins.material.draw.parts")(theme, draw)
  local P, fade, get = theme.P, draw.fade, draw.get
  local R = theme.radius
  local function clamp01(v) v = tonumber(v) or 0 return v < 0 and 0 or (v > 1 and 1 or v) end

  --- An icon by name, Material Symbols Rounded (`props.fill` fills it).
  function S.shell_icon(name, size, color, props) return draw.icon(name, size, color, props) end

  --- A toggle tile's ink: the primary's own ink while `spec.on()`.
  function S.shell_state_ink(spec)
    local on = spec.on or function() return false end
    return function()
      local p = P()
      if on() then return p.accent_ink end
      return spec.idle or p.ink
    end
  end

  --- A card holding a group of controls: `color` over the raised tone.
  function S.shell_card(spec)
    spec = spec or {}
    return H.ground("card", { z = -1, radius = spec.radius or R.large,
      fill = function() return spec.color and get(spec.color) or P().surface_raised end,
      depth = { "shadow", offset_y = 1, blur = 3, opacity = 0.12 } })
  end

  --- A quick-settings tile: `on()`, `area` (its MouseArea) or
  --- `pressed()`, `id`, `z`, `anchors`; a pill off, a rounded square
  --- on, squarer still while held.
  function S.shell_tile(spec)
    local on = spec.on or function() return false end
    local function pressed() return (spec.area and spec.area.pressed) or (spec.pressed and spec.pressed()) or false end
    local function hovered() return (spec.area and spec.area.hovered) or false end
    local function over() return on() and P().accent_ink or P().ink end
    local tile = draw.surface { id = spec.id, z = spec.z or -1, anchors = spec.anchors or { fill = true }, size = "full",
      radius = 28, fill_motion = H.effects, motion = H.effects,
      fill = function() local p = P() return on() and p.accent_fill or p.highest end,
      states = { hover = H.layer(0.08, over), press = H.layer(0.12, over) },
      on = { hover = hovered, press = pressed },
      border = { width = function() return P().strong and 2 or 0 end, color = function() return P().ink end } }
    return H.morph(tile, function()
      local h = tile.layout_height or 56
      if pressed() then return math.min(h / 2, 12), 0.3, "down" end
      if on() then return math.min(h / 2, 18), 0, "on" end
      return h / 2, 0, "off"
    end)
  end

  --- A button as the skin's Press draws one: `tone` "primary" is
  --- suggested, "destructive" or "error" destructive; `flat` too.
  function S.shell_button(t, spec)
    local s = {}
    for k, v in pairs(spec) do s[k] = v end
    s.widget = "button"
    if not s.variant then
      local tone = get(s.tone)
      if tone == "primary" or s.suggested == true then s.variant = "suggested"
      elseif tone == "destructive" or tone == "error" then s.variant = "destructive"
      elseif s.flat == true then s.variant = "flat" end
    end
    if s.custom_color ~= true then s.color, s.ink = nil, nil end
    return (draw.skins or S).Press(t, s)
  end

  --- A switch as the skin's Press draws one.
  function S.shell_switch(t, spec)
    local s = {}
    for k, v in pairs(spec) do s[k] = v end
    s.widget = "switch"
    return (draw.skins or S).Press(t, s)
  end

  --- A navigation bar: `t.current`, `spec.items` (`{ name, icon,
  --- icon_build }`), `width_of`, `height` (54), `pad` (4), `growing`,
  --- `icons_only`, `item_id(i, entry)`, `tab_id`. The chosen tab's icon
  --- sits in a pill of the primary container that runs to the next as a
  --- liquid body; its icon fills and its label is the primary's.
  function S.shell_tabs(t, spec)
    local list = type(spec.items) == "function" and spec.items() or (spec.items or {})
    local growing = spec.growing == true
    local pad, high = spec.pad or 4, spec.height or 54
    local PW, PH = 56, math.min(30, math.max(22, high - 28))
    local top = spec.icons_only and math.floor((high - PH) / 2) or math.max(2, math.floor((high - PH - 18) / 2))
    local function width() local w = get(spec.width_of) or t.width return w > 0 and w or 360 end
    local function slot() return math.max(1, (width() - 2 * pad) / math.max(1, #list)) end
    local body = draw.motion.body { radius = PH / 2, size = "full", color = function() return P().accent_soft end }
    if spec.tab_id then body.track.id = spec.tab_id .. "-tab-indicator" end
    local last
    morf.effect("material.shell_tabs." .. tostring(body.track), function()
      local box = { (growing and 0 or pad) + (math.max(1, t.current) - 1) * slot() + (slot() - PW) / 2, top, PW, PH }
      if last and last ~= t.current then body.go(box) else body.place(box) end
      last = t.current
    end, { owner = body.track })
    return {
      indicator = body.node,
      background = ui.Item { anchors = { fill = true } },
      container = function()
        if growing then return ui.Flex { anchors = { fill = true }, direction = "row", padding = 0 } end
        return ui.Item { anchors = { fill = true } }
      end,
      place = function(i)
        if growing then return { width = 10, height = high, layout = { grow = 1 } } end
        return { y = 0, height = high, width = slot, x = function() return pad + (i - 1) * slot() end }
      end,
      item = function(i, entry, s)
        local name = spec.item_id and spec.item_id(i, entry) or ("tab-" .. i)
        local function ink() local p = P() return s.current() and p.accent_soft_ink or p.ink_dim end
        return ui.Item { anchors = { fill = true },
          draw.surface { anchors = { horizontal_center = true }, y = top, width = PW, height = PH, size = "full",
            states = { hover = H.layer(0.08) }, on = { hover = function() return s.hovered() and not s.current() end },
            motion = H.effects },
          ui.Item { anchors = { horizontal_center = true }, y = top + (PH - 20) / 2, width = 20, height = 20,
            entry.icon_build and entry.icon_build(s.current, name .. "-icon")
              or draw.icon(entry.icon, 20, ink, { id = name .. "-icon", anchors = { center_in = true },
                fill = function() return s.current() end }) },
          not spec.icons_only and draw.text { anchors = { horizontal_center = true }, y = top + PH + 2,
            text = entry.name or "", font_size = theme.size.small, font_weight = function() return s.current() and 700 or 500 end,
            color = function() local p = P() return s.current() and p.ink or p.ink_dim end } or nil }
      end,
    }
  end

  --- A slider with its icon and reading: `t` a Range's state, `spec`
  --- `width`, `height` (38), `icon` (inside the track's start),
  --- `label` (false: no reading), `reading(position)`. Its track is a
  --- thick capsule split either side of an upright handle.
  function S.shell_slider(t, spec)
    local high = get(spec.height) or (spec.bar_height or 38)
    local read_w = spec.label ~= false and (spec.reading and 64 or 44) or 0
    local function W() return math.max(1, get(spec.width) or t.width) end
    local cy = math.floor(high / 2)
    local TR = math.min(30, math.max(16, high - 10))
    local HW, GAP = 4, 5
    local function rail_w() return math.max(20, W() - read_w - (read_w > 0 and 10 or 0)) end
    local function split() return rail_w() * clamp01(t.visual_position) end
    local function hw() return t.down and 2 or HW end
    local function lead_w() return math.max(0, split() - hw() / 2 - GAP) end
    local function rest_x() return math.min(rail_w(), split() + hw() / 2 + GAP) end
    local slots = {
      track = ui.Item { id = spec.id and spec.id .. "-track", x = 0, y = 0, width = rail_w, height = high },
      background = draw.surface { x = rest_x, y = cy - TR / 2, height = TR, size = "full",
        width = function() return math.max(0, rail_w() - rest_x()) end,
        radius = { 3, TR / 2, TR / 2, 3 }, visible = function() return rail_w() - rest_x() > 1 end,
        fill = function() return P().accent_soft end },
      fill = draw.surface { id = spec.id and spec.id .. "-level", x = 0, y = cy - TR / 2, height = TR, size = "full",
        width = lead_w, radius = { TR / 2, 3, 3, TR / 2 }, visible = function() return lead_w() > 1 end,
        fill = function() return P().accent_fill end },
      handle = draw.surface { id = spec.id and spec.id .. "-handle", size = "full", z = 2,
        x = function() return split() - hw() / 2 end, y = cy - (TR + 12) / 2, width = hw, height = TR + 12,
        behavior = { width = H.spatial }, fill = function() return P().accent_fill end },
      second_handle = draw.ring(t, 6, "small"),
    }
    if spec.icon then
      slots.ticks = draw.icon(spec.icon, 18, function()
        local p = P()
        return lead_w() > 30 and p.accent_ink or p.accent_soft_ink
      end, { id = spec.id and spec.id .. "-icon", x = 8, y = cy - 9, width = 18, height = 18, z = 4 })
    end
    if spec.label ~= false then
      slots.value_label = draw.text { id = spec.id and spec.id .. "-value", x = function() return W() - read_w end,
        y = cy - 9, width = read_w, height = 18, horizontal_alignment = "right", font_size = theme.size.small,
        font_weight = 500, color = H.dim, text = function()
          if spec.reading then return spec.reading(clamp01(t.position)) end
          return ("%d%%"):format(math.floor(clamp01(t.position) * 100 + 0.5))
        end }
    end
    return slots
  end
end
