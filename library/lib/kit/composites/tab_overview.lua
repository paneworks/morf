-- AdwTabOverview: the tabs of a tab view (lib.kit.archetypes.tabs) as a
-- grid of cards over it while it is open -- each the page itself, scaled
-- down, live -- a search over their titles and keywords, and a new-tab
-- button; a press or Return on a card opens that tab and closes the
-- overview (Collection).
--
--     local overview_node, overview = composites.tab_overview { id = "docs", view = view,
--       width = 520, height = 300, enable_search = true, enable_new_tab = true, child = content,
--       inverted = false, secondary_menu = { { label = "New Window", on_clicked = function() end } },
--       show_start_title_buttons = true, show_end_title_buttons = true,
--       extra_drag_keys = { "text" }, on_extra_drag_drop = function(page, value) return true end,
--       on_create_tab = function() return view.add { title = "New" } end }
--     overview.open() ; overview.close() ; overview.toggle() ; overview.is_open() ; overview.search("mail")
--     overview.search_active() ; overview.setup_extra_drop_target({ "text" })
--
-- `button(spec)` makes the button that toggles it (AdwTabButton: the count
-- of open tabs, and a dot while one needs attention), for a tab bar's end
-- or a header bar. A card shows its page as the view would, cropped to
-- the card by the page's `thumbnail_xalign` and `thumbnail_yalign`
-- (0.5 and 0), with a close button -- an unpin one for a pinned page --
-- at its end, or its start when `inverted`. The header holds the search,
-- the new-tab button, the `secondary_menu` and, with a `window`, its
-- title buttons. `child` is the node under the overview. Other fields:
-- `columns` (3), `card_height`, `empty_text`. Ids: `<id>-grid`,
-- `<id>-card-<i>`, `<id>-close-<i>`, `<id>-search`, `<id>-new`,
-- `<id>-menu`, `<id>-overview` (the button).
local ui = require("morf.ui")
local widgets = require("lib.kit.widgets")
local tokens = require("lib.kit.tokens")

local M = {}

