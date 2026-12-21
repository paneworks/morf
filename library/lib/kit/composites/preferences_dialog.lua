-- AdwPreferencesDialog: preference pages in a dialog, a view switcher
-- across its top when there is more than one, a search over every page's
-- rows, subpages pushed over it, and toasts at its foot (Popup + Navigation
-- + Selection).
--
--     local node, prefs = composites.preferences_dialog {
--       id = "prefs", root = surface_root, title = "Preferences", search_enabled = true,
--       pages = {
--         { name = "General", icon = "tune", groups = { { title = "Look", rows = { ... } } } },
--         { name = "Sound", icon = "volume_up", groups = { ... } },
--       },
--     }
--     prefs.open() prefs.close() prefs.show("Sound") prefs.page()
--     prefs.push_subpage { title = "Advanced", content = node } prefs.pop_subpage()
--     prefs.add_toast { title = "Saved" } prefs.search("volume")
--
-- Each page is a preferences page (lib.kit.composites.rows: `groups` of
-- rows); the switcher (a press, Ctrl+Tab) changes the page, which
-- cross-fades. The search finds rows by title and subtitle across the
-- pages, and a result shows its page. A subpage (`{ title, content }`,
-- content a node or a builder) slides over with a back button; Escape or
-- Alt+Left goes back. Escape or the close button closes the dialog and
-- focus goes back to what opened it. Other fields: `width` (560),
-- `height` (520), `presentation`, `on_closed(reason)`. A page's `title`
-- (`use_underline`) and `icon_name` show it in the switcher, `name` names
-- it, `banner` lies over it. `add(page)` and `remove(page or name)` change
-- the pages (shown from its next opening); `get_visible_page_name`,
-- `set_visible_page_name`, `get_visible_page` (its spec and handle). Ids:
-- `<id>-close`, `<id>-switcher`, `<id>-pages`, `<id>-search`,
-- `<id>-search-button`, `<id>-result-<n>`, `<id>-back`, `<id>-popup`, a toast's
-- `<id>-toasts-toast-<key>`.
local ui = require("morf.ui")
local popup = require("lib.kit.archetypes.popup")
local selection = require("lib.kit.archetypes.selection")
local navigation = require("lib.kit.archetypes.navigation")
local widgets = require("lib.kit.widgets")
local tokens = require("lib.kit.tokens")

local serial = 0

local M = {}

