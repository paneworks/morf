-- Greeters (the Greeter archetype): a login screen's choice of user and
-- session; the password is an auth form's, given as `form`.
--
--     widgets.greeter {
--       users = { { name = "Ada", avatar = "/var/lib/AccountsService/icons/ada" } },
--       sessions = { "GNOME", "Sway" }, form = (widgets.lock_form {}),
--       on_user_changed = function(i) end, on_session_changed = function(i) end,
--       on_user_activated = function(i) end,
--     }
--
-- The users stand in a row, `user_size` (96) square, `spacing` (16)
-- apart: a press chooses one, as do Left and Right (Home, End); a press on
-- the one chosen activates it (`on_user_activated`). Under them goes
-- `form`; under that, the session, `session_height` (32) tall: a press
-- goes on to the next, as does Alt+Down (Alt+Up the one before). The skin
-- draws `background`, `user(i, entry, s)` for each user
-- (`s.current()`), `session` (the session's name: `t.session_name`) and
-- `content`. Ids: `<id>-user-<i>`, `<id>-session`. It returns its node,
-- `t`, its handle and the session's area, which a host may place elsewhere.
local ui = require("morf.ui")
local control = require("lib.kit.control")
local desktop = require("lib.kit.archetypes.desktop")

local M = {}
local value = desktop.value

function M.make(widget, spec)
  spec = spec or {}
  local size, gap, session_h = spec.user_size or 96, spec.spacing or 16, spec.session_height or 32
  local full = desktop.full(widget, spec)
  full.user_size, full.spacing, full.session_height, full.form = size, gap, session_h, nil
  local function users() return value(spec.users) or {} end
  local function sessions() return value(spec.sessions) or {} end
  full.users = function() return #users() end
  full.sessions = function() return #sessions() end
  local root, t, ctl, holder
  local session = ui.MouseArea { id = spec.id and (spec.id .. "-session") or nil, height = session_h,
    cursor = "pointer", accessible_role = "button", accessible_name = "Session",
    on_clicked = function() ctl.send("select_session", t.session % math.max(1, t.sessions) + 1) end }
  local strip_box = ui.Item { height = size }
  local column = ui.Column { anchors = { horizontal_center = true }, gap = gap, align = "center", strip_box }
  if spec.form then ui.reparent(spec.form, column) end
  ui.reparent(session, column)
  local builders_now, again = {}, morf.signal("kit.greeter.again." .. tostring(full), 0)
  root, t, ctl, holder = desktop.make("Greeter", widget, full, { children = { column },
    state = { session_name = "" }, builders = { user = true },
    on_rebuild = function(builders, _, _, slots)
      builders_now = builders
      if slots.session then ui.reparent(slots.session, session) end
      again:set(again:get() + 1)
    end })
  if spec.width == nil then
    root.width = function() return math.max(320, t.users * size + math.max(0, t.users - 1) * gap) end
  end
  if spec.height == nil then root.height = function() return column.layout_height or 0 end end
  strip_box.width = function() return t.users * size + math.max(0, t.users - 1) * gap end
  session.width = function() return root.layout_width or 0 end
  session.visible = function() return t.sessions > 1 end
  morf.effect("kit.greeter.session." .. ctl.id, function()
    local entry = sessions()[t.session]
    t.session_name = type(entry) == "table" and tostring(entry.name or "") or tostring(entry or "")
  end, { owner = holder })
  local item_role = select(2, control.roles("Greeter", widget))
  desktop.strip { parent = strip_box, count = function() return t.users end, gap = gap, role = item_role,
    again = function() again:get() users() end,
    size = function() return size, size end,
    name = function(i) local e = users()[i] or {} return tostring(e.name or e.real_name or "") end,
    id = spec.id and function(i) return spec.id .. "-user-" .. i end or nil,
    state = { current = function(i) return t.user == i end },
    build = function(i, s) return builders_now.user and builders_now.user(i, users()[i] or {}, s) end,
    on_activate = function(i) ctl.send("select_user", i) end }
  return root, t, ctl, session
end

return M
