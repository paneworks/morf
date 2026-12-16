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
-- button). An indicator is pressed when `indicator_activatable`. Ids:
-- `<id>-tabs`, `<id>-pinned`, `<id>-tab-<i>`, `<id>-close-<i>`,
-- `<id>-indicator-<i>`, `<id>-add`.
local ui = require("morf.ui")
local widgets = require("lib.kit.widgets")
local selection = require("lib.kit.archetypes.selection")
local tokens = require("lib.kit.tokens")

return function(spec)
  spec = spec or {}
  local view = assert(spec.view, "tab_bar wants a tab view's handle (`view`)")
  local id = spec.id
  local W, BAR = spec.width or 520, spec.height or 40
  local TAB_W, PIN_W = spec.tab_width or 132, 44
  local closable_default = spec.closable ~= false
  local addable = spec.addable ~= false
  local inverted = spec.inverted == true
  local start_w = spec.start_action_widget and 40 or 0
  local end_node = spec.end_action_widget or spec.end_widget
  local BUTTONS = (addable and 36 or 0) + (end_node and 40 or 0)
  local function sid(suffix) return id and (id .. "-" .. suffix) or nil end
  local dim = tokens.color("window_fg", 0.55)
  local function pinned_count() return view.n_pinned_pages and view.n_pinned_pages() or 0 end
  local function part(pinned)
    local out = {}
    for _, page in ipairs(view.tabs()) do if (page.pinned == true) == pinned then out[#out + 1] = page end end
    return out
  end
  local room = W - start_w - BUTTONS
  local function tab_w()
    local n = #part(false)
    if spec.expand_tabs == false or n == 0 then return TAB_W end
    local free = room - pinned_count() * (PIN_W + 2)
    return math.max(64, math.min(260, math.floor(free / n) - 2))
  end

  local function look(page, i, s, pinned)
    local closable = not pinned and ((page.closable == nil and closable_default) or page.closable == true)
    local width = pinned and PIN_W or tab_w()
    local node = ui.Item { anchors = { fill = true },
      ui.Rect { anchors = { fill = true, margins = 3 }, radius = 10,
        color = function()
          if s.current() then return tokens.color("window_fg")():alpha(0.1) end
          return tokens.color("window_fg")():alpha(s.hovered() and 0.05 or 0)
        end },
      ui.Rect { anchors = { left = true, right = true, bottom = true, left_margin = 12, right_margin = 12,
        bottom_margin = 4 }, height = 2, radius = 1, visible = page.needs_attention == true,
        color = tokens.color("accent_bg") } }
    local lead = inverted and (closable and 34 or 10) or 10
    local icon = page.loading and widgets.spinner { width = 16, height = 16, spinning = true }
      or (page.icon and widgets.image { icon = page.icon, pixel_size = 18,
        color = function() return (s.current() and tokens.color("accent") or dim)() end })
    if icon then
      icon.x, icon.anchors = pinned and (width - 18) / 2 or lead, { vertical_center = true }
      ui.reparent(icon, node)
      lead = lead + 26
    end
    if pinned then return node end
    local tail = (not inverted and closable) and 32 or 10
    if page.indicator_icon then
      local ind = widgets.button { id = sid("indicator-" .. i), icon = page.indicator_icon, width = 24, height = 24,
        variant = "flat circular", accessible_name = page.indicator_tooltip or "Indicator",
        enabled = page.indicator_activatable == true,
        on_clicked = function() view.activate_indicator(page) end }
      ind.anchors = inverted and { right = true, right_margin = 6, vertical_center = true }
        or { left = true, left_margin = lead - 2, vertical_center = true }
      ui.reparent(ind, node)
      if inverted then tail = tail + 26 else lead = lead + 26 end
    end
    ui.reparent(widgets.label { x = lead, anchors = { vertical_center = true }, width = math.max(0, width - lead - tail),
      elide = "right", text = page.title,
      color = function() return (s.current() and tokens.color("window_fg") or dim)() end }, node)
    if closable then
      ui.reparent(widgets.button { id = sid("close-" .. i), accessible_name = "Close " .. tostring(page.title),
        width = 24, height = 24, icon = "close", variant = "flat circular",
        anchors = inverted and { left = true, left_margin = 6, vertical_center = true }
          or { right = true, right_margin = 6, vertical_center = true },
        on_clicked = function() view.close(i) end }, node)
    end
    return node
  end

  local function strip(pinned)
    local offset = function() return pinned and 0 or pinned_count() end
    local width = function() return pinned and PIN_W or tab_w() end
    return selection.make("view_switcher", { id = sid(pinned and "pinned" or "tabs"),
      accessible_name = pinned and "Pinned tabs" or (spec.accessible_name or "Tabs"),
      width = function() return math.max(1, #part(pinned) * (width() + 2)) end, height = BAR,
      x = pinned and 0 or function() return pinned_count() > 0 and pinned_count() * (PIN_W + 2) + 4 or 0 end,
      items = function()
        local out = {}
        for i, page in ipairs(part(pinned)) do
          out[i] = { label = page.title, icon = page.icon, key = page.key .. tostring(page.loading)
            .. tostring(page.needs_attention) .. tostring(page.indicator_icon) .. tostring(tab_w()) }
        end
        return out
      end,
      item_width = width, item_height = BAR, gap = 2, reorderable = true,
      current = function() return (view.current() or 0) - offset() end,
      item_id = function(i) return sid("tab-" .. (i + offset())) end,
      on_current_changed = function(i) view.select(i + offset()) end,
      on_reorder = function(index, step) view.move(index + offset(), step) end,
      delegate = function(i, _, s) return look(part(pinned)[i] or {}, i + offset(), s, pinned) end })
  end

  local buttons = ui.Row { x = W - BUTTONS, width = BUTTONS, height = BAR, gap = 0, align = "center" }
  if addable then
    ui.reparent(ui.Item { width = 36, height = BAR,
      widgets.button { id = sid("add"), accessible_name = "New tab", width = 32, height = 32, icon = "add",
        variant = "flat", anchors = { center_in = true }, on_clicked = function() view.add() end } }, buttons)
  end
  if end_node then
    end_node.anchors = { center_in = true }
    ui.reparent(ui.Item { width = 40, height = BAR, end_node }, buttons)
  end
  local strips = ui.Item { x = start_w, width = room, height = BAR, clip = true, strip(true), (strip(false)) }
  local root = ui.Item { id = id, x = spec.x, y = spec.y, anchors = spec.anchors, width = W, height = BAR,
    shortcuts = view.shortcuts,
    visible = function()
      if spec.autohide == false then return true end
      return (view.count() or 0) > 1 or pinned_count() > 0
    end,
    strips, buttons }
  if spec.start_action_widget then
    spec.start_action_widget.anchors = { center_in = true }
    ui.reparent(ui.Item { width = 40, height = BAR, spec.start_action_widget }, root)
  end
  return root, { node = root }
end
