-- The probe's verbs: `travel` jumps halfway, then the rest; `press`
-- flashes the pressed tone and lets it go.
local morf = require("morf")
local ui = require("morf.ui")

local M = {}

function M.travel(_, node, a, b, duration)
  local wait = math.max(1, (duration or 240) / 3)
  node.x, node.y, node.width, node.height = a[1], a[2], a[3], a[4]
  local tracks = {}
  for k, property in ipairs { "x", "y", "width", "height" } do
    tracks[k] = { sequence = {
      { pause = wait }, { node = node, property = property, to = (a[k] + b[k]) / 2, duration = 1 },
      { pause = wait }, { node = node, property = property, to = b[k], duration = 1 },
    } }
  end
  return morf.animation.play { { parallel = tracks } }
end

function M.press(_, t, radius, down)
  local flash = ui.Rect { id = "probe-flash", anchors = { fill = true }, radius = radius, color = down, opacity = 0 }
  local was = false
  morf.effect("probe.flash." .. tostring(flash), function()
    local on = t.down == true
    if on and not was then
      flash.opacity = 1
      morf.animation.play { { node = flash, property = "opacity", to = 0, duration = 180, delay = 60 } }
    end
    was = on
  end, { owner = flash })
  return flash
end

return M
