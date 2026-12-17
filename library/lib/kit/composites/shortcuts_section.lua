-- AdwShortcutsSection: a titled group of shortcuts, each an
-- AdwShortcutsItem (lib.kit.composites.shortcuts_item), one under another.
--
--     local node = composites.shortcuts_section {
--       title = "General", width = 360,
--       items = { { title = "Save", accelerator = "Ctrl+S" }, { title = "Quit", accelerator = "Ctrl+Q" } },
--     }
--
-- An entry of `items` is an item's spec or a node made already. The same
-- sections, as `sections`, fill a shortcuts dialog. The handle: `add(item)`,
-- `get_n_items()`, `get_item(i)`.
local ui = require("morf.ui")
local widgets = require("lib.kit.widgets")

local function make(spec)
  spec = spec or {}
  local W = spec.width or 360
  local item = require("lib.kit.composites.shortcuts_item").make
  local column = ui.Column { id = spec.id, x = spec.x, y = spec.y, anchors = spec.anchors, width = W, gap = 0,
    accessible_role = "group", accessible_name = spec.title }
  local title = spec.title
  local title_rev, titles = morf.signal("kit.shortcuts_section.title." .. tostring(column), 0), 0
  local function shown() title_rev:get() return title end
  local heading = widgets.label { text = function() return tostring(shown() or "") end, variant = "heading", width = W,
    height = 32, vertical_alignment = "center", accessible_role = "heading",
    visible = function() local s = shown() return s ~= nil and s ~= "" end }
  ui.reparent(heading, column)
  local made, specs = {}, {}
  local handle = { node = column, items = made, item_type = "AdwShortcutsItem" }
  function handle.get_item_type() return handle.item_type end
  function handle.get_title() return title end
  function handle.set_title(s)
    title = s
    titles = titles + 1
    title_rev:set(titles)
  end
  --- adw_shortcuts_section_add: an item's spec or node at the end.
  function handle.add(entry)
    local node = entry
    if type(entry) == "table" then
      local s = {}
      for k, v in pairs(entry) do s[k] = v end
      s.width = s.width or W
      node = item(s)
    end
    made[#made + 1] = node
    specs[#specs + 1] = entry
    ui.reparent(node, column)
    return node
  end
  for _, entry in ipairs(spec.items or {}) do handle.add(entry) end
  --- GListModel's: how many items, and the nth.
  function handle.get_n_items() return #made end
  function handle.get_item(i) return specs[i], made[i] end
  return column, handle
end

return { make = make }
