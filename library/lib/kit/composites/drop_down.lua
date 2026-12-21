-- GtkDropDown: a button showing the selected item that opens a list of
-- them (Press + Popup + Selection); with `search = true` it is a search
-- entry that filters the list as it is typed into (TextField + Popup +
-- Collection).
--
--     local node, drop = composites.drop_down {
--       id = "size", width = 220, items = { "Small", "Medium", "Large" },
--       selected = 2,                     -- or a binding (then follow it in on_selected_changed)
--       on_selected_changed = function(index, item) end,
--       variant = "flat",                 -- a button's: flat for a row's end
--       placeholder = "Choose…", search = false,
--       search_match_mode = nil,          -- "exact", "prefix", "substring"; fuzzy unless given
--       search_in_popup = false,          -- GtkDropDown's: the button as usual, the entry over the list
--     }
--     drop.open() drop.close() drop.get_selected() drop.set_selected(3)
--
-- Items are strings or tables (`label`, `icon`, ...). The button opens on a
-- press, Space, Return and Alt+Down; the list's arrows move, Return or a
-- click picks, Escape closes, and focus goes back to the button. Other
-- fields: `x`, `y`, `height` (34), `icon` (leading), `item_height` (36),
-- `visible_items` (8), `list_width`, `placement` ("bottom"; the list
-- hangs from a beak, `has_arrow = false` leaves it out),
-- `header` (a node over the list), `passive = true` (the field drawn on
-- no button, for a row that opens it), `label_align = "end"` (the chosen
-- item's name against the chevron), `label_visible = false` (the chevron
-- alone), `item_id(index, item)` (each entry's
-- id; `<id>-item-<index>` otherwise), `except` (nodes a press on which
-- does not close the list), `accessible_name`, `on_opened`,
-- `on_closed(reason)`.
local ui = require("morf.ui")
local popup = require("lib.kit.archetypes.popup")
local press = require("lib.kit.archetypes.press")
local selection = require("lib.kit.archetypes.selection")
local collection = require("lib.kit.archetypes.collection")
local scroll = require("lib.kit.archetypes.scroll")
local widgets = require("lib.kit.widgets")
local tokens = require("lib.kit.tokens")

local M = {}

local props = require("lib.kit.props")
local read = props.read

local function label_of(item)
  if item == nil then return nil end
  if type(item) == "table" then return tostring(item.label or item.name or item.text or item.title or "") end
  return tostring(item)
end

local serial = 0
local function next_key(spec, what)
  serial = serial + 1
  return ("kit.composites.%s.%s.%d"):format(what, tostring(spec.id or "anon"), serial)
end

--- The closed drop-down: a button (its `variant`) with its `text` (a
--- binding) dim while `placeholder()` says so, and a chevron that turns
--- over while `open()`; `passive`, the same drawn on no button, for a
--- row that is the press. `spec`: `id`, `x`, `y`, `width`, `height`,
--- `icon`, `text`, `placeholder`, `open`, `on_clicked`, `on_key_pressed`.
local function field_of(spec)
  local W, H = spec.width or 220, spec.height or 34
  local pad = 12
  local x = pad
  local children = {}
  if spec.icon then
    children[#children + 1] = widgets.image { icon = spec.icon, pixel_size = 18, variant = "dim",
      x = pad, anchors = { vertical_center = true } }
    x = pad + 26
  end
  local chevron_margin = spec.passive and 0 or 10
  local tail_pad = chevron_margin + 24
  local hi, lo = tokens.color("window_fg"), tokens.color("window_fg", 0.55)
  if spec.label_visible ~= false then
    local label_w = type(W) == "function"
      and function() return math.max(1, (read(W) or 220) - x - tail_pad) end
      or math.max(1, W - x - tail_pad)
    children[#children + 1] = widgets.label { x = x, anchors = { vertical_center = true },
      width = label_w, elide = "right", text = spec.text,
      horizontal_alignment = spec.label_align == "end" and "right" or nil,
      color = function() return (spec.placeholder and spec.placeholder()) and lo() or hi() end }
  end
  children[#children + 1] = ui.Item { width = 20, height = 20,
    anchors = { right = true, right_margin = chevron_margin, vertical_center = true },
    rotation = function() return spec.open and spec.open() and 180 or 0 end,
    behavior = { rotation = { duration = 200, easing = "out_cubic" } },
    widgets.image { icon = "expand_more", pixel_size = 20 } }
  local node
  if spec.passive then
    node = ui.Item { id = spec.id, x = spec.x, y = spec.y, width = W, height = H, anchors = spec.anchors }
  else
    node = press.make("button", { id = spec.id, x = spec.x, y = spec.y, width = W, height = H,
      variant = spec.variant, on_clicked = spec.on_clicked, on_key_pressed = spec.on_key_pressed, anchors = spec.anchors,
      accessible_name = spec.accessible_name or spec.text, cursor = "pointer", enabled = spec.enabled })
  end
  for _, child in ipairs(children) do ui.reparent(child, node) end
  return node
