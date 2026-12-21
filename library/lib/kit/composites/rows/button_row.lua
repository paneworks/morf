-- AdwButtonRow: a row that is one centred press, 44 px, its `title` in
-- bold; `start_icon_name` and `end_icon_name` (or `start_icon`,
-- `end_icon`) beside it, `on_activated`. `variant` "suggested" fills it
-- with the accent, "destructive" writes it in the destructive ink.
local ui = require("morf.ui")
local widgets = require("lib.kit.widgets")
local rows = require("lib.kit.composites.rows")
local tokens = require("lib.kit.tokens")
local has = require("lib.kit.archetypes.press").has

local M = {}

function M.make(spec)
  local api = {}
  local given = {}
  for k, v in pairs(spec or {}) do given[k] = v end
  if given.start_icon and given.start_icon_name == nil then given.start_icon_name = given.start_icon end
  if given.end_icon and given.end_icon_name == nil then given.end_icon_name = given.end_icon end
  spec = require("lib.kit.props").settable(given, { "title", "start_icon_name", "end_icon_name" }, api)
  local get = rows.get
  local s = {}
  for k, v in pairs(spec) do s[k] = v end
  s.height = spec.height or 44
  s.icon = nil
  local suggested, destructive = has(spec, "suggested"), has(spec, "destructive")
  s.variant = nil
  local ink = tokens.color(suggested and "accent_fg" or (destructive and "destructive" or "window_fg"))
  -- The icons beside the title, made again when one is set.
  local label = require("lib.kit.props").fill(ui.Row { anchors = { center_in = true }, gap = 6, align = "center" },
    rows.key(spec, "button_row"), function()
      return { get(spec.start_icon_name), get(spec.end_icon_name) }
    end, function(v)
      local start_icon, end_icon = v[1], v[2]
      local out = {}
      if start_icon then out[#out + 1] = widgets.image { icon = start_icon, color = ink } end
      out[#out + 1] = widgets.label { text = function() return tostring(get(spec.title) or "") end, variant = "heading",
        color = ink }
      if end_icon then out[#out + 1] = widgets.image { icon = end_icon, color = ink } end
      return out
    end)
  local extra = { label }
  if suggested then
    table.insert(extra, 1, ui.Rect { anchors = { fill = true }, z = -1, color = tokens.color("accent_bg") })
  end
  local node = rows.frame(s, { no_titles = true, extra = extra,
    on_clicked = function() if spec.on_activated then spec.on_activated() end end })
  api.node = node
  return node, api
end

return M
