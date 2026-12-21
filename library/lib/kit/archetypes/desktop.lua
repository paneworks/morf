-- What the shell archetypes (lib.kit.archetypes.panel, app_dock, launcher,
-- ...) share: a control whose own nodes ride in the skin's `content` slot
-- and survive a theme switch, the countdown an archetype keeps by
-- `advance`, and a strip of items each drawn by the skin's builder.
local ui = require("morf.ui")
local control = require("lib.kit.control")
local props = require("lib.kit.props")

local M = {}

local function value(v) if type(v) == "function" then return v() end return v end
M.value = value

--- A copy of `spec` with `widget` set, for `control.make`.
function M.full(widget, spec)
  local out = {}
  for k, v in pairs(spec or {}) do out[k] = v end
  out.widget = widget
  return out
end

--- `control.make` with `holder`, the item `extra.children` go in, kept in
--- the skin's `content` slot; `extra.held` nodes outlive their slots too.
--- `extra.clock` names the live field holding the ms before `"advance"`
--- is sent (-1: none), stale once `t.serial` moves. Returns the node, `t`,
--- the control's handle and `holder`.
function M.make(archetype, widget, spec, extra)
  extra = extra or {}
  local timer
  local holder = ui.Item { anchors = { fill = true },
    on_destroyed = function() if timer then timer:cancel() timer = nil end end }
  for _, child in ipairs(extra.children or {}) do ui.reparent(child, holder) end
  local root, t, ctl = control.make(archetype, widget, spec, {
    children = { holder }, held = { holder, table.unpack(extra.held or {}) }, props = extra.props, state = extra.state, keeps = extra.keeps,
    builders = extra.builders, voice = extra.voice,
    on_rebuild = function(builders, live, send, slots)
      if slots.content then ui.reparent(holder, slots.content) end
      if extra.on_rebuild then extra.on_rebuild(builders, live, send, slots) end
    end,
  })
  if extra.clock then
    morf.effect("kit.desktop.clock." .. ctl.id, function()
      local ms, mark = t[extra.clock] or -1, t.serial
      if timer then timer:cancel() timer = nil end
      if ms >= 0 then
        timer = morf.time.timer(math.max(1, math.ceil(ms)), function()
          timer = nil
          if t.serial == mark then ctl.send("advance", ms) end
        end, false)
      end
    end, { owner = holder })
  end
  return root, t, ctl, holder
end

--- A list in the live state (`",2,5,"`) as a table of numbers.
function M.numbers(list)
  local out = {}
  for n in tostring(list or ""):gmatch("-?%d+") do out[#out + 1] = tonumber(n) end
  return out
end

--- A strip of `count()` items in `o.parent`, each an area drawn by
--- `o.build(i, s)`, made again when the count, `o.vertical()`,
--- `o.columns()` or `o.again()` changes; `s` gives `hovered()`,
--- `pressed()`, `area` and each of `o.state` (`s.current()`). `o.size(i)`
--- is an item's width and height, `o.gap` the room between, `o.place` the
--- strip's properties; `o.at(i)`, when given, is an item's x and y in a
--- plain item instead; `o.role`, `o.name(i)`, `o.id(i)` name items.
--- `o.on_hover(i)` (0: left), `o.on_press(i, button, x, y)` and
--- `o.on_activate(i, button)` hear `o.buttons` (`{ "left" }`),
--- `o.on_long_press(i)` a long press; `o.props(i)` gives an area more
--- properties, and `o.fill(i, s)` a node over the face. Returns a
--- function giving the strip's box.
function M.strip(o)
  local box, made = nil, 0
  local function build()
    if box then ui.destroy(box, true) end
    local items, columns = {}, value(o.columns) or 0
    for i = 1, value(o.count) or 0 do
      local area, button
      local s = { index = i,
        hovered = function() return area ~= nil and area.hovered == true end,
        pressed = function() return area ~= nil and area.pressed == true end }
      for k, f in pairs(o.state or {}) do s[k] = function() return f(i) end end
      local w, h = o.size(i)
      local x, y
      if o.at then x, y = o.at(i) end
      local area_props = {
        id = o.id and o.id(i) or nil, x = x, y = y, width = w, height = h, cursor = "pointer", accepted_buttons = o.buttons,
        accessible_role = o.role, accessible_name = o.name and o.name(i) or nil,
        on_entered = o.on_hover and function() o.on_hover(i) end or nil,
        on_exited = o.on_hover and function() o.on_hover(0) end or nil,
        on_pressed = function(px, py, _, _, b)
          button = b or "left"
          if o.on_press then o.on_press(i, button, px, py) end
        end,
        on_clicked = o.on_activate and function() o.on_activate(i, button or "left") end or nil,
        on_long_pressed = o.on_long_press and function() o.on_long_press(i) end or nil,
      }
      for k, v in pairs(o.props and o.props(i) or {}) do
        if area_props[k] == nil then area_props[k] = v end
      end
      area = ui.MouseArea(area_props)
      s.area = area
      local face = o.build and o.build(i, s)
      if face then ui.reparent(face, area) end
      local own = o.fill and o.fill(i, s)
      if own then ui.reparent(own, area) end
      items[i] = area
    end
    local box_props = { gap = value(o.gap) or 0 }
    for k, v in pairs(o.place or {}) do box_props[k] = v end
    for i, item in ipairs(items) do box_props[i] = item end
    if o.at then
      box_props.gap = nil
      box = ui.Item(box_props)
    elseif columns > 0 then
      box_props.columns = columns
      box = ui.Grid(box_props)
    elseif value(o.vertical) then box = ui.Column(box_props)
    else box = ui.Row(box_props) end
    ui.reparent(box, o.parent)
    made = made + 1
  end
  morf.effect("kit.desktop.strip." .. tostring(o), function()
    value(o.count) value(o.vertical) value(o.columns)
    if o.again then o.again() end
    props.untracked(build)
  end, { owner = o.parent })
  return function() return box end
end

return M
