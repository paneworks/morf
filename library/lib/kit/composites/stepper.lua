-- Horizontal multi-step wizard stepper with completed checkmarks, active
-- highlight, connector rails, and optional clickable step navigation.
local morf = require("morf")
local ui = require("morf.ui")
local widgets = require("lib.kit.widgets")
local tokens = require("lib.kit.tokens")
local style = require("lib.kit.style")

local function get(v) if type(v) == "function" then return v() end return v end

return function(spec)
  spec = spec or {}
  local steps = spec.steps or {}
  local n = #steps
  local W = spec.width or 480
  local cur_sig = morf.signal("kit.stepper.cur." .. tostring(spec), tonumber(spec.current) or 1)

  local function current()
    if type(spec.current) == "function" then return tonumber(spec.current()) or 1 end
    return cur_sig:get()
  end

  local function select_step(i)
    if spec.clickable == false then return end
    cur_sig:set(i)
    if spec.on_changed then spec.on_changed(i, steps[i]) end
  end

  local CIRCLE = 30
  local function step_x(i)
    local w = get(W)
    if n <= 1 then return w / 2 end
    local margin = 44
    return margin + (w - margin * 2) * (i - 1) / (n - 1)
  end

  local children = { id = spec.id, x = spec.x, y = spec.y, anchors = spec.anchors, width = W, height = 68 }

  for i = 1, n - 1 do
    children[#children + 1] = ui.Rect {
      x = function() return step_x(i) + CIRCLE / 2 + 6 end,
      y = CIRCLE / 2 - 1,
      width = function() return math.max(1, step_x(i + 1) - step_x(i) - CIRCLE - 12) end,
      height = 2, radius = 1,
      color = function()
        if i < current() then return tokens.color("accent_bg")() end
        return tokens.color("border")()
      end,
    }
  end

  for i, st in ipairs(steps) do
    local title = type(st) == "table" and (st.title or st.label or ("Step " .. i)) or tostring(st)
    local function done() return i < current() end
    local function active() return i == current() end
    local function radius()
      local br = tokens.shape("button_radius") or 9
      return br <= 2 and br or (CIRCLE / 2)
    end

    children[#children + 1] = ui.MouseArea {
      id = spec.id and (spec.id .. "-step-" .. i) or nil,
      x = function() return step_x(i) - 44 end, y = 0, width = 88, height = 66,
      cursor = spec.clickable == false and "default" or "pointer",
      accessible_role = "button", accessible_name = title,
      on_clicked = function() select_step(i) end,
      ui.Rect { x = 44 - CIRCLE / 2, y = 0, width = CIRCLE, height = CIRCLE, radius = radius,
        color = function()
          if done() or active() then return tokens.color("accent_bg")() end
          return tokens.color("card_bg")()
        end,
        border_width = function() return (done() or active()) and 0 or 1.5 end,
        border_color = tokens.color("border"),
        widgets.image { icon = "check", pixel_size = 16, anchors = { center_in = true },
          visible = done, color = tokens.color("accent_fg") },
        ui.Text { anchors = { fill = true }, visible = function() return not done() end,
          text = tostring(i), font_size = 13, font_weight = 700,
          color = function()
            return active() and tokens.color("accent_fg")() or tokens.color("window_fg")():alpha(style.dark() and 0.65 or 0.6)
          end,
          horizontal_alignment = "center", vertical_alignment = "center" } },
      ui.Text { x = 0, y = CIRCLE + 8, width = 88, height = 22, text = title,
        font_size = 12, font_weight = function() return active() and 700 or 500 end,
        color = function()
          if active() then return tokens.color("window_fg")() end
          return tokens.color("window_fg")():alpha(done() and 0.85 or 0.55)
        end,
        horizontal_alignment = "center", vertical_alignment = "center", elide = "right" },
    }
  end

  local node = ui.Item(children)
  local handle = {
    node = node,
    current = current,
    go = select_step,
    next = function() if current() < n then select_step(current() + 1) end end,
    prev = function() if current() > 1 then select_step(current() - 1) end end,
  }
  require("lib.kit.props").keep(node, handle)
  return node, handle
end
