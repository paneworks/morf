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
-- its length. Return submits, Escape clears; the input is read only while
-- an answer is awaited or the form is locked out. `width` (300),
-- `field_height` (40), `padding` (12), `field_inset` (12). The skin
-- draws `background`, `field` (the input's box, shaking when `t.shake`
-- moves), `spinner` (while `t.phase` is `"pending"`), `error`
-- (`t.error`), `fingerprint` (by `t.finger`, when `t.fingerprint`) and
-- `content`. `form.finger(state)` passes on the reader's state
-- (`"scanning"`, `"no_match"`, `"matched"`), `form.clear()` empties it.
-- Accepted, it gives way through the kit's `unlock` verb, and stands
-- again once the phase moves on.
local ui = require("morf.ui")
local desktop = require("lib.kit.archetypes.desktop")
local tokens = require("lib.kit.tokens")
local gesture = require("lib.kit.gesture")
local motion = require("lib.kit.motion")

local M = {}

function M.make(widget, spec)
  spec = spec or {}
  local pad, field_h = spec.padding or 12, spec.field_height or 40
  local full = desktop.full(widget, spec)
  full.padding, full.field_height = pad, field_h
  local inset = spec.field_inset or 12
  local input, t, ctl
  local function length() return utf8.len(input.text or "") or #(input.text or "") end
  full.on_submitted = function() if spec.on_submitted then spec.on_submitted(input.text) end end
  full.on_accepted = function()
    input.text = ""
    if spec.on_accepted then spec.on_accepted() end
  end
  full.on_cleared = function()
    input.text = ""
    if spec.on_cleared then spec.on_cleared() end
  end
  local body = tokens.type("body") or {}
  input = ui.TextInput { id = spec.id and spec.id .. "-input",
    anchors = { fill = true, left_margin = inset, right_margin = inset + 24 },
    password = true, placeholder = spec.placeholder or "Password", focus = spec.focus ~= false,
    color = tokens.color("window_fg"), placeholder_color = tokens.role("ink_dim"), vertical_alignment = "center",
    font_family = body.family, font_size = body.size, accessible_name = spec.placeholder or "Password",
    on_text_changed = function() if ctl then ctl.send("edited", length()) end end,
    on_accepted = function() if ctl then ctl.send("submit", length()) end end,
    on_escape = function() if ctl then ctl.send("key", "Escape", "") end end }
  local root, holder, placed
  root, t, ctl, holder = desktop.make("AuthForm", widget, full, { held = { input }, clock = "remaining",
    props = { width = spec.width or 300, height = spec.height or (2 * pad + field_h + 24) },
    on_rebuild = function(_, _, _, slots)
      if slots.field then ui.reparent(input, slots.field) placed = true end
    end })
  if not placed then ui.reparent(input, holder) end
  input.read_only = function() return t.phase == "pending" or t.phase == "locked" end
  local opened = false
  morf.effect("kit.auth_form.unlock." .. ctl.id, function()
    local open = t.phase == "accepted"
    if open == opened then return end
    opened = open
    require("lib.kit.props").untracked(function()
      motion.current().unlock(root, { progress = open and 1 or 0,
        release = open and gesture.release(0, 1, 0) or { land = true } })
    end)
  end, { owner = holder })
  local form = { node = root, input = input, t = t, ctl = ctl }
  function form.result(ok, message) ctl.send("result", ok == true, message) end
  function form.finger(state) ctl.send("finger", state) end
  function form.clear() ctl.send("key", "Escape", "") end
  return root, form
end

return M
