-- AdwTabView and AdwTabPage over morf-kit's Tabs archetype (tabs.rs): the
-- pages in order -- pinned ones first, a reorder kept within its part --
-- one shown, closing asked about before it happens, pages moved between
-- views, and AdwTabViewShortcuts. What a tab bar, a tab overview and a tab
-- button (lib.kit.composites) draw.
--
--     local node, view = require("lib.kit.archetypes.tabs").tab_view {
--       id = "docs", width = 520, height = 300,
--       tabs = { { title = "Notes", icon = "description", content = build_notes, pinned = false,
--         tooltip = "", indicator_icon = nil, indicator_activatable = false, loading = false,
--         needs_attention = false, keyword = "", closable = true }, ... },
--       current = 1, shortcuts = "all",                               -- or a list of names
--       on_add = function(n) return { title = "Tab " .. n } end,      -- the new tab (nil: none)
--       on_changed = function(index, page) end,
--       on_close_page = function(page) return true end,  -- true closes, false keeps, nil waits
--       on_closed = function(page) end, on_reordered = function(titles) end,
--       on_indicator_activated = function(page) end,
--       on_create_window = function() return other_view end,
--       on_page_attached = function(page, position) end, on_page_detached = function(page, position) end,
--       on_page_reordered = function(page, position) end, default_icon = "tab",
--       menu_model = { { label = "Pin", on_clicked = function(page) end } }, on_setup_menu = function(page) end,
--     }
--     view.add { title = "More" } ; view.close(2) ; view.select(1) ; view.move(1, 1)
--     view.close_page_finish(page, true) ; view.set_page_pinned(page, true)
--     view.transfer_page(page, other_view, 1) ; view.create_window(page)
--     local token = tabs.carry(view, page) ; local from, page = tabs.claim(token)
--
-- A page's `content` is a node or a builder `function(width, height)`,
-- built when first shown and kept -- moved with the page to another view.
-- `page.set(field, value)` changes a page's title, icon, indicator,
-- loading, needs_attention or tooltip as it shows. `view.tabs()` (a
-- binding follows it) lists the pages; `view.current()`, `view.count()`,
-- `view.n_pinned_pages()`, `view.titles()`, `view.needs_attention()`,
-- `view.is_transferring_page()`, `view.open_menu(page, anchor)`.
-- Ctrl+T adds a tab and Ctrl+W closes the current one. Ids: `<id>`,
-- `<id>-page-<i>`.
local ui = require("morf.ui")
local control = require("lib.kit.control")

local M = {}
M.shortcuts = { "control_tab", "control_shift_tab", "control_page_up", "control_page_down", "control_home",
  "control_end", "control_shift_page_up", "control_shift_page_down", "control_shift_home", "control_shift_end",
  "alt_digits", "alt_zero" }

local serial = 0

--- The type a tab bar's drag carries: a token naming a page on its way
--- between views.
M.MIME = "application/x-morf-tab"
local carried, carries = {}, 0

--- A token for `page` of `view`, held until claimed.
function M.carry(view, page)
  carries = carries + 1
  local token = "morf-tab:" .. carries
  carried[token] = { view = view, page = page }
  return token
end

--- The view and page `token` names, once: a second claim finds nothing.
function M.claim(token)
  local entry = carried[token]
  carried[token] = nil
  if entry then return entry.view, entry.page end
end

--- AdwTabPage: a page record for a tab view.
function M.tab_page(spec)
  local page = {}
  for k, v in pairs(type(spec) == "table" and spec or { title = tostring(spec) }) do page[k] = v end
  serial = serial + 1
  page.key = page.key or ("tab" .. serial)
  page.title = page.title or page.label or ("Tab " .. serial)
  return page
end