function M.make(spec)
  spec = spec or {}
  local view = assert(spec.view, "tab_overview wants a tab view's handle (`view`)")
  local id = spec.id
  local W, H = spec.width or 520, spec.height or 300
  local function sid(suffix) return id and (id .. "-" .. suffix) or nil end
  local open = morf.signal("kit.composites.tab_overview." .. tostring(view), false)
  local cards = morf.list_model({})
  local COLS = spec.columns or 3
  local CW = math.floor(W / COLS)
  local VW, VH = view.width or W, view.height or H
  local THUMB_H = math.floor((CW - 12) * VH / math.max(1, VW))
  local CH = spec.card_height or (THUMB_H + 46)
  local query = morf.signal("kit.composites.tab_overview.query." .. tostring(view), "")
  local focused = morf.signal("kit.composites.tab_overview.searching." .. tostring(view), false)
  local TOP = 48
  -- Its settings set again: a revision what shows them reads.
  local settings_rev, settings_revs = morf.signal("kit.tab_overview.settings." .. tostring(spec), 0), 0
  local function changed() settings_revs = settings_revs + 1 settings_rev:set(settings_revs) end
  local inverted = spec.inverted == true
  local extra_keys = spec.extra_drag_keys
  -- AdwTabOverview's extra_drag_preferred_action: what the drag over a card offers.
  local preferred = "copy"
  local function matches(tab)
    local q = query:get():lower()
    if q == "" then return true end
    return tostring(tab.title or ""):lower():find(q, 1, true) ~= nil
      or tostring(tab.keyword or ""):lower():find(q, 1, true) ~= nil
      or tostring(tab.tooltip or ""):lower():find(q, 1, true) ~= nil
  end
  local function refill()
    settings_rev:get()
    local out = {}
    for i, tab in ipairs(view.tabs()) do
      if matches(tab) then out[#out + 1] = { key = tab.key, slot = i, title = tab.title, icon = tab.icon } end
    end
    cards:replace(out, "key")
  end
  refill()
  -- The pages lent to their cards while open, given back on closing.
  local lent = {}
  local function give_back()
    for page in pairs(lent) do
      local content = page.built
      if content then
        content.scale, content.x, content.y = 1, 0, 0
        content.transform_origin_x, content.transform_origin_y = 0.5, 0.5
      end
      view.restore(page)
    end
    lent = {}
  end
  local function open_card(i)
    open:set(false)
    view.select(i)
  end
  local grid_node = widgets.grid_view { id = sid("grid"), accessible_name = "Open tabs", width = W, y = TOP,
    height = H - TOP, rows = cards, cell_width = CW, cell_height = CH, grid_columns = COLS,
    current = function() return view.current() end,
    on_activated = function(i) open_card(i) end,
    delegate = function(row, s)
      -- (By key: a card moved keeps its delegate, and the delegate's index.)
      local me = morf.state { key = row.key }
      local function index()
        for i, tab in ipairs(view.tabs()) do if tab.key == me.key then return i end end
        return 0
      end
      local function now() return view.tabs()[index()] or row end
      local function is_current() return index() == view.current() end
      -- The thumbnail: the page itself, scaled to the card and placed by its alignment.
      local thumb = ui.Item { x = 6, y = 6, width = CW - 12, height = THUMB_H, clip = true }
      local function lend()
        local page = now()
        if not open:get() or not page.key then return end
        local content = view.content_of(page)
        if not content then return end
        local s = (CW - 12) / math.max(1, VW)
        local over_x = math.max(0, VW * s - (CW - 12))
        local over_y = math.max(0, VH * s - THUMB_H)
        content.scale = s
        content.transform_origin_x, content.transform_origin_y = 0, 0
        content.x = -over_x * (page.thumbnail_xalign or 0.5)
        content.y = -over_y * (page.thumbnail_yalign or 0)
        ui.reparent(content, thumb)
        lent[page] = true
      end
      morf.effect("kit.tab_overview.thumb." .. tostring(thumb), function()
        if open:get() then view.thumbnails_changed() lend() end
      end, { owner = thumb })
      local area
      area = ui.MouseArea { id = sid(("card-%d"):format(row.slot)), width = CW, height = CH, cursor = "pointer",
        accessible_role = "button", accessible_name = function() return now().title end,
        on_clicked = function() open_card(index()) end,
        widgets.box { variant = "card", anchors = { fill = true, margins = 6 } },
        thumb,
        ui.Rect { anchors = { fill = true, margins = 6 },
          radius = function() return tokens.shape("card_radius") or 0 end,
          border_width = function() return is_current() and 2 or 0 end,
          border_color = tokens.color("accent_bg"),
          color = function()
            local c = tokens.color("accent_bg")()
            return c:alpha(is_current() and 0.14 or (area and area.hovered and 0.07 or 0))
          end },
        -- Over the thumbnail: a press opens the card, never the page under it.
        ui.MouseArea { x = 6, y = 6, width = CW - 12, height = THUMB_H, cursor = "pointer",
          on_clicked = function() open_card(index()) end },
        ui.Item { x = 14, y = 6 + THUMB_H, width = CW - 28, height = math.max(24, CH - THUMB_H - 12),
          ui.Row { anchors = { left = true, vertical_center = true }, gap = 8, align = "center",
            widgets.image { icon = function() return now().icon or "tab" end, pixel_size = 16 },
            widgets.label { width = math.max(1, CW - 28 - 24 - 16), elide = "right",
              text = function() return now().title end } },
          ui.Rect { anchors = { right = true, vertical_center = true }, width = 8, height = 8,
            radius = function() return (tokens.shape("button_radius") or 0) == 0 and 0 or 4 end,
            color = tokens.color("accent_bg"), visible = function() return now().needs_attention == true end } } }
      local close = widgets.button { id = sid(("close-%d"):format(row.slot)), width = 26, height = 26,
        variant = "osd circular", x = inverted and 12 or CW - 38, y = 12,
        icon = function() return now().pinned and "keep_off" or "close" end,
        accessible_name = function() return (now().pinned and "Unpin " or "Close ") .. tostring(now().title) end,
        visible = function() return now().pinned or now().closable ~= false end,
        on_clicked = function()
          local page = now()
          if page.pinned then view.set_page_pinned(page, false) else view.close_page(page) end
        end }
      ui.reparent(close, area)
      if extra_keys then
        ui.reparent(ui.DropArea { anchors = { fill = true }, keys = extra_keys,
          on_entered = function(info)
            preferred = info and info.action or "copy"
            if info and info.accepted and spec.extra_drag_preload and spec.on_extra_drag_value and info.read then
              info:read(info.accepted, function(bytes) spec.on_extra_drag_value(now(), bytes) end)
            end
          end,
          on_dropped = function(d)
            if not spec.on_extra_drag_drop then return end
            local value = d.text or d.uris or d.paths
            if value ~= nil then spec.on_extra_drag_drop(now(), value) return end
            d:read(extra_keys[1], function(bytes) spec.on_extra_drag_drop(now(), bytes) end)
          end }, area)
      end
      return area, function(next_row)
        me.key = next_row.key
        if id then
          area.id = ("%s-card-%d"):format(id, next_row.slot)
          close.id = ("%s-close-%d"):format(id, next_row.slot)
        end
      end
    end }
  -- The holder takes the place given: its `child` under the overview.
  local root = ui.Rect { id = id, width = W, height = H,
    color = tokens.color("window_bg"), visible = function() return open:get() end,
    grid_node,
    widgets.label { anchors = { center_in = true }, variant = "dim", visible = function() return view.count() == 0 end,
      text = spec.empty_text or "No tabs open" } }
  morf.effect("kit.tab_overview.cards." .. tostring(root), refill, { owner = root })
  -- The header: new tab at the start, the search as its title, the menu at the end.
  local starts, ends = {}, {}
  do
    starts[1] = widgets.button { id = sid("new"), accessible_name = "New Tab", icon = "add", variant = "flat",
      width = 34, height = 34, visible = function() settings_rev:get() return spec.enable_new_tab == true end,
      on_clicked = function()
        open:set(false)
        if spec.on_create_tab then
          local page = spec.on_create_tab()
          if page and view.set_selected_page then view.set_selected_page(page) end
        else
          view.add()
        end
      end }
  end
  local menu_button
  do
    menu_button = widgets.button { id = sid("menu"), accessible_name = "Main Menu", icon = "menu", variant = "flat",
      width = 34, height = 34, visible = function() settings_rev:get() return spec.secondary_menu ~= nil end }
    menu_button.on_clicked = function()
      local items = type(spec.secondary_menu) == "function" and spec.secondary_menu() or spec.secondary_menu
      require("lib.kit.archetypes.popup").make("popover_menu", { id = sid("secondary"), items = items, width = 220,
        padding = 6, root = root }).open(menu_button)
    end
    ends[1] = menu_button
  end
  local search
  do
    search = widgets.search_entry { id = sid("search"), width = math.min(360, W - 180), height = 34, icon = "search",
      placeholder = spec.placeholder or "Search tabs…", accessible_name = "Search tabs",
      on_text_changed = function(text) query:set(text or "") end,
      on_focus_changed = function(on) focused:set(on == true) end }
  end
  local header, header_api = require("lib.kit.archetypes.shell").header_bar { id = sid("header") or "tab-overview-header",
    width = W, height = TOP, window = spec.window, start = starts, ["end"] = ends, title_widget = search,
    centering_policy = "strict", show_start_title_buttons = spec.show_start_title_buttons,
    show_title = function() settings_rev:get() return spec.enable_search ~= false end,
    show_end_title_buttons = spec.show_end_title_buttons, flat = true,
    controls = spec.window ~= nil }
  ui.reparent(header, root)
  local child = spec.child
  local holder = ui.Item { x = spec.x, y = spec.y, anchors = spec.anchors, width = W, height = H, child }
  ui.reparent(root, holder)
  morf.effect("kit.tab_overview.open." .. tostring(root), function()
    if not open:get() then give_back() end
  end, { owner = root })
  local handle = { node = holder }
  function handle.search(text) query:set(text or "") end
  function handle.open() open:set(true) morf.focus.set(grid_node, true) end
  if spec.open then handle.open() end
  function handle.close() open:set(false) end
  function handle.toggle() if open:get() then handle.close() else handle.open() end end
  function handle.is_open() return open:get() end
  handle.get_open = handle.is_open
  function handle.set_open(on) if on then handle.open() else handle.close() end end
  --- Whether a search is under way: the entry holds words or the focus.
  function handle.search_active() return query:get() ~= "" or focused:get() end
  handle.get_search_active = handle.search_active
  function handle.setup_extra_drop_target(keys) extra_keys = keys refill() end
  function handle.get_view() return view end
  function handle.get_extra_drag_preferred_action() return preferred end
  handle.extra_drag_preferred_action = handle.get_extra_drag_preferred_action
  function handle.get_child() return child end
  -- AdwTabOverview's properties, read and set again.
  local shelf = ui.Item { visible = false }
  ui.reparent(shelf, holder)
  function handle.set_child(node)
    if child and child ~= node then ui.reparent(child, shelf) end
    child = node
    if node then ui.reparent(node, holder) end
    ui.reparent(root, holder)
  end
  for _, k in ipairs { "enable_new_tab", "enable_search", "extra_drag_preload", "secondary_menu" } do
    handle["get_" .. k] = function()
      if k == "enable_search" then return spec[k] ~= false end
      if k == "secondary_menu" then return spec[k] end
      return spec[k] == true
    end
    handle["set_" .. k] = function(v) spec[k] = v changed() end
  end
  for _, k in ipairs { "show_start_title_buttons", "show_end_title_buttons" } do
    handle["get_" .. k] = function() return header_api["get_" .. k]() ~= false end
    handle["set_" .. k] = function(v) header_api["set_" .. k](v) end
  end
  -- The cards dealt again: their close buttons on the other side, or another view's tabs.
  local function redeal() give_back() cards:replace({}, "key") changed() end
  function handle.get_inverted() return inverted end
  function handle.set_inverted(on) inverted = on == true redeal() end
  function handle.set_view(v) view = v redeal() end
  function handle.button(own)
    own = own or {}
    return widgets.tab_button { id = sid("overview"), accessible_name = "Overview", width = own.width or 32,
      height = own.height or 32, count = function() return view.count() end,
      needs_attention = function() return view.needs_attention and view.needs_attention() or false end,
      on_clicked = handle.toggle }
  end
  return holder, handle
end

return M
