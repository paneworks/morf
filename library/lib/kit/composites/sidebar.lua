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
--       on_changed = function(key, item) end,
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

local function get(v) if type(v) == "function" then return v() end return v end

return function(spec)
  spec = spec or {}
  local id = spec.id
  local W, H = spec.width or 240, spec.height or 340
  -- The height may be a binding (a window's, as it resizes).
  local Hn = function() return get(H) end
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
  local function gather()
    flat, index_of, section_of, shown = {}, {}, {}, {}
    for s_index, section in ipairs(sections) do
      shown[s_index] = {}
      for _, item in ipairs(section.items or {}) do
        if get(item.visible) ~= false and (not spec.filter or spec.filter(item) ~= false) then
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
  local st = morf.state { current = "", collapsed = get(spec.collapsed) == true, shown = 0, count = #flat }
  local current_key, shown_count = "", 0
  local anchor = ui.Item {}
  local function records()
    local out = {}
    for i, item in ipairs(flat) do out[i] = { section = section_of[i], enabled = get(item.enabled) ~= false } end
    return out
  end
  local side = control.headless("Sidebar", { owner = anchor, mode = spec.mode or "sidebar", items = records(),
    on_selected = function(i)
      local item = flat[i]
      current_key = item and key_of(item) or ""
      st.current = current_key
      if item and spec.on_changed then spec.on_changed(key_of(item), item) end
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

  -- One entry's look: icon, title and subtitle, suffix, badge. The wash
  -- over the skin's plate: 7% hovered, 16% pressed; 3% and 9% more on the
  -- chosen one.
  local function entry(item, s, rail)
    local width = rail and RAIL or W - 12
    local look = ui.Item { anchors = { fill = true },
      opacity = function() return get(item.enabled) == false and 0.5 or 1 end,
      ui.Rect { anchors = { fill = true }, radius = tokens.shape("button_radius") or 9,
        color = function()
          local c = tokens.color("window_fg")()
          local a = (s.down() and (s.current() and 0.09 or 0.16)) or (s.hovered() and (s.current() and 0.03 or 0.07)) or 0
          return c:alpha((c.a or 1) * a)
        end, behavior = { color = { duration = 120 } } } }
    local ink = tokens.color("window_fg")
    local icon = icon_of(item)
    if icon then
      ui.reparent(widgets.image { icon = icon, pixel_size = 16, color = ink,
        anchors = rail and { center_in = true } or { left = true, left_margin = 14, vertical_center = true } }, look)
    end
    local badge = item.badge
    local function has_badge()
      local v = get(badge)
      return v ~= nil and v ~= false and v ~= 0 and v ~= ""
    end
    local suffix = not rail and item.suffix and (type(item.suffix) == "function" and item.suffix() or item.suffix) or nil
    local tail = (page_mode and 34 or 14) + (suffix and ((suffix.width or 24) + 12) or 0) + (badge ~= nil and 30 or 0)
    if not rail then
      local x = icon and 42 or 14
      local words = ui.Column { anchors = { left = true, left_margin = x, vertical_center = true }, gap = 0,
        widgets.label { width = width - x - tail, elide = "right", text = title_of(item),
          use_underline = item.use_underline, color = ink } }
      if item.subtitle then
        ui.reparent(widgets.label { width = width - x - tail, elide = "right", text = item.subtitle,
          variant = "caption", color = tokens.color("window_fg", 0.55) }, words)
      end
      ui.reparent(words, look)
    end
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
      ui.reparent(ui.Rect { x = RAIL / 2 + 2, y = 4, width = 7, height = 7, radius = 3.5,
        color = tokens.color("error_bg"), visible = has_badge }, look)
    elseif badge ~= nil then
      local count = widgets.label { anchors = { center_in = true }, variant = "caption_heading",
        color = tokens.color("accent_fg"), text = function() return tostring(get(badge) or "") end }
      ui.reparent(ui.Rect { anchors = { right = true, right_margin = 10, vertical_center = true }, height = 18,
        radius = 9, color = tokens.color("accent_bg"), visible = has_badge,
        width = function() return math.max(18, (count.layout_width or 0) + 10) end, count }, look)
    end
    return look
  end

  -- Expanded: a list per section under its heading, separator or fold.
  local column = ui.Column { gap = 0, width = W, ui.Item { width = 1, height = 6 } }
  local folds, lists = {}, {}
  local function items_of(s_index) local _ = st.shown return shown[s_index] or {} end
  local function first_shown(s_index)
    for i = 1, s_index - 1 do if #items_of(i) > 0 then return false end end
    return true
  end
  for s_index, section in ipairs(sections) do
    local function items() return items_of(s_index) end
    local list = selection.make("sidebar_list", { id = sid("list-" .. s_index), accessible_name = section.title,
      x = 6, items = items, item_width = W - 12, item_height = ROW, gap = 2, orientation = "vertical",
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
    local holder = ui.Item { width = W, height = function() return #items() * (ROW + 2) end, list }
    local titled = (section.title or "") ~= ""
    if titled and section.collapsible then
      local fold, t = widgets.expander { id = sid("section-" .. s_index), title = section.title,
        width = W, header_height = HEAD, expanded = section.expanded ~= false, content = holder,
        on_toggled = section.on_toggled, visible = any }
      folds[s_index] = t
      ui.reparent(fold, column)
    else
      folds[s_index] = { expanded = true }
      local part = ui.Column { id = sid("section-" .. s_index), gap = 0, width = W, visible = any }
      if titled then
        local top = function() return first_shown(s_index) and 0 or 12 end
        ui.reparent(ui.Item { width = W, height = function() return top() + 29 end,
          widgets.label { x = 12, y = top, width = W - 24, elide = "right", text = section.title, variant = "heading",
            accessible_role = "heading", color = tokens.color("window_fg") } }, part)
      elseif s_index > 1 then
        ui.reparent(ui.Item { width = W, height = function() return first_shown(s_index) and 0 or 13 end,
          visible = function() return not first_shown(s_index) end,
          ui.Rect { x = 6, y = 6, width = W - 12, height = 1, color = tokens.color("window_fg", 0.15) } }, part)
      end
      ui.reparent(holder, part)
      ui.reparent(part, column)
    end
  end
  ui.reparent(ui.Item { width = 1, height = 2 }, column)
  if spec.placeholder then
    local hold = spec.placeholder
    ui.reparent(ui.Item { id = sid("placeholder"), width = W, height = function() return math.max(120, Hn() - TOP - 8) end,
      visible = function() return st.count == 0 end, hold }, column)
    if hold.anchors == nil then hold.anchors = { center_in = true } end
  end
  local scroller = widgets.scrolled_window { id = sid("scroll"), y = TOP, width = W, height = function() return Hn() - TOP end, clip = true,
    scroll_policy_x = "never", column }
  local expanded_view = ui.Item { width = W, height = H, clip = true,
    opacity = function() return st.collapsed and 0 or 1 end,
    visible = function() return not st.collapsed end,
    behavior = { opacity = { duration = 160 } },
    scroller }

  -- Collapsed: the icons only, one list.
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
  local rail_view = ui.Item { width = RAIL, height = H, clip = true,
    visible = function() return st.collapsed end, rail }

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
  local root = ui.Item { id = id, height = H, clip = true, anchor,
    shortcuts = { Down = walk("Down"), Up = walk("Up"), Home = walk("Home"), End = walk("End") },
    width = function() return st.collapsed and RAIL or W end,
    behavior = { width = { duration = 220, easing = "out_cubic" } },
    accessible_role = "navigation", accessible_name = spec.accessible_name or "Sidebar",
    ui.Rect { anchors = { fill = true }, radius = 14, color = tokens.color("sidebar_bg") },
    expanded_view, rail_view }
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
  -- Shown again when an item's `visible` or `enabled`, or what the filter
  -- reads, changes.
  morf.effect("kit.sidebar.shown." .. tostring(root), function()
    gather()
    local recs = records()
    side.configure("items", recs)
    st.count = #flat
    shown_count = shown_count + 1
    st.shown = shown_count
    side.configure("selected", index_of[current_key] or 0)
  end, { owner = root })
  local handle = { node = root, t = side.t }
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
  return root, handle
end