local function keys_of(encoded)
  local out = {}
  if type(encoded) == "table" then return encoded end
  for key in tostring(encoded or ""):gmatch("[^,]+") do out[#out + 1] = key end
  return out
end

function M.tab_view(spec)
  spec = spec or {}
  local navigation = require("lib.kit.archetypes.navigation")
  local W, H = spec.width or 520, spec.height or 300
  local id = spec.id
  local function sid(suffix) return id and (id .. "-" .. suffix) or nil end
  serial = serial + 1
  local revision = morf.signal("kit.tabs.revision." .. serial, 0)
  -- The order as last seen, so a page gone or moved can say where it was.
  local seen, order_now, revisions = {}, nil, 0
  local function touch()
    seen = {}
    if order_now then for i, key in ipairs(order_now()) do seen[i] = key end end
    revisions = revisions + 1
    revision:set(revisions)
  end
  local function seen_at(key) for i, k in ipairs(seen) do if k == key then return i end end end
  local records, builders = {}, {}
  local view = {}
  local model
  local anchor = ui.Item {}

  local function ordered()
    revision:get()
    local out = {}
    for i, key in ipairs(keys_of(model.t.pages)) do out[i] = records[key] end
    return out
  end
  local function index_of(page)
    for i, key in ipairs(keys_of(model.t.pages)) do if key == page.key then return i end end
  end
  local function builder(page)
    builders[page.key] = function()
      if not page.built then
        local content = page.content
        if type(content) == "function" then content = content(W, H) end
        page.built = content or false
      end
      local holder = ui.Item { id = sid("page-" .. (index_of(page) or 0)), width = W, height = H }
      if page.built then ui.reparent(page.built, holder) end
      page.holder = holder
      return holder
    end
  end
  local function adopt(tab, how, position, parent)
    local page = (type(tab) == "table" and tab.key and records[tab.key] == nil and tab.set) and tab or M.tab_page(tab)
    records[page.key] = page
    page.view = view
    function page.set(field, value)
      page[field] = value
      if field == "pinned" then model.send("pin", page.key, value == true) end
      if field == "needs_attention" then model.send("attention", page.key, value == true) end
      touch()
    end
    builder(page)
    function page.invalidate_thumbnail() view.invalidate_thumbnails() end
    -- AdwTabPage's properties, read and set (a set shows at once).
    for _, field in ipairs { "title", "tooltip", "icon", "loading", "indicator_icon", "indicator_tooltip",
      "indicator_activatable", "needs_attention", "keyword", "thumbnail_xalign", "thumbnail_yalign" } do
      page["get_" .. field] = function() return page[field] end
      page["set_" .. field] = function(v) page.set(field, v) end
    end
    function page.get_child() return view.content_of(page) end
    function page.get_parent() return parent and records[parent.key] or nil end
    function page.get_pinned() return page.pinned == true end
    function page.get_selected() return view.selected_page() == page end
    -- AdwTabPage's live_thumbnail: the overview draws every page live, so
    -- this is kept for what reads it.
    function page.get_live_thumbnail() return page.live_thumbnail == true end
    function page.set_live_thumbnail(on) page.live_thumbnail = on == true end
    local p = parent and parent.key or ""
    if how == "insert" then model.send("insert", page.key, position, page.pinned == true, p)
    else model.send(how, page.key, page.pinned == true, p) end
    if page.needs_attention then model.send("attention", page.key, true) end
    touch()
    if spec.on_page_attached then spec.on_page_attached(page, index_of(page)) end
    return page
  end
  local function forget(key)
    local page = records[key]
    local was = seen_at(key)
    records[key], builders[key] = nil, nil
    touch()
    if page and spec.on_page_detached then spec.on_page_detached(page, was) end
    return page
  end

  local settings = { owner = anchor, shortcuts = spec.shortcuts, confirm_close = spec.on_close_page ~= nil }
  local nav, ready
  settings.on_selected = function(key)
    if nav then nav.go(key) end
    if ready and spec.on_changed then spec.on_changed(index_of(records[key]) or 0, records[key]) end
  end
  settings.on_close_page = function(key)
    if not spec.on_close_page then return end
    local answer = spec.on_close_page(records[key])
    if answer ~= nil then model.send("close_finish", key, answer == true) end
  end
  settings.on_closed = function(key)
    local page = forget(key)
    if page and spec.on_closed then spec.on_closed(page) end
  end
  settings.on_reordered = function(key, position)
    touch()
    if key and records[key] and spec.on_page_reordered then spec.on_page_reordered(records[key], position) end
    if spec.on_reordered then
      local titles = {}
      for i, page in ipairs(ordered()) do titles[i] = page.title end
      spec.on_reordered(titles)
    end
  end
  model = control.headless("Tabs", settings)
  order_now = function() return keys_of(model.t.pages) end
  local t = model.t
  view.t = t

  for _, tab in ipairs(spec.tabs or {}) do adopt(tab, "append") end
  if spec.current and spec.current >= 1 then model.send("select", spec.current) end

  function view.tabs() return ordered() end
  view.pages = view.tabs
  function view.add(tab)
    local made = tab or (spec.on_add and spec.on_add(t.n_pages + 1)) or { title = "New tab" }
    local page = adopt(made, "append")
    model.send("select_key", page.key)
    return page
  end
  function view.append(tab) return adopt(tab, "append") end
  function view.prepend(tab) return adopt(tab, "prepend") end
  function view.insert(tab, position) return adopt(tab, "insert", position) end
  function view.add_page(tab, parent) return adopt(tab, "append", nil, parent) end
  function view.append_pinned(tab) tab = M.tab_page(tab) tab.pinned = true return adopt(tab, "append") end
  function view.prepend_pinned(tab) tab = M.tab_page(tab) tab.pinned = true return adopt(tab, "prepend") end
  --- A pinned page at `position` (from 1), within the pinned part.
  function view.insert_pinned(tab, position)
    tab = M.tab_page(tab)
    tab.pinned = true
    return adopt(tab, "insert", math.max(1, math.min(position or 1, (t.n_pinned_pages or 0) + 1)))
  end
  function view.select_next_page()
    local n = t.n_pages or 0
    if (t.selected or 0) >= n then return false end
    model.send("select", t.selected + 1)
    return true
  end
  function view.select_previous_page()
    if (t.selected or 0) <= 1 then return false end
    model.send("select", t.selected - 1)
    return true
  end
  --- AdwTabViewShortcuts by name (`control_tab`, `alt_digits`, ...), on or off.
  local function shortcut_set(names, on)
    local now = {}
    for _, name in ipairs(type(t.shortcuts) == "table" and t.shortcuts or keys_of(t.shortcuts)) do now[name] = true end
    for _, name in ipairs(type(names) == "table" and names or { names }) do
      if name == "all_shortcuts" then for _, all in ipairs(M.shortcuts) do now[all] = on or nil end
      else now[name] = on or nil end
    end
    local list = {}
    for _, name in ipairs(M.shortcuts) do if now[name] then list[#list + 1] = name end end
    model.configure("shortcuts", list)
  end
  function view.add_shortcuts(names) shortcut_set(names, true) end
  function view.remove_shortcuts(names) shortcut_set(names, false) end
  function view.get_shortcuts() return t.shortcuts end
  --- A page's content, built if it was not: what a thumbnail shows.
  function view.content_of(page)
    if page.built == nil then
      local content = page.content
      if type(content) == "function" then content = content(W, H) end
      page.built = content or false
      if page.built then ui.reparent(page.built, page.holder or anchor) end
    end
    return page.built or nil
  end
  --- Gives `page`'s content back to its place once a thumbnail is done.
  function view.restore(page)
    if page.built then ui.reparent(page.built, page.holder or anchor) end
  end
  local thumbs = morf.signal("kit.tabs.thumbnails." .. serial, 0)
  local thumb_count = 0
  function view.invalidate_thumbnails() thumb_count = thumb_count + 1 thumbs:set(thumb_count) end
  function view.thumbnails_changed() return thumbs:get() end
  view.width, view.height = W, H
  local function key_at(index) return keys_of(t.pages)[index or t.selected] end
  function view.close(index)
    local key = key_at(index)
    local page = key and records[key]
    if not page or page.closable == false then return end
    model.send("close", key)
  end
  function view.close_page(page) model.send("close", page.key) end
  function view.close_page_finish(page, confirm) model.send("close_finish", page.key, confirm ~= false) end
  function view.close_other_pages(page) model.send("close_other", page.key) end
  function view.close_pages_before(page) model.send("close_before", page.key) end
  function view.close_pages_after(page) model.send("close_after", page.key) end
  function view.select(index) model.send("select", index) end
  function view.set_selected_page(page) model.send("select_key", page.key) end
  function view.selected_page() return records[t.selected_key] end
  function view.move(index, step)
    local key = key_at(index)
    if key then model.send("reorder", key, index + step) end
  end
  function view.reorder_page(page, position) return model.send("reorder", page.key, position).handled end
  -- A step, or to the end of its part (pinned pages, or the rest).
  local function part(page)
    local pinned = t.n_pinned_pages or 0
    if page.pinned == true then return 1, pinned end
    return pinned + 1, t.n_pages or 0
  end
  function view.reorder_forward(page)
    local i, _, last = index_of(page), part(page)
    return i ~= nil and i < last and view.reorder_page(page, i + 1)
  end
  function view.reorder_backward(page)
    local i, first = index_of(page), part(page)
    return i ~= nil and i > first and view.reorder_page(page, i - 1)
  end
  function view.reorder_first(page)
    local i, first = index_of(page), part(page)
    return i ~= nil and i ~= first and view.reorder_page(page, first)
  end
  function view.reorder_last(page)
    local i, _, last = index_of(page), part(page)
    return i ~= nil and i ~= last and view.reorder_page(page, last)
  end
  for _, how in ipairs { "forward", "backward", "first", "last" } do
    view["reorder_" .. how] = function(page) return model.send("reorder_" .. how, page.key).handled end
  end
  function view.set_page_pinned(page, on) page.set("pinned", on ~= false) end
  function view.get_nth_page(index) return records[key_at(index)] end
  function view.page_position(page) return index_of(page) end
  function view.current() return t.selected end
  function view.count() revision:get() return t.n_pages end
  view.n_pages = view.count
  function view.n_pinned_pages() return t.n_pinned_pages end
  function view.needs_attention() return (t.attention or 0) > 0 end
  function view.titles()
    local out = {}
    for i, page in ipairs(ordered()) do out[i] = page.title end
    return table.concat(out, ",")
  end
  function view.activate_indicator(page)
    if page.indicator_activatable and spec.on_indicator_activated then spec.on_indicator_activated(page) end
  end
  --- Takes a page out of this view without closing it, into `other` at
  --- `position` (from 1; its end by default).
  local transferring = morf.signal("kit.tabs.transferring." .. serial, false)
  function view.transfer_page(page, other, position)
    if not records[page.key] then return end
    transferring:set(true)
    model.send("detach", page.key)
    forget(page.key)
    if page.built then ui.reparent(page.built, anchor) end
    other.attach(page, position)
    transferring:set(false)
  end
  function view.is_transferring_page() return transferring:get() end
  for _, k in ipairs { "is_transferring_page", "n_pages", "n_pinned_pages", "page_position", "pages", "selected_page" } do
    view["get_" .. k] = function(...) return view[k](...) end
  end
  view.default_icon = spec.default_icon
  view.menu_model = spec.menu_model
  local icon_rev, icons = morf.signal("kit.tabs.default_icon." .. tostring(view), 0), 0
  function view.get_default_icon() icon_rev:get() return view.default_icon end
  function view.set_default_icon(icon)
    view.default_icon, spec.default_icon = icon, icon
    icons = icons + 1
    icon_rev:set(icons)
  end
  function view.get_menu_model() return spec.menu_model end
  function view.set_menu_model(items) view.menu_model, spec.menu_model = items, items end
  --- The page whose content is `child`.
  function view.get_page(child)
    for _, p in ipairs(view.tabs()) do if p.content == child or p.built == child then return p end end
  end
  --- AdwTabViewShortcuts: exactly `names` on (`"all_shortcuts"` for each).
  function view.set_shortcuts(names)
    shortcut_set("all_shortcuts", false)
    shortcut_set(names, true)
  end
  --- AdwTabView's context menu for `page`: `menu_model`'s items (`label`,
  --- `icon`, `enabled` -- a value or `function(page)` --, `on_clicked(page)`),
  --- `on_setup_menu(page)` first and `on_setup_menu(nil)` once it closes.
  function view.open_menu(page, anchor_node)
    local model_items = type(spec.menu_model) == "function" and spec.menu_model(page) or spec.menu_model
    if not model_items or not page then return end
    if spec.on_setup_menu then spec.on_setup_menu(page) end
    local items = {}
    for i, item in ipairs(model_items) do
      local enabled = item.enabled
      if type(enabled) == "function" then enabled = enabled(page) end
      items[i] = { label = item.label, icon = item.icon, enabled = enabled,
        on_clicked = function() if item.on_clicked then item.on_clicked(page) end end }
    end
    local menu = require("lib.kit.archetypes.popup").make("popover_menu", { id = sid("menu"), items = items,
      width = 220, padding = 6, root = view.node, on_closed = function() if spec.on_setup_menu then spec.on_setup_menu(nil) end end })
    menu.open(anchor_node or view.node)
    return menu
  end
  function view.attach(page, position)
    adopt(page, position and "insert" or "append", position)
    model.send("select_key", page.key)
  end
  --- AdwTabView's create-window: a new view, asked for, takes the page.
  function view.create_window(page)
    local other = spec.on_create_window and spec.on_create_window()
    if other and page then view.transfer_page(page, other) end
    return other
  end

  local node
  node, nav = navigation.make("tab_view", { id = id, x = spec.x, y = spec.y, anchors = spec.anchors, width = W,
    height = H, order = function() return keys_of(t.pages) end, pages = builders, current = t.selected_key or "",
    visible = spec.visible })
  ui.reparent(anchor, node)
  local shortcuts = {
    ["ctrl+t"] = function() if not spec.on_add then return false end view.add() end,
    ["ctrl+w"] = function() if (t.n_pages or 0) == 0 then return false end view.close(t.selected) end,
  }
  local function pass(name, modifiers) return function() return model.send("key", name, modifiers).handled end end
  for _, k in ipairs { "Tab", "Page_Up", "Page_Down", "Home", "End" } do
    shortcuts["ctrl+" .. k] = pass(k, "ctrl")
    shortcuts["ctrl+shift+" .. k] = pass(k, "ctrl+shift")
  end
  shortcuts["ctrl+shift+ISO_Left_Tab"] = pass("Tab", "ctrl+shift")
  for d = 0, 9 do shortcuts["alt+" .. d] = pass(tostring(d), "alt") end
  node.shortcuts = shortcuts
  view.shortcuts = shortcuts
  view.node, view.nav, view.model = node, nav, model
  ready = true
  return node, view
end

return M
