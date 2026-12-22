-- Launchers (the Launcher archetype): a query field over the results it
-- finds -- an application launcher, a run prompt.
--
--     widgets.launcher {
--       results = function() return query:get() == "" and {} or apps end, -- { title, subtitle, icon, picture }
--       placeholder = "Search", width = 520, rows = 8,
--       on_query_changed = function(text) query:set(text) end,
--       on_activated = function(i) launch(i) end,
--       on_dismissed = function() close() end,
--     }
--
-- Typing goes to the query field, which keeps the keyboard; Up and Down
-- (Tab, Ctrl+N and Ctrl+P too) walk the results, Page Up and Page Down by
-- a page, Return opens the current one, Escape clears the query, then
-- closes. A press on a result opens it. The skin draws `background`,
-- `caption` (holding the configuration's `caption` node), `field` (the
-- query's box, which the input goes in), `filters` (holding `filters`),
-- `highlight` (at `t.current_y`, `t.current_height` tall),
-- `result(i, entry, s)` for each result and `empty`. Results with a `key`
-- keep their rows while it stays (`s.at()` and `s.entry()` say what a row
-- shows now); a result's `height`, else `row_heights[kind]`, else
-- `row_height` sets its row's; `skip` results and `skip_kinds` are passed
-- over by the keys; `step(current, step)` says where a step key goes;
-- `on_key` hears every key first; `input` and `list` add to the field's
-- and the list box's properties. Returns the node, the input, `t` and the
-- control's handle, with `view`, `rows()` and `scroll_to(y, loose)`.
local ui = require("morf.ui")
local control = require("lib.kit.control")
local desktop = require("lib.kit.archetypes.desktop")
local props = require("lib.kit.props")
local tokens = require("lib.kit.tokens")

local M = {}
local value = desktop.value

local function number(v, default)
  local n = value(v)
  return type(n) == "number" and n or default
end

function M.make(widget, spec)
  spec = spec or {}
  local pad, field_h, gap = spec.padding or 12, spec.field_height or 44, spec.spacing or 8
  local row_h, rows, row_gap = spec.row_height or 44, spec.rows or 8, spec.row_spacing or 0
  local full = desktop.full(widget, spec)
  full.on_key, full.on_key_released = nil, nil
  full.padding, full.field_height, full.spacing, full.row_height, full.rows = pad, field_h, gap, row_h, rows
  local function list() return value(spec.results) or {} end
  local skip_kinds = {}
  for _, kind in ipairs(spec.skip_kinds or {}) do skip_kinds[kind] = true end
  local function skips(entry) return entry.skip == true or (entry.kind ~= nil and skip_kinds[entry.kind] == true) end
  if spec.step then full.stepping = true end
  -- The results, what they skip and the current one are sent together.
  full.count, full.skip, full.current = nil, nil, nil
  local syncing = false
  full.on_current_changed = function(i)
    if not syncing and spec.on_current_changed then spec.on_current_changed(i) end
  end
  local input, t, ctl
  full.on_step_requested = function(current, step)
    local to = spec.step(current, step)
    if to == nil then ctl.send("walk", step) elseif to ~= current then ctl.configure("current", to) end
  end
  full.on_query_changed = function(text)
    if input.text ~= text then input.text = text end
    if spec.on_query_changed then spec.on_query_changed(text) end
  end
  -- The configuration's keys come first.
  local function taken(keysym, text, modifiers, repeat_, name)
    return spec.on_key ~= nil and spec.on_key(keysym, text, modifiers, repeat_, name) == true
  end
  local body = tokens.type("body") or {}
  local field = { id = spec.id and spec.id .. "-query",
    anchors = { fill = true, left_margin = spec.field_inset or 40, right_margin = spec.field_inset_end or 12 },
    text = value(spec.query) or "", placeholder = spec.placeholder or "Search", focus = spec.focus ~= false,
    color = tokens.color("window_fg"), placeholder_color = tokens.role("ink_dim"), vertical_alignment = "center",
    font_family = body.family, font_size = body.size, accessible_name = spec.placeholder or "Search",
    on_text_changed = function(text) if ctl then ctl.send("query", text) end end,
    on_accepted = function()
      if not taken(nil, "", "", false, "Return") and ctl then ctl.send("key", "Return", "") end
    end,
    on_escape = function()
      if not taken(nil, "", "", false, "Escape") and ctl then ctl.send("key", "Escape", "") end
    end,
    on_key_pressed = function(keysym, text, modifiers, repeat_, name)
      if taken(keysym, text, modifiers, repeat_, name) then return true end
      return ctl ~= nil and ctl.send("key", name or "", modifiers or "", text or "").handled == true
    end,
    on_key_released = spec.on_key_released }
  for k, v in pairs(spec.input or {}) do field[k] = v end
  input = ui.TextInput(require("lib.kit.tokens").fit_text(field))

  -- Where each part stands: the caption, the field, the filters, the list.
  local function caption_h() return number(spec.caption_height, 0) end
  local function filters_h() return number(spec.filters_height, 0) end
  local function field_y() local h = caption_h() return pad + (h > 0 and h + gap or 0) end
  local function filters_y() return field_y() + field_h + gap end
  local function list_y() local h = filters_h() return filters_y() + (h > 0 and h + gap or 0) end
  local kinds = spec.row_heights or {}
  local function height_of(entry)
    if type(entry.height) == "number" then return entry.height end
    return entry.kind ~= nil and kinds[entry.kind] or row_h
  end
  local spans = morf.signal("kit.launcher.spans." .. tostring(full), { starts = {}, heights = {}, skipped = {}, total = 0 })
  local function list_h()
    if spec.list_height ~= nil then return number(spec.list_height, rows * row_h) end
    if spec.fit then return spec.fit(spans:get().total) end
    return rows * row_h
  end

  local builders_now, again = {}, morf.signal("kit.launcher.again." .. tostring(full), 0)
  local root, holder, placed, captioned, filtered
  local held = { input }
  if spec.caption then held[#held + 1] = spec.caption end
  if spec.filters then held[#held + 1] = spec.filters end
  local function hold(node, name, slots)
    if node and slots[name] then ui.reparent(node, slots[name]) return true end
  end
  local top = pad + field_h + gap
  root, t, ctl, holder = desktop.make("Launcher", widget, full, { held = held,
    keeps = { count = true, skip = true, current = true },
    state = { scroll = 0, scroll_y = 0, current_y = top, current_height = row_h, caption_y = pad, caption_height = 0,
      field_y = pad, filters_y = top, filters_height = 0, list_y = top, list_height = rows * row_h, content_height = 0 },
    props = { width = spec.width or 520, height = spec.height or function() return list_y() + list_h() + pad end },
    builders = { result = true },
    on_rebuild = function(builders, _, _, slots)
      builders_now = builders
      if slots.field then ui.reparent(input, slots.field) placed = true end
      captioned = hold(spec.caption, "caption", slots) or captioned
      filtered = hold(spec.filters, "filters", slots) or filtered
      again:set(again:get() + 1)
    end })
  if not placed then ui.reparent(input, holder) end
  local function inner() return (root.layout_width or 0) - 2 * pad end
  if spec.caption and not captioned then
    ui.reparent(ui.Item { x = pad, y = pad, width = inner, height = caption_h, spec.caption }, holder)
  end
  if spec.filters and not filtered then
    ui.reparent(ui.Item { x = pad, y = filters_y, width = inner, height = filters_h, spec.filters }, holder)
  end

  local sent
  morf.effect("kit.launcher.sync." .. ctl.id, function()
    local entries, want = list(), value(spec.current)
    local skip = spec.skip ~= nil and (value(spec.skip) or {}) or nil
    if not skip then
      skip = {}
      for i, entry in ipairs(entries) do if skips(entry) then skip[#skip + 1] = i end end
    end
    local before = props.untracked(function() return t.current end)
    syncing = true
    if sent ~= entries or spec.skip ~= nil then
      ctl.configure("skip", skip)
      ctl.configure("count", #entries)
      sent = entries
    end
    if want ~= nil then ctl.configure("current", want) end
    syncing = false
    local now = props.untracked(function() return t.current end)
    if now ~= before and now ~= want and spec.on_current_changed then spec.on_current_changed(now) end
  end, { owner = holder })

  morf.effect("kit.launcher.spans." .. ctl.id, function()
    local starts, heights, skipped, y = {}, {}, {}, 0
    for i, entry in ipairs(list()) do
      starts[i], heights[i], skipped[i] = y, height_of(entry), skips(entry)
      y = y + heights[i] + row_gap
    end
    spans:set { starts = starts, heights = heights, skipped = skipped,
      total = math.max(0, y - (#starts > 0 and row_gap or 0)) }
  end, { owner = holder })
  local function clamp(y) return math.max(0, math.min(y, math.max(0, spans:get().total - list_h()))) end
  -- The current row, and a heading right over it, kept in view.
  morf.effect("kit.launcher.scroll." .. ctl.id, function()
    local s, h, at = spans:get(), list_h(), t.current
    local was = props.untracked(function() return t.scroll_y end)
    local y = was
    if at > 0 and s.starts[at] then
      local start, size = s.starts[at], s.heights[at]
      local from = (at > 1 and s.skipped[at - 1]) and s.starts[at - 1] or start
      if from < y then y = from end
      if start + size > y + h then y = start + size - h end
    end
    y = clamp(y)
    if y ~= was then t.scroll_y = y end
  end, { owner = holder })
  morf.effect("kit.launcher.place." .. ctl.id, function()
    local s, y, at = spans:get(), t.scroll_y, math.max(1, t.current)
    t.caption_height, t.field_y, t.filters_y, t.filters_height = caption_h(), field_y(), filters_y(), filters_h()
    t.list_y, t.list_height, t.content_height = list_y(), list_h(), s.total
    t.current_y = list_y() + (s.starts[at] or 0) - y
    t.current_height = s.heights[at] or row_h
    local above = 0
    for i = 1, #s.starts do if s.starts[i] + s.heights[i] <= y then above = i end end
    t.scroll = above
  end, { owner = holder })

  local box = { x = pad, y = list_y, width = inner, height = list_h, clip = true }
  for k, v in pairs(spec.list or {}) do box[k] = v end
  local view = ui.Item(box)
  ui.reparent(view, holder)
  -- The rows in sight and `overscan` rows' height either side, by key: a
  -- key that stays keeps its row and tells it where it is and what it shows.
  local item_role = select(2, control.roles("Launcher", widget))
  local model, found, made, serial, rows_made = morf.list_model({}), {}, {}, 0, 0
  local over, shown, lists, keyed = (spec.overscan or 3) * row_h, nil, 0, ""
  -- What each result was known by, and which of them are new to the results.
  local known, new = {}, {}
  morf.effect("kit.launcher.rows." .. ctl.id, function()
    local generation, out, keys, entries, s = again:get(), {}, {}, list(), spans:get()
    local top, bottom = t.scroll_y - over, t.scroll_y + list_h() + over
    local fresh = entries ~= shown
    if fresh then
      shown, lists, new = entries, lists + 1, {}
      local names = {}
      for i, entry in ipairs(entries) do
        local name = entry.key ~= nil and ("k" .. tostring(entry.key)) or (lists .. "#" .. i)
        names[name], new[i] = true, not known[name]
      end
      known = names
    end
    local now = {}
    for i, entry in ipairs(entries) do
      local start = s.starts[i] or 0
      if start + (s.heights[i] or row_h) >= top and start <= bottom then
        local key = generation .. ":" .. (entry.key ~= nil and ("k" .. tostring(entry.key)) or (lists .. "#" .. i))
        now[key] = { index = i, entry = entry, new = fresh and new[i] == true }
        keys[#keys + 1] = key
        out[#out + 1] = { key = key, index = i }
      end
    end
    -- The same rows over the same results: nothing to send.
    local joined = table.concat(keys, "\n")
    if not fresh and joined == keyed then return end
    keyed, found, serial = joined, now, serial + 1
    for _, row in ipairs(out) do row.serial = serial end
    model:replace(out, "key")
  end, { owner = holder })
  local function delegate(row)
    rows_made = rows_made + 1
    local own = found[row.key] or { index = row.index, entry = {} }
    local at = morf.signal("kit.launcher.at." .. ctl.id .. "." .. rows_made, own.index)
    local now = morf.signal("kit.launcher.entry." .. ctl.id .. "." .. rows_made, own.entry)
    local area
    local s = { index = own.index, new = own.new == true, at = function() return at:get() end,
      entry = function() return now:get() end,
      hovered = function() return area ~= nil and area.hovered == true end,
      pressed = function() return area ~= nil and area.pressed == true end,
      current = function() return t.current == at:get() end }
    area = ui.MouseArea { id = spec.id and (spec.id .. "-result-" .. own.index) or nil,
      y = function() return (spans:get().starts[at:get()] or 0) - t.scroll_y end,
      width = function() return view.layout_width or 0 end, height = function() return height_of(now:get()) end,
      cursor = "pointer", accessible_role = item_role,
      accessible_name = function() local e = now:get() return tostring(e.title or e.name or "") end,
      on_entered = function() ctl.send("hover", at:get()) end,
      on_clicked = function() ctl.send("activate", at:get()) end,
      on_destroyed = function() made[area] = nil end }
    s.area = area
    local face = builders_now.result and builders_now.result(own.index, own.entry, s)
    if face then ui.reparent(face, area) end
    made[area] = { s = s, face = face }
    return area, function(next_row)
      local next_own = found[next_row.key]
      if not next_own then return end
      at:set(next_own.index)
      now:set(next_own.entry)
      if spec.id then area.id = spec.id .. "-result-" .. next_own.index end
    end
  end
  ui.reparent(ui.Repeater { model = model, delegate = delegate }, view)

  ctl.view = view
  function ctl.scroll_to(y, loose) t.scroll_y = loose and y or clamp(y) end
  function ctl.rows()
    local out = {}
    local s = spans:get()
    for node, row in pairs(made) do
      local at = row.s.at()
      out[#out + 1] = { index = at, node = node, face = row.face, y = (s.starts[at] or 0) - t.scroll_y,
        height = s.heights[at] or row_h }
    end
    table.sort(out, function(a, b) return a.index < b.index end)
    return out
  end
  return root, input, t, ctl
end

return M
