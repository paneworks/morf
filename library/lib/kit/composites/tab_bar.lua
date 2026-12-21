-- AdwTabBar: the tabs of a tab view (lib.kit.archetypes.tabs) as a strip
-- -- pinned tabs first, narrow, then the rest -- each its icon, title,
-- indicator, a spinner while loading, an accent line while it needs
-- attention and a close button, and a button that adds one (Selection +
-- Drag reorder + Press).
--
--     local pages, view = widgets.tab_view { width = 520, height = 300, tabs = { ... }, on_add = new_tab }
--     local bar = composites.tab_bar { id = "docs", view = view, width = 520,
--       autohide = true, expand_tabs = true, inverted = false,
--       start_action_widget = node, end_action_widget = node }
--
-- The strip is a view switcher over the tabs (the arrows walk it; Alt+Left
-- and Alt+Right, or a drag along the strip, move the current tab within
-- its part); the view's shortcuts work from the bar too. `autohide` hides the bar while the view has one tab or none
-- and nothing pinned; `expand_tabs` shares the width among the tabs;
-- `inverted` puts the close button first. `closable` (true) gives each tab
-- its close button unless the tab says otherwise; `addable` (true) the add
-- button; `end_widget` a node at the strip's end (a tab overview's
-- button). An indicator is pressed when `indicator_activatable`. A tab
-- dragged off the strip is carried (a drag of `tabs.MIME`) to the tab bar
-- it is dropped on, which takes the page where it lands; dropped where no
-- bar takes it, its view's `create_window` is asked for a new one.
-- `handle.drop(token, x)` takes a carried tab as a drop at `x` does;
-- `handle.tabs_revealed()` and `handle.is_overflowing()` ask. A right
-- press on a tab opens its view's `menu_model`; a pinned tab with no icon
-- shows the view's `default_icon`. Ids:
-- `<id>-tabs`, `<id>-pinned`, `<id>-tab-<i>`, `<id>-close-<i>`,
-- `<id>-indicator-<i>`, `<id>-add`, `<id>-drop`.
local ui = require("morf.ui")
local widgets = require("lib.kit.widgets")
local selection = require("lib.kit.archetypes.selection")
local tabs = require("lib.kit.archetypes.tabs")
local tokens = require("lib.kit.tokens")

local M = {}

