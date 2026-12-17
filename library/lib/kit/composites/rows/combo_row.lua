-- AdwComboRow: a row with a drop-down at its end; `items` (or `model`),
-- `selected`, `on_changed(index, item)`, `enable_search` (a search entry
-- over the list, filtering by `search_match_mode`), `expression` (the text an
-- item shows: a function of it, or its field's name; `label(item)` too),
-- `use_subtitle` (the chosen item as the subtitle, the
-- drop-down a chevron alone), `drop_width` (as wide as the longest label
-- unless given, at most 55% of the row), `list_width`, `factory(item, index)`
-- (the chosen item's node on the row), `list_factory(item, index)` (an
-- entry's node in the list), `header_factory(section)` (a heading before
-- each run of items with the same `section`). A press anywhere on the row opens it. The handle adds `drop`, `selected()`, `selected_item()`,
-- `set_selected(index)`, `set_model(list)` and `set_expression(e)` to the frame's.
local ui = require("morf.ui")
local widgets = require("lib.kit.widgets")
local tokens = require("lib.kit.tokens")
local rows = require("lib.kit.composites.rows")

local function label_of(item)
  if type(item) == "table" then return tostring(item.label or item.name or item.text or item.title or "") end
  return item == nil and "" or tostring(item)
end

return function(spec)
  spec = spec or {}
  -- The model (a list, or a binding of one) and the GtkExpression that
  -- names an item: a function of it, or the name of its field.
  local model = spec.model or spec.items or {}
  local expression = spec.expression or spec.label
  -- GtkListItemFactory's three: `factory(item, index)` the chosen item on
  -- the row, `list_factory(item, index)` an entry in the list,
  -- `header_factory(section)` a heading before each `section` of items.
  local factory, list_factory, header_factory = spec.factory, spec.list_factory, spec.header_factory
  local items, labels, entries, to_item, to_entry
  local function rebuild()
    items = (type(model) == "function" and model() or model) or {}
    labels = items
    if expression then
      labels = {}
      for i, item in ipairs(items) do
        if type(expression) == "string" then labels[i] = tostring(type(item) == "table" and item[expression] or item)
        else labels[i] = expression(item) end
      end
    end
    entries, to_item, to_entry = labels, {}, {}
    for i = 1, #items do to_item[i], to_entry[i] = i, i end
    if header_factory then
      entries, to_item, to_entry = {}, {}, {}
      local last
      for i, item in ipairs(items) do
        local section = type(item) == "table" and item.section or nil
        if section ~= nil and section ~= last then entries[#entries + 1] = { header = section, label = "" } end
        last = section
        entries[#entries + 1] = labels[i]
        to_item[#entries], to_entry[i] = i, #entries
      end
    end
  end
  rebuild()
  local changes = morf.signal(rows.key(spec, "combo.model"), 0)
  local count = 0
  local function changed() rebuild() count = count + 1 changes:set(count) end
  local W = spec.width or 360
  local longest = 0
  for _, l in ipairs(labels) do longest = math.max(longest, utf8.len(label_of(l)) or #label_of(l)) end
  local DW = spec.drop_width or ((spec.use_subtitle or factory) and 44
    or math.max(80, math.min(math.floor(W * 0.55), math.ceil(longest * 7.4) + 46)))
  local LW = spec.list_width or ((spec.use_subtitle or spec.enable_search or spec.search or factory) and 220 or nil)
  local delegate
  if list_factory or header_factory then
    delegate = function(index, value, s)
      local IW = (LW or DW) - 8
      if type(value) == "table" and value.header ~= nil then
        return ui.Item { width = IW, height = 36, accessible_hidden = true,
          header_factory(value.header) or widgets.label { text = tostring(value.header), variant = "heading", x = 10,
            anchors = { vertical_center = true } } }
      end
      local i = to_item[index] or index
      local wash = ui.Rect { anchors = { fill = true }, radius = 6, color = function()
        return tokens.color("window_fg", (s.current() or s.hovered()) and 0.08 or 0)() end }
      local body = list_factory and list_factory(items[i], i)
        or widgets.label { text = label_of(labels[i]), x = 10, anchors = { vertical_center = true } }
      return ui.Item { width = IW, height = 36, wash, body }
    end
  end
  local selected = spec.selected
  if type(selected) == "function" then
    local given = selected
    selected = function() return to_entry[tonumber(given()) or 0] or 0 end
  elseif selected then selected = to_entry[selected] or selected end
  local drop_node, drop = require("lib.kit.composites").drop_down {
    id = spec.id and (spec.id .. "-drop") or nil, width = DW, height = 34, variant = "flat",
    items = function() changes:get() return entries end, selected = selected,
    search = spec.enable_search or spec.search, delegate = delegate,
    search_match_mode = spec.search_match_mode, search_in_popup = true,
    label_visible = not spec.use_subtitle and not factory, label_align = "end",
    passive = true,
    list_width = LW, placement = "bottom-end",
    on_changed = function(index)
      local i = to_item[index]
      if not i then return end
      if spec.on_changed then spec.on_changed(i, items[i]) end
    end,
    accessible_name = spec.title, item_id = spec.item_id, placeholder = spec.placeholder,
  }
  local s = {}
  for k, v in pairs(spec) do s[k] = v end
  local function chosen() return to_item[drop.selected()] or 0 end
  if spec.use_subtitle then
    s.subtitle = function() return label_of(labels[chosen()]) end
  end
  local suffix = drop_node
  local face
  if factory then
    face = ui.Row { gap = 6, align = "center" }
    suffix = ui.Row { gap = 0, align = "center", face, drop_node }
  end
  local node, frame = rows.frame(s, { suffix = suffix, on_clicked = function() drop.open() end })
  -- A model given as a binding: the list follows it.
  if type(model) == "function" then
    morf.effect(rows.key(spec, "combo.follow"), function() model() changed() end, { owner = node })
  end
  if factory then
    local shown
    morf.effect(rows.key(spec, "face"), function()
      changes:get()
      local i = chosen()
      if shown then ui.destroy(shown, true) shown = nil end
      shown = items[i] ~= nil and factory(items[i], i) or nil
      if shown then ui.reparent(shown, face) end
    end, { owner = node })
  end
  frame.drop = drop
  frame.selected = chosen
  frame.selected_item = function() return items[chosen()] end
  frame.set_selected = function(i) drop.set(to_entry[i] or i) end
  frame.get_selected, frame.get_selected_item = frame.selected, frame.selected_item
  frame.get_factory, frame.get_list_factory, frame.get_header_factory = function() return factory end,
    function() return list_factory end, function() return header_factory end
  function frame.get_model() return items end
  function frame.set_model(m) model = m changed() end
  function frame.get_expression() return expression end
  function frame.set_expression(e) expression = e changed() end
  function frame.get_use_subtitle() return spec.use_subtitle == true end
  function frame.get_enable_search() return (spec.enable_search or spec.search) == true end
  return node, frame
end