function M.make(spec)
  spec = spec or {}
  serial = serial + 1
  local id = spec.id
  local function sid(suffix) return id and (id .. "-" .. suffix) or nil end
  local W, H = spec.width or 560, spec.height or 520
  local HEAD = 52
  local key = "kit.composites.preferences_dialog." .. tostring(id) .. "." .. serial
  local pages_spec = spec.pages or {}
  local order, pages = {}, {}
  -- Every row, for the search: its title and subtitle, and its page.
  local index = {}
  local function now(v) if type(v) == "function" then v = v() end return tostring(v or "") end
  local made = {}
  local function register(page)
    local name = page.name or page.title or ("Page " .. (#order + 1))
    page.name = name
    order[#order + 1] = name
    pages[name] = function()
      local node, p = require("lib.kit.composites").preferences_page { width = W, height = H - HEAD,
        groups = page.groups, description = page.description, description_centered = page.description_centered,
        use_markup = page.use_markup, banner = page.banner }
      made[name] = p
      return node
    end
    for _, group in ipairs(page.groups or {}) do
      for _, row in ipairs(group.rows or {}) do
        if row.title then index[#index + 1] = { page = name, title = row.title, subtitle = row.subtitle } end
      end
    end
  end
  for _, page in ipairs(pages_spec) do register(page) end
  -- Pages added or taken away: built again when it next opens.
  local stale = false
  local current = morf.signal(key, 1)
  local query = morf.signal(key .. ".query", "")
  local searching = morf.signal(key .. ".searching", false)
  local menu, nav, stack, content, toasts
  local subpages, depth = 0, morf.signal(key .. ".depth", 0)
  local sub_order, sub_pages = { "main" }, {}
  local sub_names = morf.signal(key .. ".names", 1)
  local function close(reason) if menu then menu.close(reason or "closed") end end
  local function results()
    local q = query:get():lower()
    if q == "" then return {} end
    local out = {}
    for _, entry in ipairs(index) do
      local hit = { page = entry.page, title = now(entry.title), subtitle = now(entry.subtitle) }
      if hit.title:lower():find(q, 1, true) or hit.subtitle:lower():find(q, 1, true) then out[#out + 1] = hit end
    end
    return out
  end
  local function build()
    if content then return content end
    local main_stack
    main_stack, nav = navigation.make("view_stack", { id = sid("pages"), y = HEAD, width = W, height = H - HEAD,
      order = order, pages = pages, current = order[1],
      on_current_changed = function(name)
        for i, page in ipairs(order) do if page == name then current:set(i) end end
      end })
    local top
    if #order > 1 then
      local items = {}
      for i, page in ipairs(pages_spec) do
        local label = page.title or order[i]
        if page.use_underline then label = tostring(label):gsub("_(.)", "%1") end
        items[i] = { label = label, icon = page.icon or page.icon_name }
      end
      local SW = math.min(W - 120, #order * 136)
      top = selection.make("inline_view_switcher", { id = sid("switcher"), accessible_name = "Pages",
        items = items, item_width = math.floor(SW / #order), item_height = 34, width = SW, height = 34,
        x = (W - SW) / 2, y = (HEAD - 34) / 2, press_activates = true,
        visible = function() return not searching:get() end,
        current = function() return current:get() end,
        on_current_changed = function(i) if order[i] and nav then nav.go(order[i]) end end })
    else
      top = widgets.window_title { title = spec.title or order[1] or "Preferences",
        visible = function() return not searching:get() end }
    end
    local head = ui.Item { width = W, height = HEAD, top,
      widgets.button { id = sid("close"), icon = "close", variant = "flat circular titlebutton",
        width = 32, height = 32, x = W - 40, y = (HEAD - 32) / 2, accessible_name = "Close",
        on_clicked = function() close("closed") end } }
    if spec.search_enabled then
      ui.reparent(widgets.button { id = sid("search-button"), icon = "search", variant = "flat circular",
        width = 34, height = 34, x = 10, y = (HEAD - 34) / 2, accessible_name = "Search",
        on_clicked = function() searching:set(not searching:get()) if not searching:get() then query:set("") end end },
        head)
      ui.reparent(widgets.search_entry { id = sid("search"), x = 52, y = (HEAD - 34) / 2, width = W - 104, height = 34,
        icon = "search", placeholder = "Search preferences…", accessible_name = "Search preferences",
        visible = function() return searching:get() end,
        on_text_changed = function(text) query:set(text or "") end }, head)
    end
    local found = ui.Rect { y = HEAD, width = W, height = H - HEAD, z = 5, color = tokens.color("dialog_bg"),
      visible = function() return #results() > 0 or query:get() ~= "" end }
    local shown_results
    morf.effect(key .. ".results", function()
      local list = results()
      if shown_results then ui.destroy(shown_results, true) end
      local column = { x = 24, y = 12, width = W - 48, gap = 4 }
      for n, entry in ipairs(list) do
        column[#column + 1] = widgets.button { id = sid("result-" .. n), variant = "flat", width = W - 48, height = 44,
          label = entry.title .. "  ·  " .. entry.page, accessible_name = entry.title,
          on_clicked = function() query:set("") searching:set(false) if nav then nav.go(entry.page) end end }
      end
      if #list == 0 then
        column[#column + 1] = widgets.label { text = "No results found", variant = "dim", width = W - 48,
          horizontal_alignment = "center" }
      end
      shown_results = ui.Column(column)
      ui.reparent(shown_results, found)
    end, { owner = found })
    local main = ui.Item { width = W, height = H, head, main_stack, found }
    sub_pages.main = function() return main end
    local stack_node
    stack_node, stack = navigation.make("navigation_view", { width = W, height = H,
      order = function() sub_names:get() return sub_order end, pages = sub_pages, current = "main",
      on_popped = function() subpages = math.max(0, subpages - 1) depth:set(subpages) end })
    content = ui.Item { width = W, height = H, z = 1, clip = true, stack_node }
    local _, overlay = require("lib.kit.composites").toast_overlay { id = sid("toasts"), root = content,
      width = math.min(540, W - 32) }
    toasts = overlay
    return content
  end
  local handle = {}
  local function ensure()
    if menu then return menu end
    build()
    menu = popup.make("preferences_dialog", { id = sid("popup"), content = content, width = W, height = H,
      root = spec.root, on_opened = spec.on_opened, presentation = spec.presentation,
      on_closed = function(reason) if spec.on_closed then spec.on_closed(reason) end end })
    handle.popup = menu
    return menu
  end
  function handle.open(anchor)
    if menu and menu.is_open() then return end
    if stale and menu then
      if menu.node then ui.destroy(menu.node, true) end
      menu, content, nav, stack, toasts = nil, nil, nil, nil, nil
      sub_order, sub_pages, subpages = { "main" }, {}, 0
      depth:set(0)
    end
    stale = false
    ensure().open(anchor)
  end
  --- AdwPreferencesDialog's add and remove: a page spec, or a page's name.
  function handle.add(page)
    pages_spec[#pages_spec + 1] = page
    register(page)
    stale = content ~= nil
  end
  function handle.remove(page)
    local name = type(page) == "table" and page.name or page
    for i, p in ipairs(pages_spec) do if p.name == name then table.remove(pages_spec, i) break end end
    for i, n in ipairs(order) do if n == name then table.remove(order, i) break end end
    pages[name], made[name] = nil, nil
    for i = #index, 1, -1 do if index[i].page == name then table.remove(index, i) end end
    stale = content ~= nil
  end
  function handle.get_visible_page_name() return order[current:get()] end
  function handle.set_visible_page_name(name) handle.show(name) end
  function handle.get_visible_page()
    local name = order[current:get()]
    for _, p in ipairs(pages_spec) do if p.name == name then return p, made[name] end end
  end
  function handle.set_visible_page(page) handle.show(type(page) == "table" and page.name or page) end
  function handle.get_search_enabled() return spec.search_enabled == true end
  function handle.set_search_enabled(on) spec.search_enabled = on stale = content ~= nil end
  handle.close = close
  function handle.is_open() return menu ~= nil and menu.is_open() end
  function handle.show(name) build() if nav then nav.go(name) end end
  function handle.page() return order[current:get()] end
  function handle.search(text) build() searching:set(text ~= nil and text ~= "") query:set(text or "") end
  --- A subpage over the dialog, with a back button and its title.
  function handle.push_subpage(page)
    build()
    subpages = subpages + 1
    local tag = "sub" .. subpages
    local body = page.content
    sub_order[#sub_order + 1] = tag
    sub_names:set(#sub_order)
    sub_pages[tag] = function()
      local node = type(body) == "function" and body(W, H - HEAD) or body
      return ui.Item { width = W, height = H, z = 1, ui.Rect { anchors = { fill = true }, color = tokens.color("dialog_bg") },
        ui.Item { width = W, height = HEAD,
          widgets.button { id = sid("back"), icon = "arrow_back", variant = "flat circular", width = 34, height = 34,
            x = 10, y = (HEAD - 34) / 2, accessible_name = "Back", on_clicked = function() handle.pop_subpage() end },
          widgets.window_title { title = page.title or "" } },
        ui.Item { y = HEAD, width = W, height = H - HEAD, node } }
    end
    stack.push(tag)
    depth:set(subpages)
  end
  function handle.pop_subpage() if stack and subpages > 0 then stack.pop() return true end return false end
  function handle.subpages() return depth:get() end
  function handle.add_toast(toast) build() return toasts.add_toast(toast) end
  return nil, handle
end

return M
