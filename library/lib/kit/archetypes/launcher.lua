-- Launchers (the Launcher archetype): a query field over the results it
-- finds -- an application launcher, a run prompt.
--
--     widgets.launcher {
--       results = function() return query:get() == "" and {} or apps end, -- { title, subtitle, icon }
--       placeholder = "Search", width = 520, rows = 8,
--       on_query_changed = function(text) query:set(text) end,
--       on_activated = function(i) launch(i) end,
--       on_dismissed = function() close() end,
--     }
--
-- Typing goes to the query field, which keeps the keyboard; Up and Down
-- (Tab, Ctrl+N and Ctrl+P too) walk the results, Page Up and Page Down by
-- a page, Return opens the current one, Escape clears the query, then
-- closes. A press on a result opens it. The skin draws `background`,
-- `field` (the query's box, which the input goes in, `field_inset` (40)
-- from its start), `highlight` (on the current result, at `t.current_y`),
-- `result(i, entry, s)` for each result and `empty` (while nothing is
-- found). It lays out `padding` (12) round, `field_height` (44),
-- `spacing` (8) under the field and `row_height` (44) for each of
-- `rows` (8) results, scrolled by `t.scroll` rows. Returns the node, the
-- input, `t` and the control's handle.
local ui = require("morf.ui")
local control = require("lib.kit.control")
local desktop = require("lib.kit.archetypes.desktop")
local tokens = require("lib.kit.tokens")

local M = {}
local value = desktop.value

function M.make(widget, spec)
  spec = spec or {}
  local pad, field_h, gap = spec.padding or 12, spec.field_height or 44, spec.spacing or 8
  local row_h, rows = spec.row_height or 44, spec.rows or 8
  local full = desktop.full(widget, spec)
  full.padding, full.field_height, full.spacing, full.row_height, full.rows = pad, field_h, gap, row_h, rows
  local function list() return value(spec.results) or {} end
  full.count = function() return #list() end
  local input, t, ctl
  full.on_query_changed = function(text)
    if input.text ~= text then input.text = text end
    if spec.on_query_changed then spec.on_query_changed(text) end
  end
  local body = tokens.type("body") or {}
  input = ui.TextInput { id = spec.id and spec.id .. "-query",
    anchors = { fill = true, left_margin = spec.field_inset or 40, right_margin = 12 },
    text = value(spec.query) or "", placeholder = spec.placeholder or "Search", focus = spec.focus ~= false,
    color = tokens.color("window_fg"), placeholder_color = tokens.role("ink_dim"), vertical_alignment = "center",
    font_family = body.family, font_size = body.size, accessible_name = spec.placeholder or "Search",
    on_text_changed = function(text) if ctl then ctl.send("query", text) end end,
    on_accepted = function() if ctl then ctl.send("key", "Return", "") end end,
    on_escape = function() if ctl then ctl.send("key", "Escape", "") end end,
    on_key_pressed = function(_, text, modifiers, _, name)
      return ctl ~= nil and ctl.send("key", name or "", modifiers or "", text or "").handled == true
    end }
  local builders_now, again = {}, morf.signal("kit.launcher.again." .. tostring(full), 0)
  local top = pad + field_h + gap
  local root, holder, placed
  root, t, ctl, holder = desktop.make("Launcher", widget, full, { held = { input },
    state = { scroll = 0, current_y = top },
    props = { width = spec.width or 520, height = spec.height or (top + rows * row_h + pad) },
    builders = { result = true },
    on_rebuild = function(builders, _, _, slots)
      builders_now = builders
      if slots.field then ui.reparent(input, slots.field) placed = true end
      again:set(again:get() + 1)
    end })
  if not placed then ui.reparent(input, holder) end
  morf.effect("kit.launcher.scroll." .. ctl.id, function()
    local at, first = math.max(1, t.current), t.scroll
    if at <= first then first = at - 1 elseif at > first + rows then first = at - rows end
    first = math.max(0, math.min(first, math.max(0, t.count - rows)))
    if first ~= t.scroll then t.scroll = first end
    t.current_y = top + (at - 1 - first) * row_h
  end, { owner = holder })
  local view = ui.Item { x = pad, y = top, width = function() return (root.layout_width or 0) - 2 * pad end,
    height = rows * row_h, clip = true }
  ui.reparent(view, holder)
  local item_role = select(2, control.roles("Launcher", widget))
  desktop.strip { parent = view, count = function() return t.count end, vertical = true,
    place = { y = function() return -t.scroll * row_h end }, role = item_role,
    again = function() again:get() list() end,
    size = function() return function() return view.layout_width or 0 end, row_h end,
    name = function(i) local e = list()[i] or {} return tostring(e.title or e.name or "") end,
    id = spec.id and function(i) return spec.id .. "-result-" .. i end or nil,
    state = { current = function(i) return t.current == i end },
    build = function(i, s) return builders_now.result and builders_now.result(i, list()[i] or {}, s) end,
    on_hover = function(i) if i > 0 then ctl.send("hover", i) end end,
    on_activate = function(i) ctl.send("activate", i) end }
  return root, input, t, ctl
end

return M
