-- Clickable path / breadcrumb navigation bar with chevron separators.
local ui = require("morf.ui")
local widgets = require("lib.kit.widgets")
local tokens = require("lib.kit.tokens")

local props = require("lib.kit.props")
local read = props.read

local M = {}

function M.make(spec)
  spec = spec or {}
  local activated = props.handler(spec, "on_activated", "on_selected")
  local holder = ui.Item { id = spec.id, x = spec.x, y = spec.y, anchors = spec.anchors,
    height = spec.height or 36, accessible_role = "navigation", accessible_name = spec.accessible_name or "Path" }
  local row

  local function rebuild()
    if row then ui.destroy(row, true) row = nil end
    local items = read(spec.items) or {}
    local parts = { gap = 2, align = "center", anchors = { vertical_center = true } }
    for i, entry in ipairs(items) do
      local is_last = i == #items
      local label = type(entry) == "table" and (entry.label or entry.title or entry.name) or tostring(entry)
      local icon = type(entry) == "table" and entry.icon or nil
      if i > 1 then
        parts[#parts + 1] = widgets.image { icon = "chevron_right", pixel_size = 16,
          color = tokens.color("window_fg", 0.45) }
      end
      if is_last then
        local content = ui.Row { anchors = { center_in = true }, gap = 6, align = "center",
          icon and widgets.image { icon = icon, pixel_size = 15, color = tokens.color("window_fg") } or nil,
          widgets.label { text = label, variant = "heading" } }
        parts[#parts + 1] = ui.Rect { height = 30,
          radius = function() return tokens.shape("button_radius") or 9 end,
          color = tokens.color("window_fg", 0.08),
          width = function() return math.max(44, (content.layout_width or 0) + 24) end,
          content }
      else
        local bspec = { id = spec.id and (spec.id .. "-crumb-" .. i) or nil, variant = "flat", height = 30,
          on_clicked = function() if activated then activated(i, entry) end end }
        if icon then
          bspec.child = widgets.button_content { icon_name = icon, label = label }
        else
          bspec.label = label
        end
        parts[#parts + 1] = widgets.button(bspec)
      end
    end
    row = ui.Row(parts)
    ui.reparent(row, holder)
    holder.width = spec.width or function() return row and row.layout_width or 0 end
  end

  morf.effect("kit.breadcrumb." .. tostring(holder), rebuild, { owner = holder })
  return holder
end

return M
