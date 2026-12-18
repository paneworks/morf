-- The material skin's motion verbs (lib.kit.motion), halo's Material You:
-- a menu or a popover opens from 0.87 x 0.72 of itself about the side it
-- hangs from on a spring that overshoots a little; a control or an entry
-- ripples out of a press; every other verb is the base skin's SDF motion.
local ui = require("morf.ui")

local M = { needs_pointer = false, has_feedback = true }

local function role(name, alpha) return require("lib.kit.tokens").role(name, alpha) end
local function get(v) if type(v) == "function" then return v() end return v end

--- halo's ripple over a control or an entry (`t` its live state): `o.ink`
--- (the foreground by default) at 17 %, poured out of where a press went
--- down past the far corner and fading once it is let go, inside corners
--- of `o.radius` (12).
function M.feedback(_, t, o)
  o = o or {}
  local ink = o.ink or role("ink")
  local radius = o.radius or 12
  local ripple = require("lib.kit.motion").current().press(t, function() return get(radius) end,
    function() return get(ink):alpha(0.17) end, function() return get(ink):alpha(0) end)
  return ui.Item { anchors = { fill = true }, z = 30, ripple }
end

local ANCHORED = { popover_menu = true, popover_menu_bar = true, popover = true, dropdown = true }

--- A menu or popover from 0.87 x 0.72 of itself; anything else as the base
--- skin has it.
function M.appear(base, widget, spec, state)
  local out = base(widget, spec, state)
  if not ANCHORED[widget] or require("lib.kit.appearance").reduced() then return out end
  local spring = ui.spring { stiffness = 420, damping = 34 }
  out.scale = 1
  out.translate_x, out.translate_y = 0, 0
  out.scale_x = function() return state.open() and 1 or 0.87 end
  out.scale_y = function() return state.open() and 1 or 0.72 end
  out.behavior.scale_x, out.behavior.scale_y = spring, spring
  return out
end

return M
