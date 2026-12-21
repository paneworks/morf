-- AdwSidebar (composite: Selection items + Disclosure sections).
--
--     local node, side = composites.sidebar {
--       id = "nav", width = 240, height = 340,
--       sections = {
--         { title = "Library", items = {
--           { key = "inbox", title = "Inbox", icon_name = "inbox", badge = 4 },  -- badge: a count, a word or a binding
--           { key = "sent", title = "Sent", icon_name = "send", subtitle = "2 queued",
--             suffix = node, tooltip = "Sent mail" } } },
--         { title = "Labels", collapsible = true, expanded = false, items = { ... } },
--       },
--       current = "inbox",                     -- a key, or a binding; or `selected`, an index
--       on_selected_changed = function(key, item) end,
--       mode = "sidebar",                      -- or "page": rows that activate, nothing kept chosen
--       on_activated = function(key, item) end,
--       filter = function(item) return true end, -- may read state: shown again as it changes
--       placeholder = node,                    -- shown when no item is
--       collapsed = false,                     -- icon-only; a binding, or the toggle's
--       on_collapsed = function(collapsed) end,
--       toggle = false,                        -- no fold toggle, and no row for it
--     }
--     side.select("sent") ; side.select_index(2) ; side.selected() ; side.selected_item()
--     side.collapse(true) ; side.current() ; side.expanded(2)
--     local more = widgets.sidebar_section { title = "More", items = { { key = "trash", title = "Trash" } } }
--     side.append(more) ; side.remove(more) ; side.insert(more, 2) ; side.remove_all()
--     side.get_item(3) ; side.get_section(1) ; side.setup_drop_target({ "text" })
--     side.set_filter(function(item) return item.key ~= "trash" end)
--
-- `prefix` and `suffix` are nodes before and after the items; a
-- section's `suffix` ends its heading. `menu_model` (a section's, else
-- the sidebar's: items, or `function(item)` giving them) is an item's
-- right-click menu, `on_setup_menu(item)` running as it opens and
-- `on_setup_menu(nil)` once it closes. `setup_drop_target(keys)` (or
-- `drop_keys`) takes drops on the items: `on_drop_enter(index, x, y)`,
-- `on_drop(index, value)` and, with `drop_preload`,
-- `on_drop_value_loaded(index, value)`; an item with
-- `drag_motion_activate` is chosen when a drag rests on it. An item may
-- carry a `prefix` node, an `icon_paintable` (a node, or a builder)
-- instead of its icon, and `title_lines` / `subtitle_lines` (unset: one,
-- elided; 0: as many as it takes). Sections from `widgets.sidebar_section`
-- and items from `widgets.sidebar_item` change in place: `append`,
-- `prepend`, `insert`, `remove`, `remove_all`, `bind_model`;
-- `item.get_index()` and `item.get_section_index()` place an item.
--
-- Laid out as AdwSidebar: 42 px rows 2 px apart, 6 px in from the sides,
-- 6 px above the first and 4 below the last; a 16 px icon 14 px in, the
-- title 12 px after it. A titled section opens with its title as a
-- heading 12 px around (none above the first); an untitled one after
-- another, with a separator. `collapsible = true` makes a titled section
-- an `expander` (a Disclosure: a press, Space or Return folds it, Left and
-- Right close and open), `expanded` its start. Each section's rows are a
-- `sidebar_list` (a Selection: the arrows walk it, typing jumps, a press
-- chooses). An item (AdwSidebarItem's names, or morf's `label`/`icon`) is
-- its icon, title and subtitle, then its `suffix` and `badge`;
-- `enabled = false` dims it past choosing, `visible = false` and the
-- `filter` leave it out. Which item is chosen, and the arrows' walk across
-- the sections, are morf-kit's Sidebar archetype's (sidebar.rs). The
-- toggle at the top folds the whole sidebar to its icons -- one list of
-- every item -- and back, the width easing between. Ids: `<id>-toggle`,
-- `<id>-section-<s>`, `<id>-list-<s>`, `<id>-item-<key>`, `<id>-rail`,
-- `<id>-rail-<key>`, `<id>-placeholder`.
local ui = require("morf.ui")
local widgets = require("lib.kit.widgets")
local selection = require("lib.kit.archetypes.selection")
local control = require("lib.kit.control")
local tokens = require("lib.kit.tokens")

