-- AdwButtonRow: a row that is one centred press, 44 px, its `title` in
-- bold; `start_icon_name` and `end_icon_name` (or `start_icon`,
-- `end_icon`) beside it, `on_activated`. `variant` "suggested" fills it
-- with the accent, "destructive" writes it in the destructive ink.
local ui = require("morf.ui")
local widgets = require("lib.kit.widgets")
local rows = require("lib.kit.composites.rows")
local tokens = require("lib.kit.tokens")
local has = require("lib.kit.archetypes.press").has

return function(spec)
  spec = spec or {}
  local s = {}
  for k, v in pairs(spec) do s[k] = v end
  s.height = spec.height or 44
  local start_icon, end_icon = spec.start_icon_name or spec.start_icon, spec.end_icon_name or spec.end_icon
  s.icon = nil
  local suggested, destructive = has(spec, "suggested"), has(spec, "destructive")
  s.variant = nil
  local ink = tokens.color(suggested and "accent_fg" or (destructive and "destructive" or "window_fg"))
  local label = ui.Row { anchors = { center_in = true }, gap = 6, align = "center",
    start_icon and widgets.image { icon = start_icon, color = ink } or nil,
    widgets.label { text = spec.title or "", variant = "heading", color = ink },
    end_icon and widgets.image { icon = end_icon, color = ink } or nil }
  local extra = { label }
  if suggested then
    table.insert(extra, 1, ui.Rect { anchors = { fill = true }, z = -1, color = tokens.color("accent_bg") })
  end
  local node = rows.frame(s, { no_titles = true, extra = extra,
    on_clicked = function() if spec.on_activated then spec.on_activated() end end })
  return node, { node = node }
end
