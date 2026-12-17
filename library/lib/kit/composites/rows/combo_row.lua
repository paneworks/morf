-- AdwComboRow: a row with a drop-down at its end; `items` (or `model`),
-- `selected`, `on_changed(index, item)`, `enable_search` (a search entry
-- over the list, filtering by `search_match_mode`), `label(item)` (the text an item shows, in place of a GTK
-- expression), `use_subtitle` (the chosen item as the subtitle, the
-- drop-down a chevron alone), `drop_width` (as wide as the longest label
-- unless given, at most 55% of the row), `list_width`. A press anywhere on the row opens it. The handle adds `drop`, `selected()`, `selected_item()`
-- and `set_selected(index)` to the frame's.
local rows = require("lib.kit.composites.rows")

local function label_of(item)
  if type(item) == "table" then return tostring(item.label or item.name or item.text or item.title or "") end
  return item == nil and "" or tostring(item)
end

return function(spec)
  spec = spec or {}
  local items = spec.items or spec.model or {}
  local labels = items
  if spec.label then
    labels = {}
    for i, item in ipairs(items) do labels[i] = spec.label(item) end
  end
  local W = spec.width or 360
  local longest = 0
  for _, l in ipairs(labels) do longest = math.max(longest, utf8.len(label_of(l)) or #label_of(l)) end
  local DW = spec.drop_width or (spec.use_subtitle and 44
    or math.max(80, math.min(math.floor(W * 0.55), math.ceil(longest * 7.4) + 46)))
  local drop_node, drop = require("lib.kit.composites").drop_down {
    id = spec.id and (spec.id .. "-drop") or nil, width = DW, height = 34, variant = "flat",
    items = labels, selected = spec.selected, search = spec.enable_search or spec.search,
    search_match_mode = spec.search_match_mode, search_in_popup = true,
    label_visible = not spec.use_subtitle, label_align = "end",
    passive = true,
    list_width = spec.list_width or ((spec.use_subtitle or spec.enable_search or spec.search) and 220 or nil), placement = "bottom-end",
    on_changed = function(index) if spec.on_changed then spec.on_changed(index, items[index]) end end,
    accessible_name = spec.title, item_id = spec.item_id, placeholder = spec.placeholder,
  }
  local s = {}
  for k, v in pairs(spec) do s[k] = v end
  if spec.use_subtitle then
    s.subtitle = function() return label_of(labels[drop.selected()]) end
  end
  local node, frame = rows.frame(s, { suffix = drop_node, on_clicked = function() drop.open() end })
  frame.drop = drop
  frame.selected = function() return drop.selected() end
  frame.selected_item = function() return items[drop.selected()] end
  frame.set_selected = function(i) drop.set(i) end
  return node, frame
end
