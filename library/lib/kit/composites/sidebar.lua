-- AdwSidebar (composite: Selection items + Disclosure sections).
--
--     local node, side = composites.sidebar {
--       id = "nav", width = 240, height = 340,
--       sections = {
--         { title = "Library", items = {
--           { key = "inbox", label = "Inbox", icon = "inbox", badge = 4 },   -- badge: a count, a word or a binding
--           { key = "sent", label = "Sent", icon = "send" } } },
--         { title = "Labels", expanded = false, items = { ... } },
--       },
--       current = "inbox",                     -- a key, or a binding
--       on_changed = function(key, item) end,
--       mode = "sidebar",                      -- or "page": rows that activate, nothing kept chosen
--       on_activated = function(key, item) end,
--       collapsed = false,                     -- icon-only; a binding, or the toggle's
--       on_collapsed = function(collapsed) end,
--       toggle = false,                        -- no fold toggle, and no row for it
--     }
--     side.select("sent") ; side.collapse(true) ; side.current() ; side.expanded(2)
--
-- Each titled section is an `expander` (a Disclosure: a press,
-- Space or Return folds it, Left and Right close and open; an untitled
-- one, as AdwSidebarSection's, has no header and stays open) holding a
-- `sidebar_list` (a Selection: the arrows walk it, typing jumps, a press
-- chooses). An item is its icon, label and badge; `enabled = false` dims
-- it past choosing, `visible = false` leaves it out. Which item is chosen,
-- and the arrows' walk across the sections, are morf-kit's Sidebar
-- archetype's (sidebar.rs). The toggle at the top
-- folds the whole sidebar to its icons -- one list of every item -- and
-- back, the width easing
-- between. Ids: `<id>-toggle`, `<id>-section-<s>`, `<id>-list-<s>`,
-- `<id>-item-<key>`, `<id>-rail`, `<id>-rail-<key>`.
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
  local ROW = spec.item_height or 38
  local HEAD = spec.header_height or 32
  local TOP = (spec.toggle == false and not spec.title) and 0 or 44
  local sections = spec.sections or {}
  local function sid(suffix) return id and (id .. "-" .. suffix) or nil end
  local function key_of(item) return tostring(item.key or item.label) end

  -- Every item shown, in order across the sections: the archetype's list.
  local flat, index_of, section_of, shown = {}, {}, {}, {}
  for s_index, section in ipairs(sections) do
    shown[s_index] = {}
    for _, item in ipairs(section.items or {}) do
      if item.visible ~= false then
        local list = shown[s_index]
        list[#list + 1] = item
        flat[#flat + 1] = item
        index_of[key_of(item)], section_of[#flat] = #flat, s_index
      end
    end
  end
  local first = flat[1] and key_of(flat[1])
  local page_mode = spec.mode == "page"
  local st = morf.state { current = "", collapsed = get(spec.collapsed) == true }
  local anchor = ui.Item {}
  local records = {}
  for i, item in ipairs(flat) do records[i] = { section = section_of[i], enabled = item.enabled ~= false } end
  local side = control.headless("Sidebar", { owner = anchor, mode = spec.mode or "sidebar", items = records,
    on_selected = function(i)
      local item = flat[i]
      st.current = item and key_of(item) or ""
      if item and spec.on_changed then spec.on_changed(key_of(item), item) end
    end,
    on_activated = function(i)
      local item = flat[i]
      if item and spec.on_activated then spec.on_activated(key_of(item), item) end
    end })
  -- Chosen without telling: the configuration's own choice.
  local function set_current(key)
    st.current = key or ""
    side.configure("selected", index_of[st.current] or 0)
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

  -- One entry's look: icon, label, badge.
  local function entry(item, s, rail)
    local width = rail and RAIL or W - 8
    local look = ui.Item { anchors = { fill = true }, opacity = item.enabled == false and 0.5 or 1,
      ui.Rect { anchors = { fill = true }, radius = tokens.shape("button_radius") or 9,
        color = function()
          local c = tokens.color("window_fg")()
          return c:alpha((c.a or 1) * (s.hovered() and (s.current() and 0.03 or 0.07) or 0))
        end, behavior = { color = { duration = 120 } } } }
    local ink = tokens.color("window_fg")
    if item.icon then
      ui.reparent(widgets.image { icon = item.icon, pixel_size = 20, color = ink,
        anchors = rail and { center_in = true } or { left = true, left_margin = 12, vertical_center = true } }, look)
    end
    local badge = item.badge
    local function has_badge()
      local v = get(badge)
      return v ~= nil and v ~= false and v ~= 0 and v ~= ""
    end
    if not rail then
      local x = item.icon and 44 or 14
      ui.reparent(widgets.label { anchors = { left = true, left_margin = x, vertical_center = true },
        width = width - x - 44, elide = "right", text = item.label or key_of(item),
        color = tokens.color("window_fg") },
        look)
    end
    if page_mode and not rail then
      ui.reparent(widgets.image { icon = "chevron_right", pixel_size = 16, color = tokens.color("window_fg", 0.55),
        anchors = { right = true, right_margin = 12, vertical_center = true } }, look)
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

  -- Expanded: a folding section each.
  local column = ui.Column { gap = 4, width = W }
  local folds, lists = {}, {}
  for s_index, section in ipairs(sections) do
    local items = shown[s_index]
    local list = selection.make("sidebar_list", { id = sid("list-" .. s_index), accessible_name = section.title,
      x = 4, items = items, item_width = W - 8, item_height = ROW, gap = 2, orientation = "vertical",
      item_id = function(_, item) return sid("item-" .. key_of(item)) end, plate = true,
      current = function()
        for i, item in ipairs(items) do if key_of(item) == st.current then return i end end
        return 0
      end,
      on_current_changed = function(i) if items[i] then choose(key_of(items[i])) end end,
      on_activated = function(i) if items[i] then activate(key_of(items[i])) end end,
      delegate = function(_, item, s) return entry(item, s, false) end })
    lists[s_index] = list
    local holder = ui.Item { width = W, height = #items * (ROW + 2) + 4, list }
    if (section.title or "") == "" then
      holder.id = sid("section-" .. s_index)
      folds[s_index] = { expanded = true }
      ui.reparent(holder, column)
    else
      local fold, t = widgets.expander { id = sid("section-" .. s_index), title = section.title,
        width = W, header_height = HEAD, expanded = section.expanded ~= false, content = holder,
        on_toggled = section.on_toggled }
      folds[s_index] = t
      ui.reparent(fold, column)
    end
  end
  local scroller = widgets.scrolled_window { id = sid("scroll"), y = TOP, width = W, height = function() return Hn() - TOP end, clip = true,
    scroll_policy_x = "never", column }
  local expanded_view = ui.Item { width = W, height = H, clip = true,
    opacity = function() return st.collapsed and 0 or 1 end,
    visible = function() return not st.collapsed end,
    behavior = { opacity = { duration = 160 } },
    scroller }

  -- Collapsed: the icons only, one list.
  local all = flat
  local rail = selection.make("sidebar_list", { id = sid("rail"), accessible_name = spec.accessible_name or "Sections",
    y = TOP, items = all, item_width = RAIL, item_height = ROW, gap = 2, orientation = "vertical",
    item_id = function(_, item) return sid("rail-" .. key_of(item)) end, plate = true,
    current = function()
      for i, item in ipairs(all) do if key_of(item) == st.current then return i end end
      return 0
    end,
    on_current_changed = function(i) if all[i] then choose(key_of(all[i])) end end,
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
  local handle = { node = root, t = side.t }
  function handle.select(key) choose(tostring(key)) end
  function handle.activate(key) activate(tostring(key)) end
  function handle.current() return st.current end
  function handle.collapse(on) collapse(on) end
  function handle.collapsed() return st.collapsed end
  function handle.expanded(index) return folds[index] and folds[index].expanded or false end
  return root, handle
end
