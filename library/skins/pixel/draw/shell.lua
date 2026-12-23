-- The pixel skin's shell controls: a tile floods with the accent from its
-- start as it is switched on; the
-- current tab wears a plate of the accent that breaks up and streaks over
-- to the next. A heading comes together from its first letter as it is
-- drawn; a section is marked by a stair of three pixels; an avatar's
-- picture is cut in steps; the battery's level is a row of cells.
local morf = require("morf")
local ui = require("morf.ui")
local fx = require("skins.pixel.fx")
local battery = require("lib.kit.battery")

local HEADINGS = { "title_1", "title_2", "title_3", "title_4" }

return function(S, theme, draw)
  local P, get = theme.P, draw.get
  local press = require("lib.kit.archetypes.press")
  local function line() local p = P() return p.strong and p.border or p.line end
  local function eased(name) return { duration = theme.motion[name or "duration_long"] or 0, easing = fx.OUT } end

  --- A lit surface over a box: the accent, flooding in from its start
  --- while on(). props over the holder, size its corners.
  function draw.pixel_lit(props, size, on)
    local holder = ui.Item(props)
    local function w() return holder.layout_width or 0 end
    local function h() return holder.layout_height or 0 end
    local flood = fx.wipe { cell = 4, turn = 0, operation = "intersect", width = w, height = h, at = 0 }
    local running, was
    morf.effect("pixel.lit." .. tostring(holder), function()
      local now, far = on() == true, fx.across(0, w(), h(), 32)
      local turned = was ~= nil and was ~= now
      was = now
      if running then running:stop() running = nil end
      local time = eased()
      if not turned or time.duration <= 0 then flood.at = now and far or 0 return end
      running = morf.animation.play { { node = flood, property = "at", to = now and far or 0, duration = time.duration,
        easing = time.easing }, on_finished = function() running = nil end }
    end, { owner = holder })
    ui.reparent(fx.field { anchors = { fill = true }, fill_color = function() return P().accent_fill end,
      fx.box({ anchors = { fill = true } }, size), flood }, holder)
    return holder
  end

  --- An icon by name: the kit's draw.icon.
  function S.shell_icon(name, size, color, props) return draw.icon(name, size, color, props) end

  --- A tile's ink: the accent's own ink while it is on.
  function S.shell_state_ink(spec)
    local on = spec.on or function() return false end
    return function()
      local p = P()
      if on() then return p.accent_ink end
      return spec.idle or p.ink
    end
  end

  --- A card that holds a group of controls, lined.
  function S.shell_card(spec)
    spec = spec or {}
    return draw.surface { anchors = { fill = true }, z = spec.z or -1, size = "large",
      fill = function() return spec.color and get(spec.color) or P().surface_content end,
      border = { width = 1, color = line } }
  end

  --- A quick-settings toggle tile: on(), area (its MouseArea) or
  --- pressed(), id, z, anchors.
  function S.shell_tile(spec)
    local on = spec.on or function() return false end
    local function pressed() return (spec.area and spec.area.pressed) or (spec.pressed and spec.pressed()) or false end
    local function hovered() return (spec.area and spec.area.hovered) or false end
    return draw.surface { id = spec.id, z = spec.z or -1, anchors = spec.anchors or { fill = true }, size = "medium",
      fill_motion = draw.quick(),
      fill = function()
        local p = P()
        local base = p.surface_raised
        return pressed() and base:mix(p.ink, 0.12) or hovered() and base:mix(p.ink, 0.06) or base
      end,
      border = { width = 1, color = function() local p = P() return on() and p.accent_fill or hovered() and p.line_strong or line() end },
      draw.pixel_lit({ anchors = { fill = true } }, "medium", on) }
  end

  --- A button as the skin's Press draws one: tone "primary" is
  --- suggested, "destructive" or "error" destructive; flat too.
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

  --- A tab bar: t.current, spec.items ({ name, icon, icon_build }),
  --- width_of, height (54), pad (0), growing, icons_only,
  --- item_id(i, entry), tab_id. Its slots for a Selection.
  function S.shell_tabs(t, spec)
    local list = type(spec.items) == "function" and spec.items() or (spec.items or {})
    local growing = spec.growing == true
    local pad, high = spec.pad or 0, spec.height or 54
    local function width() local w = get(spec.width_of) or t.width return w > 0 and w or 360 end
    local rise = high > 56 and math.floor((high - 44) / 2) or 3
    local function span() return math.max(1, width() - 2 * pad) end
    local function left_of(i) return math.floor((i - 1) * span() / math.max(1, #list) + 0.5) end
    local function width_of(i) return math.max(1, left_of(i + 1) - left_of(i)) end
    local plate = draw.motion.body { size = "medium", radius = draw.corner("medium").radius, color = function() return P().accent_fill end }
    if spec.tab_id then plate.track.id = spec.tab_id .. "-tab-indicator" end
    local was, last
    morf.effect("pixel.tabs." .. tostring(plate.track), function()
      local i = math.max(1, t.current)
      local box = { (growing and 0 or pad) + left_of(i) + 3, rise, math.max(8, width_of(i) - 6), high - 2 * rise }
      local moved = was ~= nil and was ~= i and last == width()
      require("lib.kit.props").untracked(function() if moved then plate.go(box) else plate.place(box) end end)
      was, last = i, width()
    end, { owner = plate.track })
    return {
      indicator = plate.node,
      background = draw.dots({ anchors = { left = true, right = true, bottom = true } }, line),
      container = function()
        if growing then return ui.Flex { anchors = { fill = true }, direction = "row", padding = 0 } end
        return ui.Item { anchors = { fill = true } }
      end,
      place = function(i)
        if growing then return { width = 10, height = high, layout = { grow = 1 } } end
        return { y = 0, height = high, width = function() return width_of(i) end, x = function() return pad + left_of(i) end }
      end,
      item = function(i, entry, s)
        local name = spec.item_id and spec.item_id(i, entry) or ("tab-" .. i)
        local function ink() local p = P() return s.current() and p.accent_ink or s.hovered() and p.ink or p.ink_dim end
        return ui.Item { anchors = { fill = true },
          (high > 56 and ui.Row or ui.Column) { anchors = { center_in = true }, gap = high > 56 and 8 or 3, align = "center",
            ui.Item { width = 20, height = 20,
              entry.icon_build and entry.icon_build(s.current, name .. "-icon")
                or draw.icon(entry.icon, 18, ink, { id = name .. "-icon", anchors = { center_in = true } }) },
            not spec.icons_only and draw.text { text = tostring(entry.name or ""), font_size = theme.size.small, font_weight = 500,
              color = ink } or ui.Item { width = 0, height = 0 } } }
      end,
    }
  end

  --- A stair of three pixels in color, size px each: the skin's mark.
  function draw.pixel_stair(color, size, props)
    size, props = size or 3, props or {}
    props.width, props.height, props.fill_color = 2 * size, 2 * size, color
    for i, at in ipairs { { 0, 0 }, { 0, 1 }, { 1, 1 } } do
      props[i] = ui.SdfShape { shape = "box", x = at[1] * size, y = at[2] * size, width = size, height = size }
    end
    return fx.field(props)
  end

  --- A set's head mark.
  function S.section_mark()
    return draw.pixel_stair(function() return P().accent_fill end, 3,
      { anchors = { right = true, vertical_center = true, right_margin = 4 } })
  end

  local label = S.label
  function S.label(spec)
    local node = label(spec)
    local heading = false
    for _, class in ipairs(HEADINGS) do if press.has(spec, class) then heading = true break end end
    if heading and (theme.motion.duration_long or 0) > 0 then
      fx.dissolve(node, { turn = fx.WAY.right, cell = 3 }).play(true)
    end
    return node
  end

  local avatar = S.avatar
  function S.avatar(spec, look)
    look = look or {}
    if look.mask then return avatar(spec, look) end
    local own = {}
    for k, v in pairs(look) do own[k] = v end
    local function size() return get(spec.size) or 32 end
    own.mask = ui.Sdf { width = size, height = size, fill_color = "#ffffff",
      fx.box({ anchors = { fill = true } }, "large", function() return size() >= 48 and 8 or 4 end) }
    return avatar(spec, own)
  end

  local row = S.action_row
  function S.action_row(t, spec, ...)
    return require("lib.kit.feedback").badge(t, row(t, spec, ...), draw.motion)
  end

  --- The battery: a one-pixel frame, its corners stepped, round cells the
  --- level uncovers one at a time.
  function S.battery(spec, look)
    local H = spec.size or 16
    local NUB, PAD, CELLS, GAP = 2, 3, 5, 1
    local BODY_W = 2 * H - NUB
    local INNER_W, INNER_H = BODY_W - 2 * PAD, H - 2 * PAD
    local CELL_W = math.max(2, math.floor((INNER_W - (CELLS - 1) * GAP) / CELLS))
    INNER_W = CELLS * CELL_W + (CELLS - 1) * GAP
    BODY_W = INNER_W + 2 * PAD
    local cells = {}
    for i = 1, CELLS do
      cells[i] = ui.SdfShape { shape = "box", x = PAD + (i - 1) * (CELL_W + GAP), y = PAD, width = CELL_W, height = INNER_H }
    end
    local nub = math.floor(H / 4) * 2
    return battery.glyph(spec, theme, draw, look, {
      height = H, body_w = BODY_W, pad = PAD, inner_w = INNER_W, inner_h = INNER_H, least = CELL_W, frame_alpha = 0.8,
      snap = function(w) return math.max(1, math.floor((w + GAP) / (CELL_W + GAP) + 0.5)) * (CELL_W + GAP) - GAP end,
      cells = cells,
      body = {
        draw.box({ width = BODY_W, height = H }, "small", 2),
        ui.SdfShape { shape = "box", x = 1, y = 1, width = BODY_W - 2, height = H - 2, operation = "subtract" },
        ui.SdfShape { shape = "box", x = BODY_W, y = (H - nub) / 2, width = NUB, height = nub },
      },
    })
  end
end