end

--- Whether a key opens a closed field: Alt with Down (or Up).
local function opens(name, modifiers)
  return (name == "Down" or name == "Up") and tostring(modifiers or ""):find("alt", 1, true) ~= nil
end

-- The list of a plain combo: a Selection in a Scroll, kept in sight of its
-- current entry.
local function plain_list(spec, items, highlight, pick, item_id, selected)
  local W = (read(spec.list_width) or read(spec.width) or 220) - 12
  local ITEM_H = spec.item_height or 36
  local most = spec.visible_items or 8
  local delegate = spec.delegate
  if not delegate then
    delegate = function(index, value, s)
      if type(value) == "table" and value.header ~= nil then
        local head = ui.Item { width = W, height = 30, accessible_hidden = true,
          widgets.label { x = 10, width = math.max(1, W - 20), elide = "right", variant = "heading",
            anchors = { vertical_center = true }, text = tostring(value.header) } }
        if index > 1 then
          ui.reparent(ui.Rect { anchors = { left = true, right = true, top = true, left_margin = 8, right_margin = 8 },
            height = 1, color = tokens.color("border") }, head)
        end
        return head
      end
      local glyph = type(value) == "table" and (value.icon or value.icon_name) or nil
      local lx = glyph and 38 or 12
      local look = ui.Item { anchors = { fill = true },
        ui.Rect { anchors = { fill = true },
          radius = function() return math.min(10, tokens.shape("button_radius") or 0) end,
          color = function()
            return tokens.color("window_fg")():alpha((s.hovered() and not s.current()) and 0.07 or 0)
          end },
        widgets.label { x = lx, width = math.max(1, W - lx - 32), anchors = { vertical_center = true },
          text = label_of(value) or "", elide = "right", color = tokens.color("window_fg") },
        widgets.image { icon = "check", pixel_size = 16, color = tokens.color("window_fg"),
          anchors = { right = true, right_margin = 10, vertical_center = true },
          visible = function() return selected() == index end } }
      if glyph then
        ui.reparent(widgets.image { icon = glyph, pixel_size = 16, color = tokens.color("window_fg"),
          x = 12, anchors = { vertical_center = true } }, look)
      end
      return look
    end
  end
  local list, t = selection.make("sidebar_list", {
    id = spec.id and (spec.id .. "-list") or nil, items = items, orientation = "vertical", gap = 0,
    item_width = W, item_height = ITEM_H, press_activates = true, delegate = delegate,
    current = function() return highlight:get() end,
    on_current_changed = function(i) highlight:set(i) end,
    on_activated = function(i) pick(i) end,
    item_id = item_id, accessible_name = spec.accessible_name or spec.placeholder,
  })
  local view_h = function() return math.max(1, math.min(#items(), most)) * ITEM_H end
  local node, flick = scroll.make("scrolled_window", { width = W, height = view_h, clip = true, list })
  morf.effect(next_key(spec, "drop.follow"), function()
    local top, h = t.current_y or 0, t.current_height or ITEM_H
    local now, room = flick.content_y or 0, view_h()
    if top < now then flick.content_y = top
    elseif top + h > now + room then flick.content_y = top + h - room end
  end, { owner = node })
  return node
end

function M.make(spec)
  spec = spec or {}
  local selected_changed = props.handler(spec, "on_selected_changed", "on_changed")
  local id = spec.id
  local W, H = spec.width or 220, spec.height or 34
  local function items() return read(spec.items) or {} end
  local chosen = morf.signal(next_key(spec, "drop.chosen"), type(spec.selected) == "number" and spec.selected or 0)
  local function current()
    if type(spec.selected) == "function" then return tonumber(spec.selected()) or 0 end
    return chosen:get()
  end
  local open = morf.signal(next_key(spec, "drop.open"), false)
  local highlight = morf.signal(next_key(spec, "drop.highlight"), 0)
  local item_id = spec.item_id or (id and function(i) return id .. "-item-" .. i end) or nil
  local handle = {}
  local menu, field, build_content
  local function is_open() return menu ~= nil and menu.is_open() end
  -- The list is built the first time it opens: until then it would hang
  -- from nothing.
  local function ensure()
    if menu then return menu end
    local content = build_content()
    local header = read(spec.header)
    if header then content = ui.Column { gap = 4, header, content } end
    -- (Over the popup's ground, which its skin adds after it.)
    content.z = 1
    menu = popup.make("dropdown", {
      id = id and (id .. "-popup") or nil, content = content, padding = 6,
      width = (spec.list_width or W),
      placement = spec.placement or "bottom", has_arrow = spec.has_arrow, close_policy = "escape+outside",
      focus_on_open = not spec.search, except = spec.except,
      on_closed = function(reason)
        open:set(false)
        if spec.on_closed then spec.on_closed(reason) end
      end,
      on_opened = spec.on_opened,
    })
    handle.popup = menu
    return menu
  end

  local function choose(i)
    local item = items()[i]
    if item == nil then return end
    chosen:set(i)
    if selected_changed then selected_changed(i, item) end
  end
  local function close(reason) if menu then menu.close(reason or "closed") end end
  local function pick(i)
    choose(i)
    close("activated")
  end
  local function current_text()
    local item = items()[current()]
    return label_of(item) or ""
  end

  -- -------------------------------------------------------- searchable --
  local input, filtered, model, reset
  -- GtkDropDown's own search: the button as usual, the entry over the list.
  local in_popup = spec.search and spec.search_in_popup
  if spec.search then
    filtered = morf.signal(next_key(spec, "drop.filtered"), {})
    model = morf.list_model({})
    reset = morf.signal(next_key(spec, "drop.reset"), 0)
    local function refilter(query)
      local list = items()
      local labels = {}
      for i, item in ipairs(list) do labels[i] = label_of(item) end
      local mode, hits = spec.search_match_mode, nil
      if mode == nil or mode == "fuzzy" then
        hits = morf.text.fuzzy(query or "", labels, { limit = spec.limit or 200 })
      else
        -- GtkStringFilter's modes, ignoring case.
        hits = {}
        local q = (query or ""):lower()
        for i, label in ipairs(labels) do
          local s = label:lower()
          if q == "" or (mode == "exact" and s == q) or (mode == "prefix" and s:sub(1, #q) == q)
            or (mode == "substring" and s:find(q, 1, true) ~= nil) then
            hits[#hits + 1] = { index = i }
          end
        end
      end
      local out, rows = {}, {}
      for n, hit in ipairs(hits) do
        out[n] = hit.index
        rows[n] = { key = tostring(hit.index), label = labels[hit.index], index = hit.index }
      end
      filtered:set(out)
      model:replace(rows, "key")
      highlight:set(#out > 0 and 1 or 0)
    end
    local function revert() if input then input.text = in_popup and "" or current_text() end end
    local function open_list()
      if is_open() then return end
      reset:set(reset:get() + 1)
      refilter("")
      -- The list starts on the current item.
      for n, index in ipairs(filtered:get()) do if index == current() then highlight:set(n) end end
      open:set(true)
      if in_popup and input then input.text = "" end
      ensure().open(field)
      if in_popup then morf.time.timer(1, function() if input and is_open() then morf.focus.set(input, true) end end, false) end
    end
    local function pick_filtered(n)
      local index = filtered:get()[n]
      if not index then return end
      choose(index)
      revert()
      close("activated")
    end
    local ITEM_H = spec.item_height or 36
    local LW = (spec.list_width or W) - 12
    local list_h = function() return math.max(1, math.min(#filtered:get(), spec.visible_items or 8)) * ITEM_H end
    build_content = function()
    local list, list_handle = collection.make("list_view", {
      id = id and (id .. "-list") or nil, rows = model, width = LW, height = (spec.visible_items or 8) * ITEM_H,
      row_height = ITEM_H,
      -- (Read again whenever the rows change: a new filter may have moved
      -- the list's own current row.)
      current = function() filtered:get() return highlight:get() end,
      on_current_changed = function(n) highlight:set(n) end,
      -- A press selects its row (the list's selection is emptied each time
      -- the list opens): that is the pick.
      selected = function() reset:get() return {} end,
      on_selection_changed = function(sel)
        local n = type(sel) == "table" and sel[1] or tonumber(tostring(sel or ""):match("%d+"))
        if n and is_open() then pick_filtered(n) end
      end,
      on_activated = function(n) pick_filtered(n) end,
      delegate = function(row, s)
        local cur = row
        local rev, revs = morf.signal(next_key(spec, "drop.row"), 0), 0
        local function now() rev:get() return cur end
        local look = ui.Item { width = LW, height = ITEM_H,
          ui.Rect { anchors = { fill = true },
            radius = function() return math.min(10, tokens.shape("button_radius") or 0) end,
            color = function()
              return tokens.color("window_fg")():alpha((s.current() or s.hovered()) and 0.08 or 0)
            end },
          widgets.label { x = 12, width = math.max(1, LW - 44), anchors = { vertical_center = true },
            elide = "right", text = function() return now().label or "" end },
          widgets.image { icon = "check", pixel_size = 16, color = tokens.color("window_fg"),
            anchors = { right = true, right_margin = 10, vertical_center = true },
            visible = function() return current() == now().index end } }
        return look, function(next_row) cur = next_row revs = revs + 1 rev:set(revs) end
      end,
    })
    handle.list = list_handle
    return ui.Item { width = LW, height = list_h, clip = true, list }
    end
    local node
    node, input = widgets.search_entry {
      id = in_popup and (id and (id .. "-search")) or id, width = in_popup and LW or W, height = H,
      text = in_popup and "" or current_text(), placeholder = spec.placeholder or "Search…",
      icon = in_popup and "search" or (spec.icon or "search"), inset = { 36, 0, 34, 0 },
      on_edited = function(text)
        if not is_open() then open_list() end
        refilter(text)
      end,
      on_accepted = function()
        if is_open() then pick_filtered(highlight:get()) else open_list() end
      end,
      -- Typing replaces what the field shows.
      on_focus_changed = function(on)
        if on and input and not in_popup then morf.time.timer(1, function() if input.focused and input.text == current_text() then input:select_all() end end, false) end
      end,
      on_escape = function()
        if is_open() then close("escape") end
        revert()
      end,
      on_key_pressed = function(_, _, modifiers, _, name)
        local n = #filtered:get()
        if name == "Down" or name == "Up" then
          if not is_open() then open_list() return true end
          local step = name == "Down" and 1 or -1
          highlight:set(math.max(1, math.min(n, highlight:get() + step)))
          return true
        elseif name == "Page_Down" or name == "Page_Up" then
          local step = (spec.visible_items or 8) * (name == "Page_Down" and 1 or -1)
          highlight:set(math.max(1, math.min(n, highlight:get() + step)))
          return true
        end
        return false
      end,
    }
    if in_popup then
      local list_of = build_content
      build_content = function() return ui.Column { gap = 4, node, list_of() } end
      field = field_of {
        id = id, x = spec.x, y = spec.y, width = W, height = H, variant = spec.variant, icon = spec.icon,
        anchors = spec.anchors, enabled = spec.enabled, label_visible = spec.label_visible,
        label_align = spec.label_align, passive = spec.passive,
        text = function() local t = current_text() return t ~= "" and t or (spec.placeholder or "") end,
        placeholder = function() return current_text() == "" end,
        open = function() return open:get() end,
        accessible_name = spec.accessible_name and function()
          return read(spec.accessible_name) .. ": " .. current_text()
        end or nil,
        on_clicked = function() if is_open() then close("closed") else open_list() end end,
        on_key_pressed = function(_, _, modifiers, _, name)
          if opens(name, modifiers) then open_list() return true end
          return false
        end,
      }
    else
      local toggle = widgets.button { id = id and (id .. "-toggle") or nil, icon = "expand_more", variant = "flat",
        width = 30, height = 30, anchors = { right = true, right_margin = 2, vertical_center = true },
        accessible_name = "Show all", on_clicked = function() if is_open() then close("closed") else open_list() end end }
      field = ui.Item { id = id and (id .. "-box") or nil, x = spec.x, y = spec.y, width = W, height = H, node, toggle }
      -- What a caller sets from outside shows in the field.
      morf.effect(next_key(spec, "drop.text"), function()
        local text = current_text()
        if input and not open:get() then input.text = text end
      end, { owner = field })
    end
    handle.open = open_list
    handle.input = input
  else
    local function open_list()
      if is_open() then return end
      highlight:set(current() > 0 and current() or 1)
      open:set(true)
      ensure().open(field)
    end
    field = field_of {
      id = id, x = spec.x, y = spec.y, width = W, height = H, variant = spec.variant, icon = spec.icon,
      anchors = spec.anchors, enabled = spec.enabled, text_size = spec.text_size, label_visible = spec.label_visible,
      label_align = spec.label_align, passive = spec.passive,
      text = function() local t = current_text() return t ~= "" and t or (spec.placeholder or "") end,
      placeholder = function() return current_text() == "" end,
      open = function() return open:get() end,
      accessible_name = spec.accessible_name and function()
        return read(spec.accessible_name) .. ": " .. current_text()
      end or nil,
      on_clicked = function() if is_open() then close("closed") else open_list() end end,
      on_key_pressed = function(_, _, modifiers, _, name)
        if opens(name, modifiers) then open_list() return true end
        return false
      end,
    }
    build_content = function() return plain_list(spec, items, highlight, pick, item_id, current) end
    handle.open = open_list
  end

  handle.node = field
  handle.close = close
  handle.toggle = function() if is_open() then close("closed") else handle.open() end end
  handle.is_open = is_open
  -- (A binding can follow this one: the popup is only made on first open.)
  handle.opened = function() return open:get() end
  handle.get_selected = current
  handle.set_selected = function(i) chosen:set(i) end
  handle.highlight = function() return highlight:get() end
  handle.filtered = filtered and function() return filtered:get() end or nil
  return field, handle
end

return M
