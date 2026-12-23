-- The pixel skin's levels: a scale fills a dotted trough up to a square
-- handle and throws a few pixels ahead of it; a progress bar's end frays
-- into cells as it goes and its busy run is a cloud of them; a shell slider
-- is the same scale with its icon and reading.
local morf = require("morf")
local ui = require("morf.ui")
local fx = require("skins.pixel.fx")
local press = require("lib.kit.archetypes.press")
local has = press.has

return function(S, theme, draw)
  local parent, plain_bar = S.Range, S.progress_bar
  local P, get = theme.P, draw.get
  local function clamp01(v) v = tonumber(v) or 0 return v < 0 and 0 or (v > 1 and 1 or v) end
  local function num(v, d) v = get(v) return type(v) == "number" and v or d end
  local CELL, AHEAD = 2, 26
  local HANDLE = { 10, 18 }
  local function accent() return P().accent_fill end

  --- A level of cells to to() px of a box w() wide, fraying ahead
  --- px past it.
  local function level(props, w, high, to, ahead, cell)
    ahead = ahead or AHEAD
    props.width, props.height = w, high
    props.fill_color = props.fill_color or accent
    props[#props + 1] = fx.wipe { cell = cell or CELL, turn = 0, fuzz = ahead, width = w, height = high, behavior = props.eased,
      at = function() local at = to() return at <= 0 and 0 or at + ahead * 0.9 end }
    props.eased = nil
    return fx.field(props)
  end
  draw.pixel_level = level

  --- The square handle, its middle at x(), y().
  local function handle(t, x, y, id)
    return draw.surface { id = id, width = HANDLE[1], height = HANDLE[2], size = "small", radius = 2, t = t, focus = true,
      x = function() return math.floor(x() - HANDLE[1] / 2 + 0.5) end,
      y = function() return math.floor(y() - HANDLE[2] / 2 + 0.5) end,
      fill = function() local p = P() return (t.down or t.hovered) and p.accent_fill or p.ink end, fill_motion = draw.quick() }
  end

  -- A trough from x() to x() + w(), its level to to() and its dots
  -- after it.
  local function trough(x, y, w, to, high)
    return draw.dots({ x = x, y = function() return y() - 1 end, width = w }, function() return P().line_strong end),
      level({ x = x, y = function() return y() - high / 2 end }, w, high, to)
  end

  local function scale(t, spec, slots)
    local left, right, K = spec.icon and 28 or 0, spec.digits and 44 or 0, 20
    local x0 = left + K / 2
    local function travel() return math.max(1, num(spec.width, 200) - left - right - K) end
    local function cy() return math.floor(num(spec.height, 32) / 2) end
    local function to() return spec.has_origin ~= false and travel() * clamp01(t.visual_position) or 0 end
    local back, fill = trough(function() return x0 end, cy, travel, to, 6)
    for _, name in ipairs { "background", "fill", "handle" } do
      if slots[name] then ui.destroy(slots[name], true) end
    end
    slots.background = ui.Item { width = function() return num(spec.width, 200) end, height = function() return num(spec.height, 32) end, back }
    slots.fill = fill
    slots.handle = handle(t, function() return x0 + travel() * clamp01(t.visual_position) end, cy, spec.id and spec.id .. "-handle")
    return slots
  end

  function S.Range(t, spec, node, send)
    local slots = parent(t, spec, node, send)
    if spec.widget == "scale" and spec.orientation ~= "vertical" and not has(spec, "osd") then return scale(t, spec, slots) end
    return slots
  end

  --- A range slider: two square handles, the cells between them lit.
  --- Ids <id>-low, <id>-high.
  function S.range_slider(t, spec)
    local W10 = HANDLE[1]
    local function W() return num(spec.width, 240) end
    local function Hh() return num(spec.height, 36) end
    local function travel() return math.max(1, W() - W10) end
    local function low() return W10 / 2 + travel() * clamp01(t.first_visual_position) end
    local function high() return W10 / 2 + travel() * clamp01(t.second_visual_position) end
    local function cy() return math.floor(Hh() / 2) end
    local own = num(spec.handle_size, 0)
    return {
      track = ui.Item { x = (W10 - own) / 2, width = function() return travel() + own end, height = Hh },
      background = ui.Item { anchors = { fill = true },
        draw.dots({ x = W10 / 2, y = function() return cy() - 1 end, width = travel }, function() return P().line_strong end) },
      fill = draw.surface { x = low, y = function() return cy() - 3 end, height = 6, size = "none", fill = accent,
        width = function() return math.max(0, high() - low()) end },
      handle = handle(t, low, cy, spec.id and spec.id .. "-low"),
      second_handle = handle(t, high, cy, spec.id and spec.id .. "-high"),
      ticks = draw.ring(t, 0, "small"),
    }
  end

  --- GtkProgressBar: the level's end frays into cells; pulse sends a
  --- cloud of them across.
  function S.progress_bar(spec)
    if has(spec, "osd") then return plain_bar(spec) end
    local TH = 6
    local node = ui.Item { id = spec.id, x = spec.x, y = spec.y, z = spec.z, anchors = spec.anchors, layout = spec.layout,
      visible = spec.visible, opacity = spec.opacity, width = spec.width or (not spec.anchors and 200 or nil),
      height = spec.height or (spec.text and 28 or TH), accessible_role = "progress", accessible_name = spec.accessible_name }
    local function w() return node.layout_width or 0 end
    local function fraction() return clamp01(get(spec.fraction)) end
    local function busy() return get(spec.pulse) and true or false end
    local lane = ui.Item { anchors = { left = true, right = true, bottom = true }, height = TH }
    ui.reparent(draw.dots({ y = TH / 2 - 1, width = w }, function() return P().line_strong end), lane)
    ui.reparent(level({ id = spec.id and spec.id .. "-fill", visible = function() return not busy() end,
      eased = { at = { duration = theme.duration.normal, easing = fx.OUT } } }, w, TH,
      function() local f = fraction() return f >= 1 and w() + AHEAD or w() * f end), lane)
    ui.reparent(lane, node)
    if spec.pulse ~= nil then
      local run, running
      local function halt() if running then running:stop() running = nil end end
      morf.effect("pixel.pulse." .. tostring(lane), function()
        local W, on = w(), busy()
        if run and run.W ~= W then halt() ui.destroy(run.node, true) run = nil end
        if not on or W <= 0 then halt() if run then run.node.visible = false end return end
        if not run then
          local cloud, tracks = draw.motion.busy_bar(W, TH, accent)
          run = { W = W, node = cloud, tracks = tracks }
          ui.reparent(cloud, lane)
        end
        run.node.visible = true
        if not running and not theme.reduced then running = morf.animation.play { loops = "forever", { parallel = run.tracks } } end
      end, { owner = lane })
    end
    if spec.text then
      ui.reparent(draw.text { anchors = { left = true, top = true }, height = 18, text = spec.text,
        font_size = theme.size.small, color = function() return P().ink_dim end }, node)
    end
    node.accessible = { value = fraction, minimum = 0, maximum = 1 }
    return node
  end

  --- The shell's slider: t a Range's state, spec width, height (38),
  --- icon, label (false: no reading), reading(position) (its text).
  function S.shell_slider(t, spec)
    local tall = get(spec.height) or (spec.bar_height or 38)
    local icon_w, read_w = spec.icon and 32 or 0, spec.label ~= false and (spec.reading and 64 or 44) or 0
    local function W() return math.max(1, get(spec.width) or t.width) end
    local x0, middle = icon_w + HANDLE[1] / 2, math.floor(tall / 2)
    local function cy() return middle end
    local function span() return math.max(12, math.floor(W() - icon_w - read_w - HANDLE[1] - (read_w > 0 and 10 or 0) + 0.5)) end
    local function to() return span() * clamp01(t.visual_position) end
    local back, fill = trough(function() return x0 end, cy, span, to, 8)
    if spec.id then fill.id = spec.id .. "-level" end
    local slots = {
      track = ui.Item { id = spec.id and spec.id .. "-track", x = x0, width = span, height = tall },
      background = ui.Item { anchors = { fill = true }, back }, fill = fill,
      handle = handle(t, function() return x0 + to() end, cy, spec.id and spec.id .. "-handle"),
      second_handle = draw.ring(t, 0, "small"),
    }
    if spec.icon then
      slots.ticks = draw.icon(spec.icon, 18, function() return P().ink end, { id = spec.id and spec.id .. "-icon", x = 0,
        y = middle - 10, width = 20, height = 20 })
    end
    if spec.label ~= false then
      slots.value_label = draw.text { id = spec.id and spec.id .. "-value", x = function() return W() - read_w end,
        y = middle - 9, width = read_w, height = 18, horizontal_alignment = "right", font_size = theme.size.small,
        color = function() return P().ink_dim end, text = function()
          if spec.reading then return spec.reading(clamp01(t.position)) end
          return ("%d%%"):format(math.floor(clamp01(t.position) * 100 + 0.5))
        end }
    end
    return slots
  end
end
