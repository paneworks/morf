-- AdwComboRow: a row with a drop-down at its end; `items` (or `model`),
-- `selected`, `on_selected_changed(index, item)`, `enable_search` (a search entry
-- over the list, filtering by `search_match_mode`), `expression` (the text an
-- item shows: a function of it, or its field's name; `label(item)` too),
-- `use_subtitle` (the chosen item as the subtitle, the
-- drop-down a chevron alone), `drop_width` (as wide as the longest label
-- unless given, at most 55% of the row), `list_width`, `factory(item, index)`
-- (the chosen item's node on the row), `list_factory(item, index)` (an
-- entry's node in the list), `header_factory(section)` (a heading before
-- each run of items with the same `section`). A press anywhere on the row opens it. The handle adds `drop`, `get_selected()`, `get_selected_item()`,
-- `set_selected(index)`, `set_model(list)` and `set_expression(e)` to the frame's.
local ui = require("morf.ui")
local widgets = require("lib.kit.widgets")
local tokens = require("lib.kit.tokens")
local rows = require("lib.kit.composites.rows")
local props = require("lib.kit.props")

local function label_of(item)
  if type(item) == "table" then return tostring(item.label or item.name or item.text or item.title or "") end
  return item == nil and "" or tostring(item)
end

local M = {}

function M.make(spec)
  spec = spec or {}
  local selected_changed = props.handler(spec, "on_selected_changed", "on_changed")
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
  local W_dyn = type(W) == "function"
  local function Wn() return rows.get(W) or 360 end
  -- What the drop-down is made from: set again, it is made again, the
  -- choice kept.
  local opt = { use_subtitle = spec.use_subtitle == true, search = (spec.enable_search or spec.search) == true,
    match = spec.search_match_mode }
  local made, settings = 0, morf.signal(rows.key(spec, "combo.settings"), 0)
  local drop, drop_node, face
  local function chosen() settings:get() if not drop then return 0 end return to_item[drop.get_selected()] or 0 end
  local suffix = ui.Row { gap = 0, align = "center" }
  local function make_drop(selected)
    local longest = 0
    for _, l in ipairs(labels) do longest = math.max(longest, utf8.len(label_of(l)) or #label_of(l)) end
    local est = math.ceil(longest * 9.0) + 48
    local DW = spec.drop_width or (opt.use_subtitle and 44
      or (factory and 30 or (W_dyn
        and function() return math.max(96, math.min(math.floor(Wn() * 0.58), est)) end
        or math.max(96, math.min(math.floor(W * 0.58), est)))))
    local dw_num = type(DW) == "function" and DW() or DW
    local LW = spec.list_width or ((opt.use_subtitle or opt.search or factory) and math.max(220, math.min(280, est + 16))
      or math.max(dw_num, math.min(280, est + 16)))
    local delegate
    if list_factory or factory or header_factory then
      local lf, hf = list_factory or factory, header_factory
      delegate = function(index, value, s)
        local IW = (LW or DW) - 12
        if type(value) == "table" and value.header ~= nil then
          local head = ui.Item { width = IW, height = 30, accessible_hidden = true,
            hf and hf(value.header) or widgets.label { text = tostring(value.header), variant = "heading", x = 10,
              anchors = { vertical_center = true } } }
          if index > 1 then
            ui.reparent(ui.Rect { anchors = { left = true, right = true, top = true, left_margin = 8, right_margin = 8 },
              height = 1, color = tokens.color("border") }, head)
          end
          return head
        end
        local i = to_item[index] or index
        local wash = ui.Rect { anchors = { fill = true },
          radius = function() return math.min(10, tokens.shape("button_radius") or 0) end,
          color = function()
            return tokens.color("window_fg", (s.current() or s.hovered()) and 0.08 or 0)()
          end }
        local body
        if lf then
          local made_item = lf(items[i], i)
          body = ui.Item { x = 10, width = math.max(1, IW - 42), height = 36, clip = true,
            ui.Row { anchors = { vertical_center = true }, align = "center", made_item } }
        else
          body = widgets.label { text = label_of(labels[i]), x = 10, width = math.max(1, IW - 42), elide = "right",
            anchors = { vertical_center = true } }
        end
        local check = widgets.image { icon = "check", pixel_size = 16, color = tokens.color("window_fg"),
          anchors = { right = true, right_margin = 10, vertical_center = true },
          visible = function() return chosen() == i end }
        return ui.Item { width = IW, height = 36, wash, body, check }
      end
    end
    return require("lib.kit.composites").drop_down {
      id = spec.id and (spec.id .. "-drop") or nil, width = DW, height = tokens.space("control_height") or 34, variant = "flat",
      items = function() changes:get() return entries end, selected = selected,
      search = opt.search, delegate = delegate,
      search_match_mode = opt.match, search_in_popup = true,
      label_visible = not opt.use_subtitle and not factory, label_align = "end",
      passive = true,
      list_width = LW, placement = "bottom-end",
      on_selected_changed = function(index)
        local i = to_item[index]
        if not i then return end
        if selected_changed then selected_changed(i, items[i]) end
      end,
      accessible_name = spec.title, item_id = spec.item_id, placeholder = spec.placeholder,
    }
  end
  local function remake()
    local selected
    if drop then
      local i = chosen()
      selected = i > 0 and to_entry[i] or 0
    else
      selected = spec.selected
      if type(selected) == "function" then
        local given = selected
        selected = function() return to_entry[tonumber(given()) or 0] or 0 end
      elseif selected then selected = to_entry[selected] or selected end
    end
    if face then ui.destroy(face, true) face = nil end
    if drop_node then ui.destroy(drop_node, true) end
    if factory then
      face = ui.Row { gap = 6, align = "center" }
      ui.reparent(face, suffix)
      local shown
      morf.effect(rows.key(spec, "face"), function()
        changes:get()
        local i = chosen()
        require("lib.kit.props").untracked(function()
          if shown then ui.destroy(shown, true) shown = nil end
          shown = items[i] ~= nil and factory(items[i], i) or nil
          if shown then ui.reparent(shown, face) end
        end)
      end, { owner = face })
    end
    drop_node, drop = make_drop(selected)
    ui.reparent(drop_node, suffix)
    made = made + 1
    settings:set(made)
  end
  remake()
  local s = {}
  for k, v in pairs(spec) do s[k] = v end
  local given_subtitle = spec.subtitle
  s.subtitle = function()
    settings:get()
    if opt.use_subtitle then return label_of(labels[chosen()]) end
    if type(given_subtitle) == "function" then return given_subtitle() end
    return given_subtitle
  end
  local node, frame = rows.frame(s, { suffix = suffix, on_clicked = function() if drop then drop.open() end end })
  -- A model given as a binding: the list follows it.
  if type(model) == "function" then
    morf.effect(rows.key(spec, "combo.follow"), function() model() changed() end, { owner = node })
  end
  frame.drop = drop
  frame.get_selected = chosen
  frame.get_selected_item = function() return items[chosen()] end
  frame.set_selected = function(i) drop.set_selected(to_entry[i] or i) end
  frame.get_factory, frame.get_list_factory, frame.get_header_factory = function() return factory end,
    function() return list_factory end, function() return header_factory end
  local function again(f) return function(v) f(v) remake() frame.drop = drop end end
  frame.set_factory = again(function(f) factory = f end)
  frame.set_list_factory = again(function(f) list_factory = f end)
  frame.set_header_factory = again(function(f) header_factory = f changed() end)
  frame.set_use_subtitle = again(function(on) opt.use_subtitle = on == true end)
  frame.set_enable_search = again(function(on) opt.search = on == true end)
  frame.set_search_match_mode = again(function(m) opt.match = m end)
  function frame.get_use_subtitle() return opt.use_subtitle end
  function frame.get_enable_search() return opt.search end
  function frame.get_search_match_mode() return opt.match or "prefix" end
  function frame.get_model() return items end
  function frame.set_model(m) model = m changed() end
  function frame.get_expression() return expression end
  function frame.set_expression(e) expression = e changed() end
  return node, frame
end

return M
