-- A stepper: a wizard's steps in a row, those done checked, the current
-- one lit, rails between -- a selection (the Selection archetype) of the
-- `steps`.
--
--     local node, stepper = composites.stepper { steps = { "Account", "Profile", "Done" },
--       current = 2, on_current_changed = function(i, step) end }
--
-- A press on a step makes it current, as do the arrows (their sense
-- following the text direction), Home and End; `clickable = false` takes
-- no input. `current` may be a binding; `on_current_changed(i, step)`
-- (`on_changed`) hears each change. The handle: `get_current()`,
-- `set_current(i)` (`go`), `next()`, `prev()`. Ids: `<id>`,
-- `<id>-step-<i>`.
local ui = require("morf.ui")
local widgets = require("lib.kit.widgets")
local tokens = require("lib.kit.tokens")
local style = require("lib.kit.style")
local selection = require("lib.kit.archetypes.selection")
local props = require("lib.kit.props")
local read = props.read

local M = {}

function M.make(spec)
  spec = spec or {}
  local steps = spec.steps or {}
  local n = #steps
  local W = spec.width or 480
  local changed, ready = props.handler(spec, "on_current_changed", "on_changed"), false
  local CIRCLE = 30
  local function step_x(i)
    local w = read(W)
    if n <= 1 then return w / 2 end
    local margin = 44
    return margin + (w - margin * 2) * (i - 1) / (n - 1)
  end
  local titles = {}
  for i, st in ipairs(steps) do
    titles[i] = type(st) == "table" and (st.title or st.label or ("Step " .. i)) or tostring(st)
  end
  local function radius()
    local br = tokens.shape("button_radius") or 9
    return br <= 2 and br or (CIRCLE / 2)
  end

  local function step(i, _, s)
    local function done() return i < (s.state.current or 1) end
    local function active() return s.current() end
    local function ringed() return active() and s.state.visual_focus == true end
    return ui.Item { anchors = { fill = true },
      ui.Rect { x = 44 - CIRCLE / 2, y = 0, width = CIRCLE, height = CIRCLE, radius = radius,
        color = function()
          if done() or active() then return tokens.color("accent_bg")() end
          return tokens.color("card_bg")()
        end,
        border_width = function() return ringed() and 2 or ((done() or active()) and 0 or 1.5) end,
        border_color = function() return ringed() and tokens.role("focus")() or tokens.color("border")() end,
        widgets.image { icon = "check", pixel_size = 16, anchors = { center_in = true },
          visible = done, color = tokens.color("accent_fg") },
        ui.Text { anchors = { fill = true }, visible = function() return not done() end,
          text = tostring(i), font_size = 13, font_weight = 700,
          color = function()
            return active() and tokens.color("accent_fg")() or tokens.color("window_fg")():alpha(style.dark() and 0.65 or 0.6)
          end,
          horizontal_alignment = "center", vertical_alignment = "center" } },
      ui.Text { x = 0, y = CIRCLE + 8, width = 88, height = 22, text = titles[i],
        font_size = 12, font_weight = function() return active() and 700 or 500 end,
        color = function()
          if active() then return tokens.color("window_fg")() end
          return tokens.color("window_fg")():alpha(done() and 0.85 or 0.55)
        end,
        horizontal_alignment = "center", vertical_alignment = "center", elide = "right" } }
  end

  local enabled = spec.enabled
  if spec.clickable == false then enabled = false elseif enabled == nil then enabled = true end
  local node, t, ctl = selection.make("stepper", {
    id = spec.id, x = spec.x, y = spec.y, anchors = spec.anchors, visible = spec.visible,
    width = W, height = 68, enabled = enabled,
    items = titles, current = spec.current or 1, orientation = "horizontal",
    item_width = 88, item_height = 66,
    gap = function() return n > 1 and (read(W) - 88 * n) / (n - 1) or 0 end,
    item_id = spec.id and function(i) return spec.id .. "-step-" .. i end or nil,
    delegate = step,
    on_current_changed = function(i) if ready and changed then changed(i, steps[i]) end end,
  })
  ready = true

  for i = 1, n - 1 do
    ui.reparent(ui.Rect {
      x = function() return step_x(i) + CIRCLE / 2 + 6 end,
      y = CIRCLE / 2 - 1,
      width = function() return math.max(1, step_x(i + 1) - step_x(i) - CIRCLE - 12) end,
      height = 2, radius = 1,
      color = function()
        if i < (t.current or 1) then return tokens.color("accent_bg")() end
        return tokens.color("border")()
      end,
    }, node)
  end

  local function go(i)
    if i < 1 or i > n or i == t.current then return end
    ctl.configure("current", i)
    if changed then changed(i, steps[i]) end
  end
  local handle = { node = node, set_current = go, go = go }
  function handle.get_current() return t.current end
  function handle.next() go((t.current or 1) + 1) end
  function handle.prev() go((t.current or 1) - 1) end
  props.keep(node, handle)
  return node, handle
end

return M
