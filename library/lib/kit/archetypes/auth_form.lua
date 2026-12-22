-- Password forms (the AuthForm archetype): a lock screen's or a polkit
-- agent's -- a submit that waits for its answer, a shake and a message
-- when refused, a lockout after too many tries, a fingerprint reader's
-- state beside the field.
--
--     local node, form = widgets.lock_form {
--       placeholder = "Password", fingerprint = true, max_attempts = 5,
--       on_submitted = function(password) check(password, form.result) end,
--       on_accepted = function() unlock() end,
--     }
--     form.result(false, "Wrong password")    -- the answer: accepted, message
--
-- The password stays in its input (`form.input`); the archetype hears only
-- its length (`t.length`), which the skin marks: up to `dots` (16) marks
-- `dot_size` (10) square, `dot_gap` (4) apart from the field's inset,
-- each drawn by the `dot(i, s)` builder (`s.on()`: typed that far) and
-- named `<id>-dot-<i>`. Return submits, Escape clears; the input is read
-- only while an answer is awaited or the form is locked out. `width`
-- (300), `field_height` (40), `padding` (12), `field_inset` (12),
-- `font_size` (the body type's: the input's and its placeholder's). The
-- skin draws `background`, `field` (the input's box, shaking when
-- `t.shake` moves), `dot`, `spinner` (while `t.phase` is
-- `"pending"`), `error` (`t.error`), `fingerprint` (by `t.finger`,
-- when `t.fingerprint`) and `content`. `form.finger(state)` passes on
-- the reader's state (`"scanning"`, `"no_match"`, `"matched"`),
-- `form.clear()` empties it (at once, even while it waits; its phase too
-- when nothing is awaited), `form.ask()` puts another question after a
-- wait or a verdict. Accepted, it gives way through the kit's `unlock`
-- verb, and stands again once the phase moves on.
--
-- With `length` (a function) the password is the host's: the form takes
-- no focus and its input stays empty, the placeholder shown while
-- `length()` is 0; the form follows `length()`, and `form.submit(n)`
-- submits (`n`, the length, `length()` by default) where Return would.
local ui = require("morf.ui")
local desktop = require("lib.kit.archetypes.desktop")
local tokens = require("lib.kit.tokens")
local gesture = require("lib.kit.gesture")
local motion = require("lib.kit.motion")
local props = require("lib.kit.props")

local M = {}

function M.make(widget, spec)
  spec = spec or {}
  local pad, field_h = spec.padding or 12, spec.field_height or 40
  local full = desktop.full(widget, spec)
  full.padding, full.field_height, full.length, full.font_size = pad, field_h, nil, nil
  local inset = spec.field_inset or 12
  local host = spec.length
  local input, t, ctl
  local function length()
    if host then return math.max(0, math.floor(tonumber(desktop.value(host)) or 0)) end
    return utf8.len(input.text or "") or #(input.text or "")
  end
  -- Empties the input, and the length the archetype holds of it.
  local function empty()
    input.text = ""
    if not host and ctl then ctl.send("edited", 0) end
  end
  full.on_submitted = function() if spec.on_submitted then spec.on_submitted(input.text) end end
  full.on_accepted = function()
    empty()
    if spec.on_accepted then spec.on_accepted() end
  end
  full.on_cleared = function()
    empty()
    if spec.on_cleared then spec.on_cleared() end
  end
  local body = tokens.type("body") or {}
  local placeholder = spec.placeholder or "Password"
  input = ui.TextInput(require("lib.kit.tokens").fit_text({ id = spec.id and spec.id .. "-input",
    anchors = { fill = true, left_margin = inset, right_margin = inset + 24 },
    password = true, placeholder = placeholder, focus = not host and spec.focus ~= false,
    enabled = not host, tab_navigation = not host, color = "transparent", caret_visible = false,
    placeholder_color = tokens.role("ink_dim"), vertical_alignment = "center",
    font_family = body.family, font_size = spec.font_size or body.size, accessible_name = placeholder,
    on_text_changed = function() if ctl and not host then ctl.send("edited", length()) end end,
    on_accepted = function() if ctl then ctl.send("submit", length()) end end,
    on_escape = function() if ctl then ctl.send("key", "Escape", "") end end }))
  -- The marks of the typed length, each a holder the skin's `dot` fills.
  local size, gap = spec.dot_size or 10, spec.dot_gap or 4
  local dots, faces = {}, {}
  for i = 1, spec.dots or 16 do
    dots[i] = ui.Item { id = spec.id and (spec.id .. "-dot-" .. i), width = size, height = size, visible = false }
  end
  local marks = ui.Row { anchors = { left = true, vertical_center = true, left_margin = inset }, gap = gap,
    table.unpack(dots) }
  local waiting
  local function dress(builders)
    for i, holder in ipairs(dots) do
      if faces[i] then ui.destroy(faces[i], true) faces[i] = nil end
      local face = builders.dot and builders.dot(i, { index = i, on = function() return (t.length or 0) >= i end })
      if face then ui.reparent(face, holder) faces[i] = face end
    end
  end
  local root, holder, placed
  root, t, ctl, holder = desktop.make("AuthForm", widget, full, { held = { input, marks }, clock = "remaining",
    builders = { dot = true },
    props = { width = spec.width or 300, height = spec.height or (2 * pad + field_h + 24),
      focus_policy = host and "none" or nil },
    on_rebuild = function(builders, _, _, slots)
      if slots.field then
        ui.reparent(input, slots.field)
        ui.reparent(marks, slots.field)
        placed = true
      end
      if t then dress(builders) else waiting = builders end
    end })
  if not placed then
    ui.reparent(input, holder)
    ui.reparent(marks, holder)
  end
  for i, mark in ipairs(dots) do mark.visible = function() return (t.length or 0) >= i end end
  if waiting then dress(waiting) end
  input.read_only = function() return host ~= nil or t.phase == "pending" or t.phase == "locked" end
  if host then
    input.placeholder = function() return (t.length or 0) == 0 and desktop.value(placeholder) or "" end
    morf.effect("kit.auth_form.length." .. ctl.id, function()
      local n = length()
      props.untracked(function() ctl.send("edited", n) end)
    end, { owner = holder })
  end
  local opened = false
  morf.effect("kit.auth_form.unlock." .. ctl.id, function()
    local open = t.phase == "accepted"
    if open == opened then return end
    opened = open
    props.untracked(function()
      motion.current().unlock(root, { progress = open and 1 or 0,
        release = open and gesture.release(0, 1, 0) or { land = true } })
    end)
  end, { owner = holder })
  local form = { node = root, input = input, t = t, ctl = ctl }
  function form.result(ok, message) ctl.send("result", ok == true, message) end
  function form.finger(state) ctl.send("finger", state) end
  function form.clear()
    empty()
    ctl.send("key", "Escape", "")
  end
  function form.ask() ctl.send("asked") end
  function form.submit(n) ctl.send("submit", n or length()) end
  return root, form
end

return M
