-- The least width a text field takes: its insets round its placeholder (or
-- its title), the words counted up to 160 px; measured under `ground`, a
-- slot, so a new look measures again. `room(draw, spec, node, ground, l, _,
-- r)` with the field's insets; gives `ground` back.
local morf = require("morf")
local ui = require("morf.ui")

local given_layout = setmetatable({}, { __mode = "k" })

return function(draw, spec, node, ground, l, _, r)
  local input = spec.input
  if not (node and input and ground) then return ground end
  local words = input.placeholder
  if words == nil or words == "" then words = spec.label end
  if words == nil or words == "" then return ground end
  local probe = draw.text { text = words, font_size = input.font_size, font_family = input.font_family,
    visible = false, accessible_hidden = true }
  ui.reparent(probe, ground)
  if given_layout[node] == nil then given_layout[node] = type(node.layout) == "table" and node.layout or {} end
  local given = given_layout[node]
  morf.effect("kit.default.text_field.room." .. tostring(probe), function()
    local layout = {}
    for k, v in pairs(given) do layout[k] = v end
    local words_w = math.min(160, math.ceil(probe.layout_width or 0))
    layout.minimum_width = math.max(given.minimum_width or 0, l + r + words_w + 6)
    node.layout = layout
  end, { owner = probe })
  return ground
end
