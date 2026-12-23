-- The pixel skin's presses over the base's: every control lights up in
-- cells round the pointer and wears a pixel at each corner
-- (draw.motion.feedback); a switch is a stepped trough that fills with
-- pixels behind a square knob; a check is a stepped square the accent
-- fills cell by cell from its middle, its tick in pixels.
local morf = require("morf")
local ui = require("morf.ui")
local fx = require("skins.pixel.fx")
local has = require("lib.kit.archetypes.press").has

return function(S, theme, draw)
  local parent = S.Press
  local P = theme.P
  local function eased() return { duration = theme.duration.normal, easing = fx.OUT } end

  -- The ink a control lights up in.
  local function ink_of(spec)
    return function()
      local p = P()
      if has(spec, "suggested") or has(spec, "opaque") then return p.accent_fg or p.accent_ink end
      if has(spec, "destructive") then return p.bad end
      return p.accent_fill
    end
  end

  -- The fill of a mark while on(): cells that swell across it on a front.
  local function flood(on, w, h, turn, cell)
    local far = fx.across(turn, w, h, cell * 4)
    return fx.wipe { cell = cell, turn = turn, fuzz = cell * 4, operation = "intersect", width = w, height = h,
      at = function() return on() and far or 0 end, behavior = { at = eased() } }
  end

  --- GtkSwitch: the trough fills with pixels from its start as the square
  --- knob crosses it.
  local function switch(t, _, node)
    local TW, TH, K = 44, 24, 16
    local function oy() return math.floor(((t.height and t.height > 0 and t.height or 32) - TH) / 2) end
    local function ox() return math.floor(((t.width and t.width > 0 and t.width or 52) - TW) / 2) end
    local function on() return t.checked == true end
    local function right() return on() ~= (t.mirrored == true) end
    local trough = draw.surface { x = ox, y = oy, width = TW, height = TH, size = "small", t = t, control = node, focus = true,
      fill = function() local p = P() return t.hovered and p.track:mix(p.ink, 0.08) or p.track end,
      fill_motion = draw.quick(),
      border = { width = 1, color = function() local p = P() return (on() or t.hovered) and p.accent_fill or p.line_strong end } }
    local level = fx.field { x = ox, y = oy, width = TW, height = TH, fill_color = function() return P().accent_fill end,
      fx.box({ width = TW, height = TH }, "small"), flood(on, TW, TH, 0, 3) }
    local knob = draw.surface { width = K, height = K, size = "small", radius = 2, y = function() return oy() + (TH - K) / 2 end,
      x = function() return ox() + (right() and TW - K - 4 or 4) end, behavior = { x = eased() },
      fill = function() local p = P() return on() and p.accent_ink or p.ink_dim end, fill_motion = draw.quick() }
    return { background = ui.Item { anchors = { fill = true }, trough, level }, indicator = knob,
      badge = function() return draw.motion.feedback(t, { ink = ink_of {} }) end }
  end

  -- A tick, a dash and a block as rows of pixels on an 8 x 8 grid.
  local MARK = {
    tick = { { 6, 1 }, { 5, 2 }, { 6, 2 }, { 0, 3 }, { 4, 3 }, { 5, 3 }, { 0, 4 }, { 1, 4 }, { 3, 4 }, { 4, 4 }, { 1, 5 },
      { 2, 5 }, { 3, 5 }, { 2, 6 } },
    dash = { { 1, 3 }, { 2, 3 }, { 3, 3 }, { 4, 3 }, { 5, 3 }, { 1, 4 }, { 2, 4 }, { 3, 4 }, { 4, 4 }, { 5, 4 } },
    block = { { 2, 2 }, { 3, 2 }, { 4, 2 }, { 2, 3 }, { 3, 3 }, { 4, 3 }, { 2, 4 }, { 3, 4 }, { 4, 4 } },
  }
  -- The pixels of MARK[name], each lit a moment after the one before.
  local function mark(name, on)
    local field = { x = 4, y = 4, width = 14, height = 14, fill_color = function() return P().accent_ink end }
    for i, at in ipairs(MARK[name]) do
      field[i] = ui.SdfShape { shape = "box", x = at[1] * 2 - 2, y = at[2] * 2 - 2, width = 2, height = 2,
        opacity = function() return on() and 1 or 0 end,
        behavior = { opacity = { duration = theme.reduced and 0 or 40, delay = theme.reduced and 0 or 60 + i * 12 } } }
    end
    return fx.field(field)
  end

  --- GtkCheckButton, and in a group a radio, whose mark is a block.
  local function check_button(t, spec, node)
    local radio, SIZE = spec.group ~= nil, 18
    local function on() return t.checked or (not radio and t.partial) end
    local far = fx.around(9, 9, SIZE, SIZE, 2)
    local box = ui.Item { x = 3, width = SIZE, height = SIZE,
      y = function() return math.floor((((t.height and t.height > 0) and t.height or 24) - SIZE) / 2) end,
      draw.surface { anchors = { fill = true }, size = radio and "medium" or "small", t = t, control = node, focus = true,
        fill = function() local p = P() return t.hovered and p.hover or p.ink:alpha(0) end, fill_motion = draw.quick(),
        border = { width = 1, color = function() local p = P() return (on() or t.hovered) and p.accent_fill or p.line_strong end } },
      fx.field { anchors = { fill = true }, fill_color = function() return P().accent_fill end,
        fx.box({ anchors = { fill = true } }, radio and "medium" or "small"),
        fx.burst { cell = 2, operation = "intersect", width = SIZE, height = SIZE, ox = 9, oy = 9,
          at = function() return on() and far or 0 end, behavior = { at = eased() } } } }
    if radio then ui.reparent(mark("block", on), box)
    else
      ui.reparent(mark("tick", function() return on() and not t.partial end), box)
      ui.reparent(mark("dash", function() return t.partial == true end), box)
    end
    local slots = { background = box }
    if spec.label then
      slots.content = ui.Row { gap = 6, align = "center", ui.Item { width = 24, height = 24 },
        draw.text { text = spec.label, elide = "right" } }
    end
    return slots
  end

  local DRAW = { switch = switch, check_button = check_button }
  local BUTTON = { button = true, toggle_button = true }

  function S.Press(t, spec, node)
    local own = DRAW[spec.widget]
    if own then return own(t, spec, node) end
    local slots = parent(t, spec, node)
    if (spec.widget == nil or BUTTON[spec.widget]) and slots.badge == nil then
      slots.badge = function() return draw.motion.feedback(t, { ink = ink_of(spec) }) end
      return slots
    end
    return require("lib.kit.feedback").badge(t, slots, draw.motion)
  end
end
