-- A menu bar: the titles of `menus` in a row, each opening its popover
-- menu -- a selection (the Selection archetype) of the titles.
--
--     local node, bar = composites.menu_bar { width = 420, menus = {
--       { label = "File", items = { { label = "New", on_clicked = new } } },
--     } }
--
-- A press on a title, Return, Space or Down opens its menu; Left and Right
-- move between the titles (their sense following the text direction),
-- and while a menu is open the pointer over another title opens that one.
-- The handle: `open(i)`, `close()`, `get_open()` (the open menu's
-- index, 0 for none). Ids: `<id>`, `<id>-item-<i>` (or a menu's `id`),
-- `<id>-menu-<i>`.
local morf = require("morf")
local ui = require("morf.ui")
local popup = require("lib.kit.archetypes.popup")
local selection = require("lib.kit.archetypes.selection")
local tokens = require("lib.kit.tokens")
local style = require("lib.kit.style")
local props = require("lib.kit.props")

local M = {}

function M.make(spec)
  spec = spec or {}
  local H = spec.height or 34
  local menus = spec.menus or {}
  local active_idx = morf.signal("kit.menubar.active." .. tostring(spec), 0)
  local popups = {}
  local buttons = {}

  local function close_all()
    local cur = active_idx:get()
    if cur > 0 and popups[cur] then popups[cur].close() end
    active_idx:set(0)
  end

  local function open_index(i)
    local cur = active_idx:get()
    if cur == i then close_all() return end
    if cur > 0 and popups[cur] then popups[cur].close() end
    local entry = menus[i]
    if not entry then return end
    if not popups[i] then
      popups[i] = popup.make("popover_menu", {
        id = spec.id and (spec.id .. "-menu-" .. i) or nil,
        items = entry.items or {},
        width = entry.width or 210,
        placement = "bottom-start",
        gap = 4,
        on_closed = function()
          if active_idx:get() == i then active_idx:set(0) end
        end,
      })
    end
    active_idx:set(i)
    popups[i].open(buttons[i])
  end

  local titles, widths = {}, 0
  for i, entry in ipairs(menus) do
    local lbl = tostring(entry.label or "")
    local bw = math.max(46, math.ceil(((utf8 and utf8.len(lbl)) or #lbl) * 8.2) + 20)
    titles[i] = { label = lbl, width = bw, height = H - 6 }
    widths = widths + bw + (i > 1 and 2 or 0)
  end

  local function title(i, value, s)
    buttons[i] = s.area
    return ui.Item { anchors = { fill = true },
      ui.Rect { anchors = { fill = true },
        radius = function() return math.min(tokens.shape("button_radius") or 6, 6) end,
        color = function()
          local fg = tokens.color("window_fg")()
          if active_idx:get() == i then return fg:alpha(style.dark() and 0.16 or 0.12) end
          if s.hovered() then return fg:alpha(style.dark() and 0.09 or 0.07) end
          return fg:alpha(0)
        end,
        border_width = function() return s.current() and s.state.visual_focus and 2 or 0 end,
        border_color = tokens.role("focus") },
      ui.Text { anchors = { fill = true }, text = value.label, font_size = 13, font_weight = 500,
        color = tokens.color("window_fg"), horizontal_alignment = "center", vertical_alignment = "center" } }
  end

  local strip, t
  strip, t = selection.make("menu_bar", {
    x = 6, anchors = { vertical_center = true }, width = widths, height = H - 6,
    items = titles, orientation = "horizontal", gap = 2, press_activates = true,
    accessible_name = spec.accessible_name,
    item_id = function(i) return menus[i].id or (spec.id and (spec.id .. "-item-" .. i)) or nil end,
    delegate = title,
    on_activated = open_index,
    on_key_pressed = function(_, _, _, _, name)
      if (name == "Down" or name == "space") and t.current > 0 then open_index(t.current) return true end
      return false
    end,
  })
  morf.effect("kit.menubar.hover." .. tostring(strip), function()
    local over, open = t.hover, active_idx:get()
    if open > 0 and over > 0 and over ~= open then props.untracked(open_index, over) end
  end, { owner = strip })

  local bar = ui.Rect {
    id = spec.id, x = spec.x, y = spec.y, anchors = spec.anchors, visible = spec.visible,
    width = spec.width or 420, height = H,
    radius = function() return math.min(tokens.shape("card_radius") or 8, 8) end,
    color = tokens.color("headerbar_bg"),
    border_width = 1, border_color = tokens.color("border"),
    strip,
  }

  local handle = { node = bar, open = open_index, close = close_all }
  function handle.get_open() return active_idx:get() end
  props.keep(bar, handle)
  return bar, handle
end

return M
