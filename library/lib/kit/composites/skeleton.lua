-- Animated loading placeholder skeleton (rect, circle, text, or card preset).
local morf = require("morf")
local ui = require("morf.ui")
local tokens = require("lib.kit.tokens")
local style = require("lib.kit.style")
local appearance = require("lib.kit.appearance")

local function get(v) if type(v) == "function" then return v() end return v end

return function(spec)
  spec = spec or {}
  local kind = spec.kind or "rect"

  local function fill_color()
    local fg = tokens.color("window_fg")()
    return fg:alpha(style.dark() and 0.12 or 0.10)
  end

  local function bar(w, h, rad)
    return ui.Rect {
      width = w, height = h,
      radius = rad or function() return math.min(tokens.shape("button_radius") or 6, h / 2) end,
      color = fill_color,
    }
  end

  local root, pulse_target
  if kind == "circle" then
    local sz = spec.size or spec.width or 40
    root = ui.Rect { id = spec.id, x = spec.x, y = spec.y, anchors = spec.anchors,
      width = sz, height = sz,
      radius = function()
        local br = tokens.shape("button_radius") or 9
        return br <= 2 and br or (sz / 2)
      end,
      color = fill_color }
    pulse_target = root
  elseif kind == "text" then
    local W = spec.width or 240
    local lines = spec.lines or 3
    local col = { id = spec.id, x = spec.x, y = spec.y, anchors = spec.anchors, gap = 8, width = W }
    for i = 1, lines do
      local frac = i == lines and 0.62 or (i == 1 and 0.94 or 1)
      col[#col + 1] = bar(function() return math.max(24, math.floor(get(W) * frac)) end, 12)
    end
    root = ui.Column(col)
    pulse_target = root
  elseif kind == "card" then
    local W = spec.width or 280
    local inner = function() return math.max(80, get(W) - 28) end
    local body = ui.Item { anchors = { fill = true },
      ui.Row { x = 14, y = 14, gap = 12, align = "center",
        ui.Rect { width = 40, height = 40, radius = function()
          local br = tokens.shape("button_radius") or 9
          return br <= 2 and br or 20
        end, color = fill_color },
        ui.Column { gap = 6,
          bar(function() return math.max(40, inner() - 72) end, 13),
          bar(function() return math.max(30, math.floor((inner() - 72) * 0.65)) end, 10) } },
      ui.Column { x = 14, y = 68, gap = 8, width = inner,
        bar(inner, 11),
        bar(function() return math.floor(inner() * 0.72) end, 11) } }
    root = ui.Rect { id = spec.id, x = spec.x, y = spec.y, anchors = spec.anchors,
      width = W, height = spec.height or 120,
      radius = function() return tokens.shape("card_radius") or 12 end,
      color = tokens.color("card_bg"), border_width = 1, border_color = tokens.color("border"),
      body }
    pulse_target = body
  else
    root = ui.Rect { id = spec.id, x = spec.x, y = spec.y, anchors = spec.anchors,
      width = spec.width or 180, height = spec.height or 20,
      radius = spec.radius or function() return math.min(tokens.shape("button_radius") or 6, 8) end,
      color = fill_color }
    pulse_target = root
  end

  if spec.animated ~= false then
    local running
    local tracks = { { node = pulse_target, property = "opacity", duration = 1500, keyframes = {
      { at = 0, value = 1 },
      { at = 0.5, value = 0.45, easing = "in_out_sine" },
      { at = 1, value = 1, easing = "in_out_sine" },
    } } }
    morf.effect("kit.skeleton.pulse." .. tostring(root), function()
      local on = not appearance.reduced()
      if on and not running then
        running = morf.animation.play { loops = "forever", { parallel = tracks } }
      elseif not on and running then
        running:stop() running = nil pulse_target.opacity = 1
      end
    end, { owner = root })
  end

  return root
end
