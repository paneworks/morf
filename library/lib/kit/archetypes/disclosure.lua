-- Disclosures (the Disclosure archetype): GtkExpander, GtkRevealer, and
-- the header of an expander row.
--
--     local node, t = disclosure.make("expander", {
--       title = "Advanced", width = 320, header_height = 40,
--       content = ui.Column { ... },         -- shown while expanded
--       expanded = false, group = "settings", -- one open at a time
--       on_toggled = function(open) end,
--     })
--
-- The header is the control: a press, Space or Return toggles, Left and
-- Right close and open. The skin draws `header` (the row's look, given
-- `spec.title`), `indicator` (the chevron) and `background`; the content
-- is the spec's, clipped under the header, the whole growing and shrinking
-- with it. A revealer has no header and takes no focus: `expanded` (a
-- binding) shows its content; `transition_type` ("slide_down") is the
-- skin's to draw.
local ui = require("morf.ui")
local control = require("lib.kit.control")
local props_lib = require("lib.kit.props")

local M = {}

function M.make(widget, spec)
  spec = spec or {}
  local revealer = widget == "revealer"
  local header_h = spec.header_height or (revealer and 0 or 40)
  local content = spec.content or ui.Item {}
  local holder = ui.Item { y = header_h, width = spec.width, clip = true, content }
  local full = {}
  for k, v in pairs(spec) do full[k] = v end
  full.widget, full.content = widget, nil
  local t
  local props = { width = spec.width, clip = true, focus_policy = spec.focus_policy or (revealer and "none" or "tab") }
  for _, k in ipairs { "id", "x", "y", "anchors", "visible", "z" } do props[k] = spec[k] end
  props.height = math.max(1e-3, header_h)
  local root, ctl
  root, t, ctl = control.make("Disclosure", widget, full, { children = { holder }, props = props })
  holder.height = function()
    if t.expanded then return content.layout_height or 0 end
    return math.max(1e-3, math.min(content.layout_height or 0, (root.layout_height or 0) - header_h))
  end
  holder.visible = function() return t.expanded or (root.layout_height or 0) - header_h > 0.5 end
  local last_expanded = t.expanded
  local pending_open, anim, anim_target = false, nil, nil
  local function stop_anim()
    if anim then local a = anim anim, anim_target = nil, nil pcall(function() a:stop() end) end
  end
  local function animate_to(from, to)
    stop_anim()
    if math.abs(to - from) <= 0.5 then root.height = to return end
    anim_target = to
    local ok, handle = pcall(morf.animation.play, {
      { node = root, property = "height", from = from, to = to, duration = 240, easing = "out_cubic" },
      on_finished = function(reason)
        if reason == "completed" and anim == handle then
          anim, anim_target = nil, nil
          root.height = to
        end
      end,
    })
    if ok then anim = handle else anim_target = nil root.height = to end
  end
  morf.effect("kit.disclosure.height." .. ctl.id, function()
    local open = t.expanded
    local ch = content.layout_height or 0
    local h = math.max(1e-3, header_h + (open and ch or 0))
    if spec.animated == false then
      last_expanded, pending_open = open, false
      stop_anim()
      root.height = h
      return
    end
    local cur = props_lib.untracked(function() return root.layout_height end) or math.max(1e-3, header_h)
    if open ~= last_expanded then
      last_expanded, pending_open = open, false
      if open and ch <= 0.5 then
        stop_anim()
        pending_open = true
      else
        animate_to(cur, h)
      end
    elseif pending_open then
      if ch > 0.5 then
        pending_open = false
        animate_to(cur, h)
      end
    elseif not anim then
      root.height = h
    elseif anim_target and math.abs(h - anim_target) > 0.5 then
      animate_to(cur, h)
    end
  end, { owner = root })
  return root, t, ctl
end

return M
