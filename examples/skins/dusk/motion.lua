-- Dusk's press: the tone its parent pours, under a shade falling from
-- the top edge while the press is held, so the plate sinks; it lifts as
-- the press is let go.
local morf = require("morf")
local ui = require("morf.ui")

local M = {}

function M.press(base, t, radius, down, up)
  local shade = morf.color("#000000")
  local sink = ui.Rect { id = "dusk-sink", anchors = { fill = true }, radius = radius,
    gradient = { angle = 180, stops = { shade:alpha(0.3), shade:alpha(0) } },
    opacity = function() return t.down and 1 or 0 end,
    behavior = { opacity = { duration = 140, easing = "out_cubic" } } }
  return ui.Item { anchors = { fill = true }, base(t, radius, down, up), sink }
end

return M
