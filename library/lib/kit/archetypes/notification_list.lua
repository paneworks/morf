-- Notification centres (the NotificationList archetype): notifications
-- grouped by their app, the newest group first; a group of several shows
-- its newest under a header until expanded; each goes alone, a group at
-- once, or all together.
--
--     local node, center = widgets.notification_center {
--       width = 380, title = "Notifications",
--       on_dismissed = function(id, reason) end, on_activated = function(id) end,
--     }
--     local note = center.add { app = "Mail", summary = "New mail", body = "...", icon = "mail" }
--     center.dismiss(note) center.clear() center.count()
--
-- A note is a notification card's spec (lib.kit.archetypes.notification),
-- its `app` the group it joins; in a centre it stays until dismissed. The
-- keys walk the rows: Delete dismisses one (or a header's group), Return
-- activates one or expands a group, Left collapses it. `width` (380),
-- `padding` (12), `header_height` (40), `empty_height` (64), `spacing`
-- (8). The skin draws `background`, `header` (`spec.title` across the
-- top, where a Clear button sits unless `clear_button` is false), `empty`
-- (while there are none) and `content`, where the rows go, and builds
-- `group(key, s)` (a group's header over `s.rows`), `section(section,
-- s)`, `undo(s)` and `more(s)`. Ids: `<id>-clear`, `<id>-note-<n>`,
-- `<id>-group-<n>`, `<id>-group-<n>-expand`, `<id>-group-<n>-dismiss`,
-- `<id>-section-<key>`, `<id>-undo`, `<id>-more`. A card added comes
-- in through the kit's `notify` verb.
--
-- `items` (a list, or a binding of one) is a list the caller keeps
-- instead: a note's `key` (`key_by`) names it, `group_by` (a field or a function,
-- "app") its group, `section_by` ("section") its section, and
-- `card(key, note)` makes its card's spec. A row whose key stays keeps
-- its card; ids end in keys, and the handlers hear keys. `sections` are
-- `{ key, title, collapsed, counted, actions }`, headed in order after
-- the notes in none: a heading folds its section (`on_section_toggled`)
-- and asks its actions (`on_section_action`). `headers = "always"`
-- heads a group of one too; `page` is how many an expanded group shows
-- until `s.more()`; `has_more` says the caller has more, asked for with
-- `on_load_more(group)`. `center.restore()` and the undo row bring the
-- last dismissal back (`on_undo(keys)`); `undo`, given, is how many the
-- caller can bring back itself, `undo_label` what it was.
-- `center.card(key)` is the card a row has while it is laid out.
local ui = require("morf.ui")
local desktop = require("lib.kit.archetypes.desktop")
local notification = require("lib.kit.archetypes.notification")
local gesture = require("lib.kit.gesture")
local motion = require("lib.kit.motion")
local props = require("lib.kit.props")

local M = {}
local value = desktop.value

-- What `by` (a field's name or a function) gives of `item`.
local function pick(item, by)
  if type(by) == "function" then return by(item) end
  return item[by]
end

local function has(list, n)
  for _, x in ipairs(list) do if x == n then return true end end
  return false
end

function M.make(widget, spec)
  spec = spec or {}
  local widgets = require("lib.kit.widgets")
  local W, pad = spec.width or 380, spec.padding or 12
  local header_h, gap, empty_h = spec.header_height or 40, spec.spacing or 8, spec.empty_height or 64
  local full = desktop.full(widget, spec)
  full.padding, full.header_height, full.spacing, full.empty_height = pad, header_h, gap, empty_h
  local caller = spec.items ~= nil
  if caller then full.owned = false end
  local id = spec.id
  local function named(part) return id and (id .. "-" .. part) or nil end
  local notes, gone, cards, group_of, groups, apps, arriving = {}, {}, {}, {}, {}, {}, {}
  local last_note, last_group = 0, 0
  -- The caller's keys by number and back; each group's key, section, members and pages.
  local number_of, key_of, group_number, group_key, group_section = {}, {}, {}, {}, {}
  local members, section_of, pages, hidden = {}, {}, {}, {}
  local sections, section_order, lonely, synced = {}, {}, false, false
  local nodes, rows_of, inner = { group = {}, section = {} }, {}, {}
  local builders_now, built_with = {}, nil
  local tag = tostring(full)
  local again = morf.signal("kit.notification_list.again." .. tag, 0)
  local shape = morf.signal("kit.notification_list.shape." .. tag, 0)
  local folded = morf.signal("kit.notification_list.folded." .. tag, {})
  local root, t, ctl, holder, column
  local function keyed(n) return caller and key_of[n] or n end
  local function group_name(g) if caller then return group_key[g] end return apps[g] end
  local clear = widgets.button { id = named("clear"), label = "Clear", variant = "flat", height = 28,
    on_clicked = function() ctl.send("clear") end }
  local clear_box = ui.Item { anchors = { top = true, right = true, top_margin = (header_h - 28) / 2 + pad / 2,
    right_margin = pad }, width = 72, height = 28, clear }

  local function card(n)
    if cards[n] then return cards[n] end
    if not notes[n] then notes[n], gone[n] = gone[n], nil end
    local note
    if caller and spec.card then
      note = spec.card(key_of[n], notes[n])
      note.id, note.width = note.id or named("note-" .. tostring(key_of[n])), note.width or (W - 2 * pad)
    else
      note = {}
      for k, v in pairs(notes[n]) do note[k] = v end
      if caller then note.key, note.section = nil, nil end
      note.id, note.width = named("note-" .. tostring(keyed(n))), W - 2 * pad
    end
    note.timeout = 0
    note.on_dismissed = function() ctl.send("dismiss", n) end
    note.on_activated = function() ctl.send("activate", n) end
    cards[n] = notification.make("notification_card", note)
    if arriving[n] then
      arriving[n] = nil
      local verbs = motion.current()
      verbs.notify(cards[n], { progress = 0 })
      verbs.notify(cards[n], { progress = 1, release = gesture.release(0, 1, 0) })
    end
    return cards[n]
  end

  local function items_of(g)
    local _ = shape:get()
    local out = {}
    if caller then
      for _, n in ipairs(members[g] or {}) do out[#out + 1] = notes[n] end
    else
      for n = last_note, 1, -1 do if notes[n] and group_of[n] == g then out[#out + 1] = notes[n] end end
    end
    return out
  end

  -- A section's fold: the caller's `collapsed`, else the heading's.
  local function shut(key)
    local entry = sections[key]
    if entry and entry.section.collapsed ~= nil then return entry.section.collapsed == true end
    return folded:get()[key] == true
  end
  local function fold(key, on)
    local was = shut(key)
    if on == nil then on = not was end
    if on == was then return end
    local entry = sections[key]
    if not (entry and entry.section.collapsed ~= nil) then
      local next = {}
      for k, v in pairs(folded:get()) do next[k] = v end
      next[key] = on
      folded:set(next)
    end
    ctl.send("section_toggled", key, on)
  end

  -- The caller's list, in the archetype's numbers: by section, a group's
  -- notes together, a folded section's held back, an expanded group paged.
  local function sync(list, secs)
    local place, live, buckets = {}, {}, { [0] = { order = {}, of = {} } }
    for i, sec in ipairs(secs) do place[sec.key], buckets[i] = i, { order = {}, of = {} } end
    local fresh, total = {}, 0
    members = {}
    for _, item in ipairs(list) do
      local key = pick(item, spec.key_by or "key")
      if key ~= nil and not live[key] then
        local n = number_of[key]
        if not n then
          last_note = last_note + 1
          n, number_of[key], key_of[last_note] = last_note, last_note, key
          arriving[n] = synced or nil
        end
        live[key], notes[n] = true, item
        local at = place[pick(item, spec.section_by or "section")] or 0
        local sec = secs[at]
        section_of[n] = sec and sec.key or nil
        local whole, g = pick(item, spec.group_by or "app"), 0
        if whole ~= nil and whole ~= false and whole ~= "" then
          local scoped = tostring(section_of[n] or "") .. "\n" .. tostring(whole)
          g = group_number[scoped]
          if not g then
            last_group = last_group + 1
            g, group_number[scoped], group_key[last_group] = last_group, last_group, whole
          end
          group_section[g] = section_of[n]
          members[g] = members[g] or {}
          table.insert(members[g], n)
        end
        group_of[n] = g
        local bucket, slot = buckets[at], g > 0 and g or -n
        if not bucket.of[slot] then bucket.of[slot], bucket.order[#bucket.order + 1] = {}, slot end
        table.insert(bucket.of[slot], n)
        if not sec or sec.counted ~= false then total = total + 1 end
        if sec then
          fresh[sec.key] = fresh[sec.key] or { section = sec, items = {} }
          table.insert(fresh[sec.key].items, item)
        end
      end
    end
    for n, key in pairs(key_of) do
      if not live[key] then notes[n], arriving[n] = nil, nil end
    end
    sections, section_order = fresh, {}
    for _, sec in ipairs(secs) do
      if fresh[sec.key] then section_order[#section_order + 1] = sec.key end
    end
    lonely = #section_order == 1 and #buckets[0].order == 0
    local open, sent, in_group = desktop.numbers(t.expanded), {}, {}
    for at = 0, #secs do
      local sec = secs[at]
      if not (sec and shut(sec.key)) then
        for _, slot in ipairs(buckets[at].order) do
          local these, g = buckets[at].of[slot], math.max(slot, 0)
          local limit = #these
          if g > 0 and spec.page and has(open, g) then limit = math.min(limit, spec.page * (pages[g] or 1)) end
          if g > 0 then hidden[g] = #these - limit end
          for i = 1, limit do sent[#sent + 1], in_group[#in_group + 1] = these[i], g end
        end
      end
    end
    synced = true
    morf.batch(function()
      ctl.send("set", sent, in_group, total)
      shape:set(shape:get() + 1)
    end)
  end
  local function resync() if caller then sync(value(spec.items) or {}, value(spec.sections) or {}) end end

  local function group_node(g)
    if nodes.group[g] then return nodes.group[g] end
    local rows = ui.Column {}
    local s = { key = group_name(g), number = g, rows = rows, section = group_section[g],
      id = named("group-" .. (group_section[g] and (tostring(group_section[g]) .. "-") or "")
        .. tostring(caller and group_key[g] or g)),
      title = function() return tostring(group_name(g) or "") end,
      items = function() return items_of(g) end,
      count = function() return #items_of(g) end,
      expanded = function() return has(desktop.numbers(t.expanded), g) end,
      toggle = function(on) ctl.send("expand", g, on) end,
      dismiss = function() ctl.send("dismiss_group", g) end,
      act = function(name) ctl.send("group_action", g, name) end,
      hidden = function() local _ = shape:get() return hidden[g] or 0 end,
      more = function()
        pages[g] = (pages[g] or 1) + 1
        resync()
        ctl.send("load_more", g)
      end }
    rows_of[g] = rows
    nodes.group[g] = builders_now.group and builders_now.group(s.key, s) or ui.Column { gap = gap, rows }
    return nodes.group[g]
  end
  local function section_node(key)
    if nodes.section[key] then return nodes.section[key] end
    local function entry() local _ = shape:get() return sections[key] or { section = {}, items = {} } end
    local s = { key = key, id = named("section-" .. tostring(key)),
      current = function() return entry().section end,
      title = function() return tostring(entry().section.title or key) end,
      items = function() return entry().items end,
      count = function() return #entry().items end,
      collapsed = function() local _ = shape:get() return shut(key) end,
      alone = function() local _ = shape:get() return lonely end,
      toggle = function(on) fold(key, on) end,
      act = function(name) ctl.send("section_action", key, name) end }
    nodes.section[key] = builders_now.section and builders_now.section(sections[key].section, s) or ui.Item {}
    return nodes.section[key]
  end
  local function restore()
    if t.undo == 0 then return end
    if not caller then
      for n, note in pairs(gone) do notes[n] = note end
      gone = {}
    end
    ctl.send("undo")
  end
  local offers_undo = spec.undo ~= nil or spec.on_undo ~= nil
  local function extra(part, into)
    if not nodes[part] and builders_now[part] then
      local s = { id = named(part) }
      if part == "undo" then
        s.count, s.restore = function() return t.undo end, restore
        s.label = function() return value(spec.undo_label) or "Dismissed" end
      else
        s.more = function() ctl.send("load_more") end
      end
      local node = builders_now[part](s)
      node.visible = part == "undo" and function() return offers_undo and t.undo > 0 end
        or function() return t.has_more end
      nodes[part] = node
    end
    if nodes[part] then ui.reparent(nodes[part], into) end
  end

  local function lay_out()
    if built_with ~= builders_now then
      for _, node in pairs(cards) do ui.reparent(node, holder) end
      for _, kind in ipairs { "group", "section" } do
        for _, node in pairs(nodes[kind]) do ui.destroy(node, true) end
        nodes[kind] = {}
      end
      for _, part in ipairs { "undo", "more" } do
        if nodes[part] then ui.destroy(nodes[part], true) nodes[part] = nil end
      end
      inner, rows_of, built_with = {}, {}, builders_now
    end
    local keep, by, fresh = {}, { [""] = {} }, {}
    local next_column = ui.Column { x = pad, gap = gap,
      y = function() return header_h + pad + (t.count > 0 and 0 or empty_h) end }
    extra("undo", next_column)
    for _, row in ipairs(desktop.numbers(t.rows)) do
      local sec = (row < 0 and group_section[-row] or section_of[row]) or ""
      by[sec] = by[sec] or {}
      table.insert(by[sec], row)
    end
    local function place(rows)
      local g, col
      for _, row in ipairs(rows) do
        if row < 0 then
          g, col = -row, ui.Column { gap = gap }
          local node = group_node(g)
          keep[node], fresh[g] = true, col
          ui.reparent(node, next_column)
        else
          local node = card(row)
          keep[node] = true
          if g and group_of[row] == g then ui.reparent(node, col) else g = nil ui.reparent(node, next_column) end
        end
      end
    end
    place(by[""])
    for _, key in ipairs(section_order) do
      local node = section_node(key)
      keep[node] = true
      ui.reparent(node, next_column)
      place(by[key] or {})
    end
    extra("more", next_column)
    for n, node in pairs(cards) do
      if not keep[node] then ui.destroy(node, true) cards[n] = nil end
    end
    for kind, kept in pairs(nodes) do
      if kind == "group" or kind == "section" then
        for k, node in pairs(kept) do
          if not keep[node] then
            ui.destroy(node, true)
            kept[k] = nil
            if kind == "group" then inner[k], rows_of[k] = nil, nil end
          end
        end
      end
    end
    for g, col in pairs(fresh) do
      if inner[g] then ui.destroy(inner[g], true) end
      inner[g] = col
      ui.reparent(col, rows_of[g])
    end
    local taken = {}
    for _, n in ipairs(desktop.numbers(t.taken)) do taken[n] = true end
    for n in pairs(gone) do if not taken[n] then gone[n] = nil end end
    if column then ui.destroy(column, true) end
    column = next_column
    ui.reparent(column, holder)
  end

  local function keys(list)
    local out = {}
    for i, n in ipairs(type(list) == "table" and list or {}) do out[i] = keyed(n) end
    return out
  end
  local function group_of_key(g) if caller then return group_key[g] end return g end
  full.on_dismissed = function(n, reason)
    local note = notes[n]
    if not caller then notes[n], gone[n] = nil, note end
    if note and note.on_dismissed then note.on_dismissed(reason) end
    if spec.on_dismissed then spec.on_dismissed(keyed(n), reason) end
  end
  full.on_activated = function(n) if spec.on_activated then spec.on_activated(keyed(n)) end end
  full.on_group_toggled = function(g, on)
    if not on then pages[g] = nil end
    if spec.page then resync() end
    if spec.on_group_toggled then spec.on_group_toggled(group_of_key(g), on) end
  end
  full.on_cleared = function(list) if spec.on_cleared then spec.on_cleared(keys(list)) end end
  full.on_undo = function(list) if spec.on_undo then spec.on_undo(keys(list)) end end
  full.on_group_action = function(g, name)
    if spec.on_group_action then spec.on_group_action(group_of_key(g), name) end
  end
  full.on_load_more = function(g)
    if spec.on_load_more then spec.on_load_more(g and group_of_key(g) or nil) end
  end
  root, t, ctl, holder = desktop.make("NotificationList", widget, full, { children = { clear_box },
    props = { width = W }, builders = { undo = true, section = true, group = true, more = true },
    on_rebuild = function(builders)
      builders_now = builders
      again:set(again:get() + 1)
    end })
  clear_box.visible = function() return spec.clear_button ~= false and t.count > 0 end
  if caller then
    morf.effect("kit.notification_list.items." .. ctl.id, function()
      local list, secs = value(spec.items) or {}, value(spec.sections) or {}
      local _ = folded:get()
      props.untracked(function() sync(list, secs) end)
    end, { owner = holder })
  end
  morf.effect("kit.notification_list.rows." .. ctl.id, function()
    local _ = t.serial
    shape:get() again:get()
    props.untracked(lay_out)
  end, { owner = holder })
  if spec.height == nil then
    root.height = function()
      local _ = t.serial
      shape:get()
      local col = column and column.layout_height or 0
      return header_h + 2 * pad + (t.count > 0 and col or empty_h + col)
    end
  end
  local center = { node = root, t = t, ctl = ctl }
  local function number(key) if caller then return number_of[key] end return key end
  local function group_number_of(key)
    if not caller then return key end
    local found
    for g, k in pairs(group_key) do
      if k == key then
        if members[g] then return g end
        found = found or g
      end
    end
    return found
  end
  --- Adds a note; its number.
  function center.add(note)
    last_note = last_note + 1
    local app = tostring(pick(note, spec.group_by or "app") or "")
    if not groups[app] then
      groups[app] = #apps + 1
      apps[#apps + 1] = app ~= "" and app or "Other"
    end
    notes[last_note], group_of[last_note], arriving[last_note] = note, groups[app], true
    ctl.send("add", last_note, groups[app])
    return last_note
  end
  function center.remove(n) notes[n] = nil ctl.send("remove", n) end
  function center.dismiss(n) ctl.send("dismiss", number(n)) end
  function center.clear() ctl.send("clear") end
  function center.count() return t.count end
  function center.expand(group, on) ctl.send("expand", group_number_of(group), on) end
  function center.group(n) local g = group_of[number(n)] return g and group_of_key(g) end
  function center.restore() restore() end
  function center.collapse(key, on) fold(key, on) end
  --- The card a key (a number in a centre of its own) has, once laid out.
  function center.card(key) return cards[number(key) or 0] end
  return root, center
end

return M
