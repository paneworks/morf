-- Motion verbs (docs/UI.md, "Motion verbs"), called as `draw.motion`: the
-- current skin chain's, given the one it replaces, else the kit's own. The
-- appearance's motion preset, speed and reduced motion are applied here,
-- once for every kit (`M.style`, `M.follow`).
local morf = require("morf")

local M = {}

M.VERBS = { "travel", "body", "hover", "press", "feedback", "focus", "appear", "pour", "reveal", "edge", "swap",
  "morph", "busy", "busy_bar", "stretch", "change_skin", "dismiss", "overscroll", "arrive", "text_morph", "drag",
  "page", "notify", "unlock", "workspace", "drawer" }
M.FLAGS = { needs_pointer = true, has_feedback = true }

-- Verbs that land at once with motion reduced, each given the verb it
-- stands in for.
local LAND = {}
function LAND.travel(_, node, _, to)
  node.x, node.y, node.width, node.height = to[1], to[2], to[3], to[4]
  return { stop = function() end }
end
function LAND.change_skin(_, _, o)
  if o and o.on_done then o.on_done() end
  return { stop = function() end, go = function() end }
end
-- A gesture verb's release (lib.kit.gesture), put where it goes at once by
-- whichever skin's verb.
local function landing(verb, target, o, ...)
  if o and o.release then
    local landed = {}
    for key, value in pairs(o) do landed[key] = value end
    landed.release = { land = true, on_done = o.release.on_done }
    o = landed
  end
  return verb(target, o, ...)
end
for _, name in ipairs { "dismiss", "overscroll", "arrive", "drag", "page", "notify", "unlock", "workspace" } do
  LAND[name] = landing
end
-- A spinner keeps turning with motion reduced, on a timer while it is
-- active (`SPIN`: ms a turn, ms a tick).
local SPIN = { period = 1200, tick = 33 }
function LAND.busy(verb, size, color, props)
  local node = verb(size, color, props)
  if node == nil then return node end
  local active = props and props.active
  local turn = 0
  require("morf.ui").reparent(require("morf.ui").Timer { interval = SPIN.tick, ["repeat"] = true,
    running = function()
      if type(active) == "function" then return active() ~= false end
      return active ~= false
    end,
    on_triggered = function()
      turn = (turn + 360 * SPIN.tick / SPIN.period) % 360
      node.rotation = turn
    end }, node)
  return node
end

--- The appearance's `motion` presets: how fast each runs time against
--- balanced (`tempo`) and how far it moves a spring's damping ratio
--- (`bounce`), keeping it within 0.3 to 1 unless it starts outside.
M.PRESETS = {
  calm = { tempo = 0.8, bounce = 0.2 },
  balanced = { tempo = 1, bounce = 0 },
  playful = { tempo = 1.25, bounce = -0.18 },
}

--- How motion runs now, from the appearance (followed in a binding):
--- `{ preset, speed, reduced, rate, bounce }`, `rate` the speed times the
--- preset's tempo, 0 with motion reduced.
function M.style()
  local appearance = require("lib.kit.appearance")
  local name = appearance.get("motion")
  local preset = M.PRESETS[name] or M.PRESETS.balanced
  local reduced, speed = appearance.reduced(), appearance.get("speed")
  return { preset = M.PRESETS[name] and name or "balanced", speed = speed, reduced = reduced,
    rate = reduced and 0 or speed * preset.tempo, bounce = preset.bounce }
end

-- A spring's damping ratio moved by `bounce`.
local function bounced(ratio, bounce)
  if bounce > 0 then return math.max(ratio, math.min(1, ratio + bounce)) end
  if bounce < 0 then return math.min(ratio, math.max(0.3, ratio + bounce)) end
  return ratio
end

--- `timing` (a tween `{ duration, easing }`, or a spring: a token or a
--- `ui.spring`) as `style` (`M.style()` by default) bends it: a copy, a
--- spring's damping ratio moved by the preset's bounce, `{ duration = 0 }`
--- with motion reduced. Time itself runs at the style's rate in the engine
--- (`morf.animation.speed`), so a duration stays as written.
function M.styled(timing, style)
  style = style or M.style()
  if style.reduced then return { duration = 0 } end
  local out = {}
  for k, v in pairs(timing) do out[k] = v end
  if (timing.kind == "spring" or timing.stiffness) and style.bounce ~= 0 then
    local mass, stiffness = timing.mass or 1, timing.stiffness or 180
    local critical = 2 * math.sqrt(mass * stiffness)
    local ratio = timing.damping_ratio or (timing.damping or 18) / critical
    out.damping, out.damping_ratio = bounced(ratio, style.bounce) * critical, nil
  end
  return out
end

--- How long on the wall clock motion of `ms` takes at the style's rate:
--- 0 with motion reduced, half as long at a rate of 2.
function M.wall(ms, style)
  style = style or M.style()
  if style.rate <= 0 then return 0 end
  return ms / style.rate
end

--- A `ui.spring` of `spec` bent by the style (`M.styled`).
function M.spring(spec, style)
  local bent = M.styled(spec, style)
  if bent.duration then return bent end
  return require("morf.ui").spring(bent)
end

local followers = setmetatable({}, { __mode = "k" })
local following = false

-- Sets the engine's rate and restyles every kit that follows the style.
local function apply(style)
  if morf.animation and morf.animation.speed then morf.animation.speed(style.rate) end
  for theme, restyle in pairs(followers) do restyle(theme, style) end
end

--- Has `theme` follow the style: `restyle(theme, style)` now and whenever
--- the appearance's `motion`, `speed` or reduced motion change, which
--- also set how fast the engine runs every motion of this process.
function M.follow(theme, restyle)
  local untracked = require("lib.kit.props").untracked
  followers[theme] = restyle
  untracked(function() restyle(theme, M.style()) end)
  if following then return end
  following = true
  morf.effect("kit.motion.style", function()
    local style = M.style()
    untracked(function() apply(style) end)
  end)
end

--- `own` (the kit's verbs) under the current skin's; `reduced()` lands some.
function M.bind(own, reduced)
  local skin = require("lib.kit.skin")
  local out = {}
  for _, name in ipairs(M.VERBS) do
    local base, land = own[name], LAND[name]
    local function chosen(...)
      local verb = skin.verb(name)
      if verb then return verb(base, ...) end
      return base(...)
    end
    out[name] = function(...)
      if land and reduced() then return land(chosen, ...) end
      return chosen(...)
    end
  end
  return out
end

--- The base verbs bound as `draw.motion`, once per kit; returns them.
function M.attach(theme, draw)
  if draw.motion == nil then
    draw.motion = M.bind(require("skins.base.motion")(theme, draw), function() return theme.reduced end)
  end
  return draw.motion
end

local fallback
--- The installed kit's verbs, else the default kit's.
function M.current()
  local ok, kit = pcall(require, "kit")
  if ok and type(kit) == "table" and type(kit.motion) == "table" then return kit.motion end
  fallback = fallback or require("lib.kit.skins.default").make { use = false }
  return fallback.motion
end

--- Whether the active skin tracks live pointer coordinates on hover.
function M.needs_pointer() return require("lib.kit.skin").verb("needs_pointer") == true end

--- Whether the active skin draws a pointer/press feedback overlay.
function M.has_feedback()
  local skin = require("lib.kit.skin")
  local flag = skin.verb("has_feedback")
  if flag ~= nil then return flag == true end
  return skin.verb("feedback") ~= nil
end

return M