local props = require("lib.kit.props")
local read = props.read

local serial = 0

local M = {}

function M.make(spec)
  spec = spec or {}
  local selected_changed = props.handler(spec, "on_selected_changed", "on_changed")
  serial = serial + 1
  local id = spec.id
  -- Items added or taken away (a bump re-gathers); sections, a rebuild.
  local revision = morf.signal("kit.sidebar.revision." .. serial, 0)
  local revisions = 0
  local function bump() revisions = revisions + 1 revision:set(revisions) end
  local filter, drop_keys = spec.filter, spec.drop_keys
  local W, H = spec.width or 240, spec.height or 340
  -- The height may be a binding (a window's, as it resizes).
  local Hn = function() return read(H) end
  local RAIL = spec.rail_width or 56
  local ROW = spec.item_height or 42
  local HEAD = spec.header_height or 32
  local TOP = (spec.toggle == false and not spec.title) and 0 or 44
  local sections = spec.sections or {}
  local function sid(suffix) return id and (id .. "-" .. suffix) or nil end
  local function key_of(item) return tostring(item.key or item.title or item.label) end
  local function title_of(item) return item.title or item.label or key_of(item) end
  local function icon_of(item) return item.icon_name or item.icon end

  -- Every item shown, in order across the sections: the archetype's list.
  local flat, index_of, section_of, shown = {}, {}, {}, {}
  local handle
  local function gather()
    flat, index_of, section_of, shown = {}, {}, {}, {}
    for s_index, section in ipairs(sections) do
      shown[s_index] = {}
      section.sidebar = handle
      if section.attach then section.attach(bump) end
      for at, item in ipairs(section.items or {}) do
        widgets.sidebar_item_api(item)
        item.section = section
        item.get_section = function() return item.section end
        item.get_section_index = function()
          for i, it in ipairs(item.section and item.section.items or {}) do if it == item then return i end end
          return 0
        end
        item.get_index = function() return index_of[key_of(item)] or 0 end
        if read(item.visible) ~= false and (not filter or filter(item) ~= false) then
          local list = shown[s_index]
          list[#list + 1] = item
          flat[#flat + 1] = item
          index_of[key_of(item)], section_of[#flat] = #flat, s_index
        end
      end
    end
  end
  gather()
  local first = flat[1] and key_of(flat[1])
  local page_mode = spec.mode == "page"
  -- The nodes before and after the items, and the one shown with none:
  -- each set again in place.
  local held = { prefix = spec.prefix, suffix = spec.suffix, placeholder = spec.placeholder }
  local held_rev, held_revs = morf.signal("kit.sidebar.held." .. serial, 0), 0
  local st = morf.state { current = "", collapsed = read(spec.collapsed) == true, shown = 0, count = #flat }
  local current_key, shown_count = "", 0
  local anchor = ui.Item {}
  local function records()
    local out = {}
    for i, item in ipairs(flat) do out[i] = { section = section_of[i], enabled = read(item.enabled) ~= false } end
    return out
  end
  local side = control.headless("Sidebar", { owner = anchor, mode = spec.mode or "sidebar", items = records(),
    on_selected = function(i)
      local item = flat[i]
      current_key = item and key_of(item) or ""
      st.current = current_key
      if item and selected_changed then selected_changed(key_of(item), item) end
    end,
    on_activated = function(i)
      local item = flat[i]
      if item and spec.on_activated then spec.on_activated(key_of(item), item) end
    end })
  -- Chosen without telling: the configuration's own choice.
  local function set_current(key)
    current_key = key or ""
    st.current = current_key
    side.configure("selected", index_of[current_key] or 0)
  end
  local function choose(key)
    local i = index_of[key]
    if i then side.send(page_mode and "activate" or "select", i) end
  end
  local function activate(key) local i = index_of[key] if i then side.send("activate", i) end end
  local function collapse(on)
    on = on == true
    if on == st.collapsed then return end
    st.collapsed = on
    if spec.on_collapsed then spec.on_collapsed(on) end
  end

  -- An item's right-click menu: its section's, else the sidebar's.
  local root
  local function open_menu(item, at)
    local model = item.section and item.section.menu_model or spec.menu_model
    if type(model) == "function" then model = model(item) end
    if not model then return end
    if spec.on_setup_menu then spec.on_setup_menu(item) end
    local items = {}
    for i, entry in ipairs(model) do
      local enabled = entry.enabled
      if type(enabled) == "function" then enabled = enabled(item) end
      items[i] = { label = entry.label, icon = entry.icon, enabled = enabled,
        on_clicked = function() if entry.on_clicked then entry.on_clicked(item) end end }
    end
    require("lib.kit.archetypes.popup").make("popover_menu", { id = sid("menu"), items = items, width = 220,
      padding = 6, root = root, on_closed = function() if spec.on_setup_menu then spec.on_setup_menu(nil) end end })
      .open(at)
  end
  -- Drops on an item, and a drag resting on it choosing it.
  local function drop_target(item, look)
    local motion = read(item.drag_motion_activate) == true
    if not drop_keys and not motion then return end
    local wait
    ui.reparent(ui.DropArea { anchors = { fill = true }, keys = drop_keys or { "x-morf/none" },
      on_entered = function(info)
        local i = index_of[key_of(item)] or 0
        if motion then
          wait = morf.time.timer(500, function() wait = nil choose(key_of(item)) end, false)
        end
        if info and info.accepted and spec.on_drop_enter then spec.on_drop_enter(i, info.x, info.y) end
        if info and info.accepted and spec.drop_preload and spec.on_drop_value_loaded and info.read then
          info:read(info.accepted, function(bytes) spec.on_drop_value_loaded(i, bytes) end)
        end
      end,
      on_exited = function() if wait then wait:stop() wait = nil end end,
      on_dropped = function(d)
        local i = index_of[key_of(item)] or 0
        if not drop_keys or not spec.on_drop then return end
        local value = d.text or d.uris or d.paths
        if value ~= nil then spec.on_drop(i, value) return end
        d:read(drop_keys[1], function(bytes) spec.on_drop(i, bytes) end)
      end }, look)
  end
  -- A title's or subtitle's lines: one, elided, unless `n` says otherwise.
  local function lines(props, n)
    if n == nil then props.elide = "right" return props end
    props.wrap = true
    if n > 0 then props.max_lines = n end
    return props
  end

  -- One entry's look: icon, title and subtitle, suffix, badge. The wash
  -- over the skin's plate: 7% hovered, 16% pressed; 3% and 9% more on the
  -- chosen one.
  local function entry(item, s, rail)
    local width = rail and RAIL or W - 12
    local look = ui.Item { anchors = { fill = true },
      opacity = function() return read(item.enabled) == false and 0.5 or 1 end,
      ui.Rect { anchors = { fill = true },
        radius = function() return math.min(10, tokens.shape("button_radius") or 9) end,
        color = function()
          local c = tokens.color("window_fg")()
          local a = (s.down() and (s.current() and 0.09 or 0.16)) or (s.hovered() and (s.current() and 0.03 or 0.07)) or 0
          return c:alpha((c.a or 1) * a)
        end, behavior = { color = { duration = 120 } } } }
    local ink = tokens.color("window_fg")
    local lead = 14
    if item.prefix and not rail then
      local p = type(item.prefix) == "function" and item.prefix() or item.prefix
      p.anchors = { left = true, left_margin = lead, vertical_center = true }
      ui.reparent(p, look)
      lead = lead + (p.width or 16) + 12
    end
    local icon = icon_of(item)
    local paint = item.icon_paintable
    if paint then
      paint = type(paint) == "function" and paint() or paint
      paint.width, paint.height = paint.width or 16, paint.height or 16
      paint.anchors = rail and { center_in = true } or { left = true, left_margin = lead, vertical_center = true }
      ui.reparent(paint, look)
    elseif icon then
      ui.reparent(widgets.image { icon = icon, pixel_size = 16, color = ink,
        anchors = rail and { center_in = true } or { left = true, left_margin = lead, vertical_center = true } }, look)
    end
    if (paint or icon) then lead = lead + 28 end
    local badge = item.badge
    local function has_badge()
      local v = read(badge)
      return v ~= nil and v ~= false and v ~= 0 and v ~= ""
    end
    local suffix = not rail and item.suffix and (type(item.suffix) == "function" and item.suffix() or item.suffix) or nil
    local tail = (page_mode and 34 or 14) + (suffix and ((suffix.width or 24) + 12) or 0) + (badge ~= nil and 30 or 0)
    if not rail then
      local x = lead
      local words = ui.Column { anchors = { left = true, left_margin = x, vertical_center = true }, gap = 0,
        widgets.label(lines({ width = width - x - tail, color = ink,
          text = item.use_underline and (title_of(item):gsub("_(.)", "%1")) or title_of(item) }, item.title_lines)) }
      if item.subtitle then
        ui.reparent(widgets.label(lines({ width = width - x - tail, text = item.subtitle,
          variant = "caption", color = tokens.color("window_fg", 0.55) }, item.subtitle_lines)), words)
      end
      ui.reparent(words, look)
      if (item.section and item.section.menu_model) or spec.menu_model then
        local area
        area = ui.MouseArea { anchors = { fill = true }, accepted_buttons = { "right" },
          on_pressed = function() open_menu(item, area) end }
        ui.reparent(area, look)
      end
    end
    drop_target(item, look)
    if suffix then
      suffix.anchors = { right = true, right_margin = (page_mode and 34 or 14) + (badge ~= nil and 30 or 0),
        vertical_center = true }
      ui.reparent(suffix, look)
    end
    if page_mode and not rail then
      ui.reparent(widgets.image { icon = "chevron_right", pixel_size = 16, color = tokens.color("window_fg", 0.55),
        anchors = { right = true, right_margin = 14, vertical_center = true } }, look)
    end
    if badge ~= nil and rail then
      -- Folded, a badge is a dot on the icon's shoulder.
      ui.reparent(ui.Rect { x = RAIL / 2 + 2, y = 4, width = 7, height = 7,
        radius = function() local r = tokens.shape("button_radius") or 0 return r == 0 and 0 or math.min(3.5, r) end,
        color = tokens.color("error_bg"), visible = has_badge }, look)
    elseif badge ~= nil then
      local count = widgets.label { anchors = { center_in = true }, variant = "caption_heading",
        color = tokens.color("accent_fg"), text = function() return tostring(read(badge) or "") end }
      ui.reparent(ui.Rect { anchors = { right = true, right_margin = 10, vertical_center = true }, height = 18,
        radius = function() local r = tokens.shape("button_radius") or 0 return r == 0 and 0 or math.min(9, r) end,
        color = tokens.color("accent_bg"), visible = has_badge,
        width = function() return math.max(18, (count.layout_width or 0) + 10) end, count }, look)
    end
    return look
  end

  -- Expanded: a list per section under its heading, separator or fold.
  local column = ui.Column { gap = 0, width = W, ui.Item { width = 1, height = 6 } }
  local slots = {}
  local function own(name)
    local node = held[name]
    node = type(node) == "function" and node() or node
    held[name] = node
    slots[name] = ui.Item { width = W, height = function()
      held_rev:get()
      local n = held[name]
      return n and (n.layout_height or n.height or 0) or 0
    end, node }
    ui.reparent(slots[name], column)
  end
  own("prefix")
  local parts = ui.Column { gap = 0, width = W }
  ui.reparent(parts, column)
  own("suffix")
  local folds, lists, built_parts, section_parts, section_holders = {}, {}, {}, {}, {}
  local function items_of(s_index) local _ = st.shown return shown[s_index] or {} end
  local function first_shown(s_index)
    for i = 1, s_index - 1 do if #items_of(i) > 0 then return false end end
    return true
  end
  -- A row's height: two more lines of words where an item asks for them.
  local function row_height(section)
    local extra = 0
    local function more(text, n)
      if n == nil or text == nil then return 0 end
      if n == 0 then return math.min(3, math.floor(#tostring(text) * 7.5 / math.max(1, W - 80))) end
      return n - 1
    end
    for _, item in ipairs(section.items or {}) do
      extra = math.max(extra, more(title_of(item), item.title_lines) + more(item.subtitle, item.subtitle_lines))
    end
    return ROW + extra * 17
  end
  -- Nodes the caller owns leave before a rebuild tears the old parts down.
  local stash = ui.Item { visible = false }
  local function keep(node) if node and type(node) ~= "function" then ui.reparent(node, stash) end end
  local function build()
  for _, section in ipairs(sections) do
    keep(section.suffix)
    for _, item in ipairs(section.items or {}) do keep(item.prefix) keep(item.suffix) keep(item.icon_paintable) end
  end
  for _, node in ipairs(built_parts) do ui.destroy(node, true) end
  built_parts, folds, lists, section_parts, section_holders = {}, {}, {}, {}, {}
  for s_index, section in ipairs(sections) do
    local RH = row_height(section)
    local function items() return items_of(s_index) end
    local list = selection.make("sidebar_list", { id = sid("list-" .. s_index), accessible_name = section.title,
      x = 6, items = items, item_width = W - 12, item_height = RH, gap = 2, orientation = "vertical",
      item_id = function(_, item) return sid("item-" .. key_of(item)) end, plate = true,
      current = function()
        for i, item in ipairs(items()) do if key_of(item) == st.current then return i end end
        return 0
      end,
      on_current_changed = function(i) local list = items() if list[i] then choose(key_of(list[i])) end end,
      on_activated = function(i) local list = items() if list[i] then activate(key_of(list[i])) end end,
      delegate = function(_, item, s) return entry(item, s, false) end })
    lists[s_index] = list
    local function any() return #items() > 0 end
    local holder = ui.Item { width = W, height = function() return #items() * (RH + 2) end, list }
    local titled = (section.title or "") ~= ""
    if titled and section.collapsible then
      local fold, t = widgets.expander { id = sid("section-" .. s_index), title = section.title,
        width = W, header_height = HEAD, expanded = section.expanded ~= false, content = holder,
        on_toggled = section.on_toggled, visible = any }
      folds[s_index] = t
      section_parts[s_index], section_holders[s_index] = fold, holder
      built_parts[#built_parts + 1] = fold
      ui.reparent(fold, parts)
    else
      folds[s_index] = { expanded = true }
      local part = ui.Column { id = sid("section-" .. s_index), gap = 0, width = W, visible = any }
      if titled then
        local top = function() return first_shown(s_index) and 0 or 12 end
        local tail = section.suffix and ((section.suffix.width or 24) + 8) or 0
        local head = ui.Item { width = W, height = function() return top() + 30 end,
          widgets.label { x = 18, y = function() return top() + 4 end, width = W - 30 - tail, elide = "right",
            text = section.title, variant = "heading", accessible_role = "heading" } }
        if section.suffix then
          section.suffix.anchors = { right = true, right_margin = 12 }
          section.suffix.y = function() return top() - 4 end
          ui.reparent(section.suffix, head)
        end
        ui.reparent(head, part)
      elseif s_index > 1 then
        ui.reparent(ui.Item { width = W, height = function() return first_shown(s_index) and 0 or 13 end,
          visible = function() return not first_shown(s_index) end,
          ui.Rect { x = 6, y = 6, width = W - 12, height = 1, color = tokens.color("window_fg", 0.15) } }, part)
      end
      ui.reparent(holder, part)
      section_parts[s_index], section_holders[s_index] = part, holder
      built_parts[#built_parts + 1] = part
      ui.reparent(part, parts)
    end
  end
  end
  build()
  ui.reparent(ui.Item { width = 1, height = 10 }, column)
  slots.placeholder = ui.Item { id = sid("placeholder"), width = W,
    height = function() return math.max(120, Hn() - TOP - 8) end,
    visible = function() held_rev:get() return st.count == 0 and held.placeholder ~= nil end, held.placeholder }
  ui.reparent(slots.placeholder, column)
  if held.placeholder then held.placeholder.anchors = { center_in = true } end
  local scroller, flick = widgets.scrolled_window { id = sid("scroll"), y = TOP, width = W, height = function() return Hn() - TOP end, clip = true,
    variant = "undershoot_top undershoot_bottom", scroll_policy_x = "never", column }
  local expanded_view = ui.Item { width = W, height = H, clip = true,
    opacity = function() return st.collapsed and 0 or 1 end,
    visible = function() return not st.collapsed end,
    behavior = { opacity = { duration = 160 } },
    scroller }

  -- Collapsed: the icons only, one list built lazily on first collapse.
  local rail_view = ui.Item { width = RAIL, height = H, clip = true,
    visible = function() return st.collapsed end }
  local rail_built = false
  local function ensure_rail()
    if rail_built then return end
    rail_built = true
    local function all() local _ = st.shown return flat end
    local rail = selection.make("sidebar_list", { id = sid("rail"), accessible_name = spec.accessible_name or "Sections",
      y = TOP, items = all, item_width = RAIL, item_height = ROW, gap = 2, orientation = "vertical",
      item_id = function(_, item) return sid("rail-" .. key_of(item)) end, plate = true,
      current = function()
        for i, item in ipairs(all()) do if key_of(item) == st.current then return i end end
        return 0
      end,
      on_current_changed = function(i) local list = all() if list[i] then choose(key_of(list[i])) end end,
      delegate = function(_, item, s) return entry(item, s, true) end })
    ui.reparent(rail, rail_view)
  end
  if st.collapsed then ensure_rail() end
  morf.effect("kit.sidebar.rail." .. tostring(rail_view), function()
    if st.collapsed and not rail_built then
      require("lib.kit.props").untracked(ensure_rail)
    end
  end, { owner = rail_view })

  local toggle = spec.toggle ~= false and widgets.button { id = sid("toggle"), accessible_name = "Collapse sidebar", width = 34, height = 34,
    variant = "flat", icon = "side_navigation",
    -- At the start: (RAIL - 36) / 2 is its margin in the rail as well.
    anchors = { left = true, left_margin = math.floor((RAIL - 36) / 2) }, y = 4,
    on_clicked = function() collapse(not st.collapsed) end } or nil
  local title = spec.title and widgets.label { anchors = { left = true, left_margin = 54 }, y = 10, height = 24,
    variant = "heading",
    text = spec.title,
    visible = function() return not st.collapsed end } or nil

  -- The arrows past a section's end go on into the next (the archetype's
  -- walk), and focus with them.
  local function walk(name)
    return function()
      if not side.key(name) then return false end
      local list = lists[section_of[side.t.cursor]]
      if list then morf.focus.set(list, true) end
      return true
    end
  end
  local root_props = { id = id, height = H, clip = true, anchor, stash,
    shortcuts = { Down = walk("Down"), Up = walk("Up"), Home = walk("Home"), End = walk("End") },
    width = function() return st.collapsed and RAIL or W end,
    behavior = { width = { duration = 220, easing = "out_cubic" } },
    accessible_role = "navigation", accessible_name = spec.accessible_name or "Sidebar" }
  if spec.background == true then
    root_props[#root_props + 1] = ui.Rect { anchors = { fill = true }, radius = spec.radius or 0,
      color = tokens.color("sidebar_bg") }
  end
  root_props[#root_props + 1] = expanded_view
  root_props[#root_props + 1] = rail_view
  root = ui.Item(root_props)
  if toggle then ui.reparent(toggle, root) end
  if title then ui.reparent(title, root) end
  for _, k in ipairs { "x", "y", "anchors", "visible", "z" } do if spec[k] ~= nil then root[k] = spec[k] end end
  if type(spec.current) == "function" then
    morf.effect("kit.sidebar.current." .. tostring(root), function()
      local v = spec.current()
      if v ~= nil then set_current(tostring(v)) end
    end, { owner = root })
  elseif spec.current ~= nil then
    set_current(tostring(spec.current))
  elseif first and not page_mode then
    set_current(first)
  end
  if type(spec.collapsed) == "function" then
    morf.effect("kit.sidebar.collapsed." .. tostring(root), function() st.collapsed = spec.collapsed() == true end,
      { owner = root })
  end
  -- Keeps the selected item inside the visible viewport when `current` moves.
  local function reveal_current()
    if not flick or st.collapsed then return end
    local key = st.current
    local idx = index_of[key]
    if not idx then return end
    local s_idx = section_of[idx]
    local list = shown[s_idx] or {}
    local local_i
    for i, it in ipairs(list) do if key_of(it) == key then local_i = i break end end
    if not local_i then return end
    local rh = row_height(sections[s_idx])
    local top
    local part, holder = section_parts[s_idx], section_holders[s_idx]
    local col_y = column.layout_y
    if part and holder and col_y ~= nil and holder.layout_y ~= nil and (s_idx == 1 or holder.layout_y > col_y) then
      top = (holder.layout_y - col_y) + (local_i - 1) * (rh + 2)
    else
      top = 6 + (slots.prefix and (slots.prefix.layout_height or 0) or 0)
      for s = 1, s_idx do
        local items = shown[s] or {}
        if #items > 0 then
          local sec = sections[s]
          local titled = (sec.title or "") ~= ""
          if titled and sec.collapsible then top = top + HEAD
          elseif titled then top = top + (first_shown(s) and 0 or 12) + 29
          elseif s > 1 and not first_shown(s) then top = top + 13 end
          if s < s_idx then
            if not (titled and sec.collapsible and folds[s] and not folds[s].expanded) then
              top = top + #items * (row_height(sec) + 2)
            end
          else
            top = top + (local_i - 1) * (rh + 2)
          end
        end
      end
    end
    local room = math.max(1, Hn() - TOP)
    local max_y = math.max(0, (column.layout_height or 0) - room)
    local now = flick.content_y or 0
    if top < now then flick.content_y = math.max(0, math.min(max_y, top - 6))
    elseif top + rh > now + room then flick.content_y = math.max(0, math.min(max_y, top + rh - room + 6)) end
  end
  local last_revealed
  morf.effect("kit.sidebar.follow." .. tostring(root), function()
    local key = st.current
    local _ = st.collapsed
    if key == "" or key == last_revealed then return end
    last_revealed = key
    require("lib.kit.props").untracked(reveal_current)
  end, { owner = root })
  local last_rev, last_sig = revisions, nil
  local first_shown_run = true
  morf.effect("kit.sidebar.shown." .. tostring(root), function()
    local rev = revision:get()
    gather()
    local recs = records()
    local sig_parts = {}
    for i, item in ipairs(flat) do
      sig_parts[i] = key_of(item) .. (recs[i].enabled and ":1:" or ":0:") .. recs[i].section
    end
    local sig = table.concat(sig_parts, "\0")
    if first_shown_run then
      first_shown_run = false
      last_rev, last_sig = rev, sig
      return
    end
    if rev == last_rev and sig == last_sig then return end
    last_rev, last_sig = rev, sig
    side.configure("items", recs)
    st.count = #flat
    shown_count = shown_count + 1
    st.shown = shown_count
    side.configure("selected", index_of[current_key] or 0)
  end, { owner = root })
  handle = handle or {}
  handle.node, handle.t = root, side.t
  for _, section in ipairs(sections) do section.sidebar = handle end
  function handle.select(key) choose(tostring(key)) end
  function handle.select_index(i) local item = flat[i] if item then choose(key_of(item)) end end
  function handle.selected() return index_of[st.current] or 0 end
  function handle.selected_item() return flat[index_of[st.current] or 0] end
  function handle.items() return flat end
  function handle.activate(key) activate(tostring(key)) end
  function handle.current() return st.current end
  function handle.collapse(on) collapse(on) end
  function handle.collapsed() return st.collapsed end
  function handle.expanded(index) return folds[index] and folds[index].expanded or false end
  -- AdwSidebar's sections and items, changed in place.
  local function restructure() build() bump() end
  function handle.insert(section, position)
    local n = #sections
    position = (position == nil or position < 1 or position > n + 1) and n + 1 or position
    table.insert(sections, position, section)
    section.sidebar = handle
    restructure()
  end
  function handle.append(section) handle.insert(section) end
  function handle.prepend(section) handle.insert(section, 1) end
  function handle.remove(section)
    for i, s in ipairs(sections) do
      if s == section then
        keep(section.suffix)
        for _, item in ipairs(section.items or {}) do keep(item.prefix) keep(item.suffix) keep(item.icon_paintable) end
        table.remove(sections, i)
        section.sidebar = nil
        break
      end
    end
    restructure()
  end
  function handle.remove_all() for i = #sections, 1, -1 do sections[i].sidebar = nil sections[i] = nil end restructure() end
  function handle.get_section(i) return sections[i] end
  function handle.get_sections() return sections end
  function handle.get_item(i) return flat[i] end
  handle.get_items = handle.items
  handle.get_selected = handle.selected
  handle.set_selected = handle.select_index
  handle.get_selected_item = handle.selected_item
  function handle.set_filter(fn) filter = fn bump() end
  function handle.get_filter() return filter end
  function handle.setup_drop_target(keys) drop_keys = keys build() bump() end
  function handle.get_mode() return spec.mode or "sidebar" end
  function handle.set_mode(mode)
    spec.mode = mode
    page_mode = mode == "page"
    side.configure("mode", mode or "sidebar")
    restructure()
  end
  for _, k in ipairs { "menu_model", "drop_preload" } do
    handle["get_" .. k] = function() return spec[k] end
    handle["set_" .. k] = function(v)
      local had = spec[k] ~= nil
      spec[k] = v
      if k == "menu_model" and (v ~= nil) ~= had then restructure() end
    end
  end
  for _, name in ipairs { "prefix", "suffix", "placeholder" } do
    handle["get_" .. name] = function() return held[name] end
    handle["set_" .. name] = function(node)
      local old = held[name]
      if old and old ~= node then ui.reparent(old, stash) end
      held[name] = node
      if node then
        if name == "placeholder" then node.anchors = { center_in = true } end
        ui.reparent(node, slots[name])
      end
      held_revs = held_revs + 1
      held_rev:set(held_revs)
    end
  end
  handle.relayout = restructure
  return root, handle
end

return M