function M.make(spec)
  spec = spec or {}
  local view = assert(spec.view, "tab_bar wants a tab view's handle (`view`)")
  local id = spec.id
  local W, BAR = spec.width or 520, spec.height or 40
  local TAB_W, PIN_W = spec.tab_width or 132, 44
  local closable_default = spec.closable ~= false
  local addable = spec.addable ~= false
  local inverted = spec.inverted == true
  -- Its settings and action widgets, set again: a revision its bindings read.
  local settings_rev, settings_revs = morf.signal("kit.tab_bar.settings." .. tostring(spec), 0), 0
  local function changed() settings_revs = settings_revs + 1 settings_rev:set(settings_revs) end
  local start_node = spec.start_action_widget
  local end_node = spec.end_action_widget or spec.end_widget
  local function start_w() settings_rev:get() return start_node and 40 or 0 end
  local function BUTTONS() settings_rev:get() return (addable and (end_node and 36 or 40) or 0) + (end_node and 40 or 0) end
  local function sid(suffix) return id and (id .. "-" .. suffix) or nil end
  local dim = tokens.color("window_fg", 0.55)
  local function pinned_count() settings_rev:get() return view.n_pinned_pages and view.n_pinned_pages() or 0 end
  local function part(pinned)
    settings_rev:get()
    local out = {}
    for _, page in ipairs(view.tabs()) do if (page.pinned == true) == pinned then out[#out + 1] = page end end
    return out
  end
  local function room() return W - start_w() - BUTTONS() end
  local function tab_w()
    local n = #part(false)
    if spec.expand_tabs == false or n == 0 then return TAB_W end
    local free = room() - pinned_count() * (PIN_W + 2)
    return math.max(64, math.min(260, math.floor(free / n) - 2))
  end

  local extra_keys, extra_changes = spec.extra_drag_keys, 0
  local extra_rev = morf.signal("kit.tab_bar.extra." .. tostring(view), 0)
  local preferred = "copy"
  -- Content of `extra_keys` dropped on a tab: `on_extra_drag_drop(page, value)`.
  local function extra_target(page, node)
    if not extra_keys then return end
    ui.reparent(ui.DropArea { anchors = { fill = true }, keys = extra_keys,
      on_entered = function(info)
        preferred = info and info.action or "copy"
        if info and info.accepted and spec.extra_drag_preload and spec.on_extra_drag_value and info.read then
          info:read(info.accepted, function(bytes) spec.on_extra_drag_value(page, bytes) end)
        end
      end,
      on_dropped = function(d)
        if not spec.on_extra_drag_drop then return end
        local value = d.text or d.uris or d.paths
        if value ~= nil then spec.on_extra_drag_drop(page, value) return end
        d:read(extra_keys[1], function(bytes) spec.on_extra_drag_drop(page, bytes) end)
      end }, node)
  end

  local function look(page, i, s, pinned)
    local closable = not pinned and ((page.closable == nil and closable_default) or page.closable == true)
    local width = pinned and PIN_W or tab_w()
    local node = ui.Item { anchors = { fill = true },
      ui.Rect { anchors = { fill = true, margins = 3 },
        radius = function() return math.min(10, tokens.shape("button_radius") or 0) end,
        color = function()
          return tokens.color("window_fg")():alpha((s.hovered() and not s.current()) and 0.05 or 0)
        end },
      ui.Rect { anchors = { left = true, right = true, bottom = true, left_margin = 12, right_margin = 12,
        bottom_margin = 4 }, height = 2,
        radius = function() return (tokens.shape("button_radius") or 0) == 0 and 0 or 1 end,
        visible = page.needs_attention == true,
        color = tokens.color("accent_bg") },
      -- The hairline before a tab, where neither it nor the one before it is chosen.
      ui.Rect { anchors = { left = true, vertical_center = true }, x = -1, width = 1, height = 20,
        color = tokens.color("window_fg", 0.15),
        opacity = function()
          local now = view.current() or 0
          if i <= 1 or pinned or now == i or now == i - 1 then return 0 end
          return 1
        end,
        behavior = { opacity = { duration = 160 } } } }
    -- A right press opens the view's menu for this tab.
    if view.menu_model then
      local area
      area = ui.MouseArea { anchors = { fill = true }, accepted_buttons = { "right" },
        on_pressed = function() view.open_menu(page, area) end }
      ui.reparent(area, node)
    end
    local lead = inverted and (closable and 34 or 10) or 10
    -- A pinned tab with nothing else to show takes the view's default icon.
    local default_icon = view.get_default_icon and view.get_default_icon() or view.default_icon
    local icon_name = page.icon or (pinned and not page.indicator_icon and default_icon) or nil
    local icon = page.loading and widgets.spinner { width = 16, height = 16, spinning = true }
      or (icon_name and widgets.image { icon = icon_name, pixel_size = 18,
        color = function() return (s.current() and tokens.color("accent") or dim)() end })
    if icon then
      icon.x, icon.anchors = pinned and (width - 18) / 2 or lead, { vertical_center = true }
      ui.reparent(icon, node)
      lead = lead + 26
    end
    extra_target(page, node)
    if pinned then return node end
    local tail = (not inverted and closable) and 32 or 10
    local ind, close
    if page.indicator_icon then
      ind = widgets.button { id = sid("indicator-" .. i), icon = page.indicator_icon, width = 24, height = 24,
        variant = "flat circular", accessible_name = page.indicator_tooltip or "Indicator",
        enabled = page.indicator_activatable == true,
        on_clicked = function() view.activate_indicator(page) end }
      if page.indicator_tooltip then require("lib.kit.archetypes.popup").tooltip(ind, page.indicator_tooltip) end
      ind.anchors = inverted and { right = true, right_margin = 6, vertical_center = true }
        or { left = true, left_margin = lead - 2, vertical_center = true }
      ui.reparent(ind, node)
      if inverted then tail = tail + 26 else lead = lead + 26 end
    end
    local sym = math.max(lead, tail)
    local function title_box()
      if width - 2 * sym >= 52 then return sym, width - 2 * sym end
      if closable and not (s.current() or s.hovered()) then
        local r_lead = inverted and 10 or lead
        local r_tail = inverted and tail or 10
        local r_sym = math.max(r_lead, r_tail)
        if width - 2 * r_sym >= 36 then return r_sym, width - 2 * r_sym end
        return r_lead, math.max(0, width - r_lead - r_tail)
      end
      return lead, math.max(0, width - lead - tail)
    end
    ui.reparent(widgets.label { x = function() return (title_box()) end, anchors = { vertical_center = true },
      width = function() local _, tw = title_box() return tw end,
      elide = "right", text = page.title, horizontal_alignment = "center", color = tokens.color("window_fg") }, node)
    if closable then
      close = widgets.button { id = sid("close-" .. i), accessible_name = "Close " .. tostring(page.title),
        width = 24, height = 24, icon = "close", variant = "flat circular",
        anchors = inverted and { left = true, left_margin = 6, vertical_center = true }
          or { right = true, right_margin = 6, vertical_center = true },
        opacity = function() return (s.current() or s.hovered()) and 1 or 0 end,
        behavior = { opacity = { duration = 120 } },
        on_clicked = function()
          local at = view.page_position(page)
          if at then view.close(at) end
        end }
      ui.reparent(close, node)
    end
    return node, id and function(at)
      if ind then ind.id = sid("indicator-" .. at) end
      if close then close.id = sid("close-" .. at) end
    end
  end

  -- Off the strip by more than its height, a tab is carried out by a drag;
  -- let go where no bar takes it, it asks for a window of its own.
  local carrying = false
  local function carry(page)
    if carrying or not page or not page.key then return end
    carrying = true
    local token = tabs.carry(view, page)
    local ok = pcall(morf.drag.start, { data = { [tabs.MIME] = token } }, function(dropped)
      carrying = false
      if dropped then return end
      local from, carried = tabs.claim(token)
      if from then from.create_window(carried) end
    end)
    if not ok then carrying = false tabs.claim(token) end
  end
  -- Where a tab dropped at `x` goes: after the pinned part, by the tabs it
  -- passes.
  local function position_at(x)
    local start = start_w() + (pinned_count() > 0 and pinned_count() * (PIN_W + 2) + 4 or 0)
    local i = math.floor((x - start) / (tab_w() + 2) + 0.5)
    return pinned_count() + math.max(0, math.min(#part(false), i)) + 1
  end
  local function drop(token, x)
    local from, page = tabs.claim(token)
    if not from or from == view then return false end
    from.transfer_page(page, view, position_at(x or W))
    return true
  end

  local function strip(pinned)
    local offset = function() return pinned and 0 or pinned_count() end
    local width = function() return pinned and PIN_W or tab_w() end
    return selection.make("view_switcher", { id = sid(pinned and "pinned" or "tabs"), tab_bar = true,
      accessible_name = pinned and "Pinned tabs" or (spec.accessible_name or "Tabs"),
      visible = function() return not pinned or pinned_count() > 0 end,
      width = function() return math.max(1, #part(pinned) * (width() + 2)) end, height = BAR,
      x = pinned and 0 or function() return pinned_count() > 0 and pinned_count() * (PIN_W + 2) + 4 or 0 end,
      items = function()
        local out = {}
        for i, page in ipairs(part(pinned)) do
          out[i] = { label = page.title, icon = page.icon, key = page.key .. tostring(page.loading)
            .. tostring(page.needs_attention) .. tostring(page.indicator_icon) .. tostring(tab_w())
            .. extra_rev:get() .. tostring(inverted)
            .. tostring(view.get_default_icon and view.get_default_icon()) }
        end
        return out
      end,
      item_width = width, item_height = BAR, gap = 2, reorderable = true, plate = true,
      current = function() return (view.current() or 0) - offset() end,
      item_id = function(i) return sid("tab-" .. (i + offset())) end,
      on_current_changed = function(i) view.select(i + offset()) end,
      on_reorder = function(index, step) view.move(index + offset(), step) end,
      on_item_dragged = function(i, _, _, _, _, _, ly)
        if ly and math.abs(ly - BAR / 2) > BAR then carry(part(pinned)[i]) end
      end,
      delegate = function(i, _, s)
        local node, rename = look(part(pinned)[i] or {}, i + offset(), s, pinned)
        return node, rename and function(at) rename(at + offset()) end
      end })
  end

  local buttons = ui.Row { x = function() return W - BUTTONS() end, width = BUTTONS, height = BAR, gap = 0,
    align = "center" }
  if addable then
    ui.reparent(ui.Item { width = function() settings_rev:get() return end_node and 36 or 40 end, height = BAR,
      widgets.button { id = sid("add"), accessible_name = "New tab", width = 32, height = 32, icon = "add",
        variant = "flat", anchors = { right = true, right_margin = 6, vertical_center = true },
        on_clicked = function() view.add() end } },
      buttons)
  end
  local end_slot = ui.Item { width = function() settings_rev:get() return end_node and 40 or 0 end, height = BAR }
  ui.reparent(end_slot, buttons)
  local start_slot = ui.Item { width = 40, height = BAR, visible = function() settings_rev:get() return start_node ~= nil end }
  local function seat(node, slot)
    if not node then return end
    node.anchors = { center_in = true }
    ui.reparent(node, slot)
  end
  seat(end_node, end_slot)
  seat(start_node, start_slot)
  local strips = ui.Item { x = start_w, width = room, height = BAR, clip = true, strip(true), (strip(false)) }
  local over = morf.state { on = false, x = 0 }
  local target = ui.DropArea { id = sid("drop"), anchors = { fill = true }, keys = { tabs.MIME },
    on_entered = function(info) over.on = info ~= nil and info.accepted ~= nil end,
    on_moved = function(x) over.x = x end,
    on_exited = function() over.on = false end,
    on_dropped = function(d)
      local x = over.x
      d:read(tabs.MIME, function(bytes) if bytes then drop(bytes, x) end end)
    end }
  local mark = ui.Rect { width = 2, height = BAR - 12, y = 6,
    radius = function() return (tokens.shape("button_radius") or 0) == 0 and 0 or 1 end,
    color = tokens.color("accent_bg"),
    visible = function() return over.on end,
    x = function()
      local start = start_w() + (pinned_count() > 0 and pinned_count() * (PIN_W + 2) + 4 or 0)
      return start + (position_at(over.x) - pinned_count() - 1) * (tab_w() + 2) - 2
    end }
  local function revealed()
    settings_rev:get()
    if spec.autohide == false then return true end
    return (view.count() or 0) > 1 or pinned_count() > 0
  end
  local root = ui.Item { id = id, x = spec.x, y = spec.y, anchors = spec.anchors, width = W, height = BAR,
    shortcuts = view.shortcuts, visible = revealed,
    target, strips, buttons, mark, start_slot }
  -- More tabs than fit at their narrowest: the strip runs on past its end.
  local function overflowing()
    local n = #part(false)
    return n > 0 and n * (64 + 2) > room() - pinned_count() * (PIN_W + 2)
  end
  local function setup_extra_drop_target(keys)
    extra_keys = keys
    extra_changes = extra_changes + 1
    extra_rev:set(extra_changes)
  end
  local handle = { node = root, drop = drop, tabs_revealed = revealed, is_overflowing = overflowing,
    setup_extra_drop_target = setup_extra_drop_target, extra_drag_preferred_action = function() return preferred end,
    get_view = function() return view end }
  handle.get_extra_drag_preferred_action = handle.extra_drag_preferred_action
  handle.get_is_overflowing, handle.get_tabs_revealed = overflowing, revealed
  -- AdwTabBar's properties, read and set again.
  for _, k in ipairs { "autohide", "expand_tabs", "extra_drag_preload" } do
    handle["get_" .. k] = function()
      if k == "extra_drag_preload" then return spec[k] == true end
      return spec[k] ~= false
    end
    handle["set_" .. k] = function(v) spec[k] = v changed() end
  end
  function handle.get_inverted() return inverted end
  function handle.set_inverted(on) inverted = on == true changed() end
  local shelf = ui.Item { visible = false }
  ui.reparent(shelf, root)
  local function holding(get_node, put, slot)
    return function(node)
      local old = get_node()
      if old and old ~= node then ui.reparent(old, shelf) end
      put(node)
      seat(node, slot)
      changed()
    end
  end
  function handle.get_start_action_widget() return start_node end
  function handle.get_end_action_widget() return end_node end
  handle.set_start_action_widget = holding(function() return start_node end, function(n) start_node = n end, start_slot)
  handle.set_end_action_widget = holding(function() return end_node end, function(n) end_node = n end, end_slot)
  --- Another tab view's tabs.
  function handle.set_view(v)
    view = v
    root.shortcuts = v.shortcuts
    changed()
  end
  require("lib.kit.props").keep(root, handle)
  return root, handle
end

return M
