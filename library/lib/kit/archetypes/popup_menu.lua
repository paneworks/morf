-- A menu's rows: a popover menu's `items`, each a menu item; one with a
-- `submenu` (a list of items, as GMenu's submenu link) opens it as a
-- popover menu beside it. Up and Down walk the rows, Home and End go to
-- the first and the last, typing a row's first letters goes to it, Right
-- opens a submenu and Left closes it; a plain row closes its menu and
-- every menu it was opened from, a checkable one stays open.
local ui = require("morf.ui")
local props = require("lib.kit.props")

local M = {}

local read = props.read

-- How long typed letters are held for the next.
local TYPEAHEAD_MS = 1000

local function usable(item) return read(item.enabled) ~= false and read(item.visible) ~= false end

local function label_of(item)
  local label = read(item.label)
  if label == nil then return "" end
  return tostring(label):gsub("_", ""):lower()
end

--- The rows of `spec.items`, `width` wide inside `pad`; `close(reason)`
--- closes the menu they are in.
function M.rows(spec, close, pad, width)
  local kit = require("lib.kit.widgets")
  local rows = { gap = 0, width = width }
  -- The row under the pointer and each row's box in the popup, for a
  -- theme that draws one hover for the whole menu (`spec.liquid`).
  local hover = morf.signal("kit.popup.hover." .. tostring(spec), 0)
  local heights, nodes, subs = {}, {}, {}
  local function item_width() return math.min(width(), read(spec.item_width) or width()) end
  spec.liquid = { hovered = function() return hover:get() end,
    box = function(i)
      local y = pad
      for k = 1, i - 1 do y = y + heights[k] end
      return { pad, y, item_width(), heights[i] }
    end }
  -- A row run: this menu closes, and those it was opened from.
  local function activated()
    close("activated")
    if spec.close_parent then spec.close_parent() end
  end
  local function submenu_of(i, item)
    if subs[i] then return subs[i] end
    local list = item.submenu
    if type(list) == "table" and list.items then list = list.items end
    subs[i] = require("lib.kit.archetypes.popup").make("popover_menu", {
      id = nodes[i].id and (nodes[i].id .. "-submenu") or nil, items = list, placement = "right-start", gap = 0,
      width = spec.width, item_width = spec.item_width, item_height = spec.item_height,
      padding = spec.padding, close_parent = activated })
    return subs[i]
  end
  spec.close_children = function()
    for _, sub in pairs(subs) do sub.dismiss() end
  end
  for i, item in ipairs(spec.items) do
    local entry = {}
    for k, v in pairs(item) do entry[k] = v end
    entry.id = item.id or (spec.id and (spec.id .. "-item-" .. i)) or nil
    entry.width = item_width
    entry.height = item.height or spec.item_height or 36
    entry.submenu = item.submenu ~= nil or nil
    heights[i] = read(entry.height)
    entry.liquid = { hover = function(on)
      if on then hover:set(i) elseif hover:get() == i then hover:set(0) end
    end }
    local kind = item.checked ~= nil and (item.group and "radio" or "check") or nil
    entry.kind = kind
    local clicked = item.on_clicked
    entry.on_clicked = function(...)
      if clicked then clicked(...) end
      if item.submenu ~= nil then submenu_of(i, item).toggle(nodes[i])
      elseif kind == nil then activated() end
    end
    nodes[i] = kit.menu_item(entry)
    rows[#rows + 1] = nodes[i]
  end
  local function current()
    for i, node in ipairs(nodes) do if node.focused then return i end end
  end
  local function go(i)
    if nodes[i] then morf.focus.set(nodes[i], true) return true end
    return false
  end
  -- The next usable row from `from`, `step` at a time, round the ends.
  local function step(from, by)
    local n = #nodes
    for k = 1, n do
      local i = ((from - 1 + by * k) % n) + 1
      if usable(spec.items[i]) then return i end
    end
  end
  local typed, forget = "", nil
  local function typeahead(letter)
    typed = typed .. letter
    if forget then forget:cancel() end
    forget = morf.time.timer(TYPEAHEAD_MS, function() typed, forget = "", nil end, false)
    local from = current() or 0
    -- (A longer word may still be the row it is on.)
    local first = #typed > 1 and 0 or 1
    for k = first, #nodes - 1 + first do
      local i = ((from - 1 + k) % #nodes) + 1
      if usable(spec.items[i]) and label_of(spec.items[i]):sub(1, #typed) == typed then return go(i) end
    end
    return false
  end
  local keys = {
    Down = function() return go(step(current() or 0, 1)) end,
    Up = function() return go(step(current() or 1, -1)) end,
    Home = function() return go(step(0, 1)) end,
    End = function() return go(step(1, -1)) end,
    Right = function()
      local i = current()
      local item = i and spec.items[i]
      if not (item and item.submenu ~= nil) then return false end
      submenu_of(i, item).open(nodes[i])
      return true
    end,
    Left = function()
      if not spec.close_parent then return false end
      close("closed")
      return true
    end,
  }
  for letter in ("abcdefghijklmnopqrstuvwxyz0123456789"):gmatch(".") do
    keys[letter] = function() return typeahead(letter) end
  end
  rows.shortcuts = require("lib.kit.archetype").own_keys("Popup", keys)
  return ui.Column(rows)
end

return M
