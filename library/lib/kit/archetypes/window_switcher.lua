-- Window switchers (the WindowSwitcher archetype): Alt+Tab -- opened on
-- the window used before the current one, stepped through while the
-- modifier is held, committed when it is let go.
--
--     local node, t, ctl = widgets.window_switcher {
--       windows = { { title = "Inbox", app = "Mail", icon = "mail" }, { title = "Notes" } },
--       on_activated = function(i) focus(i) end,
--     }
--     ctl.open(1)          -- Alt+Tab; ctl.open(-1) for Alt+Shift+Tab
--
-- While open it has the keys: Tab and the arrows step, Home and End, Return
-- commits, Escape cancels (`ctl.cancel()` from elsewhere), and letting go
-- of Alt or Super commits (`ctl.release()` says so from elsewhere) unless
-- `hold` (true) is false; a press on a window commits it. Each window shows its
-- `picture` (a file, or an icon theme's name), else its symbolic `icon`.
-- The windows stand in a row, or rows of `columns`, `item_width` by
-- `item_height` (120 by 120), `spacing` (8) apart, `padding` (16) round,
-- over a `title_height` (32) line; `place(i)` instead gives window `i`'s
-- box, `x, y, width, height` (numbers or bindings). The skin draws
-- `background`, `highlight` (at `t.current_x`, `t.current_y`,
-- `t.current_width` by `t.current_height`), `item(i, entry, s)` for each
-- window, `title` (the current one's, `t.title`) and `content`. It is
-- there while `t.open`. Ids: `<id>-window-<i>`.
local control = require("lib.kit.control")
local desktop = require("lib.kit.archetypes.desktop")

local M = {}
local value = desktop.value

function M.make(widget, spec)
  spec = spec or {}
  local iw, ih = spec.item_width or 120, spec.item_height or 120
  local gap, pad, title_h = spec.spacing or 8, spec.padding or 16, spec.title_height or 32
  local full = desktop.full(widget, spec)
  full.item_width, full.item_height, full.spacing, full.padding, full.title_height = iw, ih, gap, pad, title_h
  local function windows() return value(spec.windows) or {} end
  full.count = function() return #windows() end
  local root, t, ctl, holder
  full.on_opened = function()
    morf.focus.set(root, true)
    if spec.on_opened then spec.on_opened() end
  end
  local builders_now, again = {}, morf.signal("kit.window_switcher.again." .. tostring(full), 0)
  root, t, ctl, holder = desktop.make("WindowSwitcher", widget, full, {
    state = { title = "", current_x = pad, current_y = pad, current_width = iw, current_height = ih },
    builders = { item = true },
    props = { on_key_released = function(_, _, _, _, name)
      if value(spec.hold) == false then return end
      if name and (name:match("^Alt") or name:match("^Super")) then ctl.send("release") end
    end },
    on_rebuild = function(builders)
      builders_now = builders
      again:set(again:get() + 1)
    end })
  local function per_row() return t.columns > 0 and t.columns or math.max(1, t.count) end
  local function rows() return math.max(1, math.ceil(t.count / per_row())) end
  if spec.width == nil then root.width = function() return per_row() * iw + (per_row() - 1) * gap + 2 * pad end end
  if spec.height == nil then root.height = function() return rows() * ih + (rows() - 1) * gap + 2 * pad + title_h end end
  if spec.visible == nil then root.visible = function() return t.open end end
  morf.effect("kit.window_switcher.current." .. ctl.id, function()
    local at = math.max(1, t.current) - 1
    if spec.place then
      local x, y, w, h = spec.place(at + 1)
      t.current_x, t.current_y = value(x) or 0, value(y) or 0
      t.current_width, t.current_height = value(w) or iw, value(h) or ih
    else
      local column, row = at % per_row(), math.floor(at / per_row())
      t.current_x, t.current_y = pad + column * (iw + gap), pad + row * (ih + gap)
    end
    local entry = windows()[t.current] or {}
    t.title = tostring(entry.title or entry.name or "")
  end, { owner = holder })
  local item_role = select(2, control.roles("WindowSwitcher", widget))
  desktop.strip { parent = holder, count = function() return t.count end, gap = gap,
    columns = function() return t.columns > 0 and t.columns or 0 end,
    place = spec.place and { anchors = { fill = true } } or { x = pad, y = pad }, role = item_role,
    again = function() again:get() windows() end,
    at = spec.place and function(i) local x, y = spec.place(i) return x, y end or nil,
    size = function(i)
      if not spec.place then return iw, ih end
      local _, _, w, h = spec.place(i)
      return w, h
    end,
    name = function(i) local e = windows()[i] or {} return tostring(e.title or e.name or "") end,
    id = spec.id and function(i) return spec.id .. "-window-" .. i end or nil,
    state = { current = function(i) return t.current == i end },
    build = function(i, s) return builders_now.item and builders_now.item(i, windows()[i] or {}, s) end,
    on_hover = function(i) if i > 0 then ctl.send("hover", i) end end,
    on_activate = function(i) ctl.send("activate", i) end }
  ctl.open = function(direction) ctl.send("open", direction or 1) end
  ctl.release = function() ctl.send("release") end
  ctl.cancel = function() ctl.send("cancel") end
  return root, t, ctl
end

return M
