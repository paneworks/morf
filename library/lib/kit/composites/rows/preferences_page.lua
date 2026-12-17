-- AdwPreferencesPage: `groups` (nodes, or group specs) scrolled in a
-- column clamped to 600 px and centred, 12 px in from the sides; `gap`
-- (24) between them and at the top and the foot. Scrolled, a shade lies
-- along its top edge (`variant`, "undershoot_top" by default).
local ui = require("morf.ui")
local scroll = require("lib.kit.archetypes.scroll")

return function(spec)
  spec = spec or {}
  local W, H = spec.width or 400, spec.height or 400
  local inner = math.max(1, math.min(600, W - 24))
  local col = { gap = spec.gap or 24, width = inner, x = (W - inner) / 2, ui.Item { width = 1, height = 0 } }
  for _, group in ipairs(spec.groups or {}) do
    if type(group) == "table" and group.kind == nil and (group.rows or group.title) then
      local s = {}
      for k, v in pairs(group) do s[k] = v end
      s.width = s.width or inner
      group = (require("lib.kit.composites").preferences_group(s))
    end
    col[#col + 1] = group
  end
  col[#col + 1] = ui.Item { width = 1, height = 0 }
  local node, flick = scroll.make("scrolled_window", { id = spec.id, x = spec.x, y = spec.y, width = W, height = H,
    clip = true, focus_policy = "none", variant = spec.variant or "undershoot_top", ui.Column(col) })
  return node, { node = node, flick = flick }
end
