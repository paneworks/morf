-- The base skin's password form (the AuthForm archetype): the field's box
-- (red-edged once refused, shaking), a disc in the ink for each character
-- typed, a spinner while it waits, the refusal's message under it and the
-- fingerprint reader's mark; a polkit dialog's form stands on a floating
-- ground, a lock screen's on nothing.
local ui = require("morf.ui")

return function(S, theme, draw)
  local H = require("skins.base.draw.desktop.parts")(theme, draw)
  local P, R, fade = theme.P, theme.radius, draw.fade

  local function inside(spec, size)
    local pad, high = spec.padding or 12, spec.field_height or 40
    return { right = true, top = true, right_margin = pad + 10, top_margin = pad + (high - size) / 2 }
  end

  S.AuthForm = {
    background = function(t, spec, node)
      if spec.widget == "auth_dialog" then return H.ground("float", { control = node }) end
      return ui.Item { anchors = { fill = true } }
    end,
    field = function(t, spec, node)
      local pad = spec.padding or 12
      local box = draw.surface { anchors = { left = true, right = true, top = true, left_margin = pad,
          right_margin = pad, top_margin = pad }, height = spec.field_height or 40, size = "medium",
        control = spec.widget ~= "auth_dialog" and node or nil,
        radius = R.medium or 9, fill = H.wash(0.08), border = { width = function() return t.phase == "failed" and 2 or 0 end,
          color = function() return P().destructive_bg end } }
      return H.shake(box, function() return t.shake end)
    end,
    dot = function()
      return function()
        return draw.surface { anchors = { fill = true }, size = "full", fill = function() return P().window_fg end }
      end
    end,
    spinner = function(t, spec)
      local function waiting() return t.phase == "pending" end
      local node = (draw.skins or S).spinner { size = 16, active = waiting, visible = waiting }
      return ui.Item { anchors = inside(spec, 16), width = 16, height = 16, z = 2, node }
    end,
    error = function(t, spec)
      local pad = spec.padding or 12
      return draw.text { anchors = { left = true, right = true, bottom = true, left_margin = pad, right_margin = pad },
        height = 20, font_size = theme.size.small, elide = "right", color = function() return P().destructive end,
        text = function()
          if t.phase == "locked" then return t.error ~= "" and t.error or "Too many attempts" end
          return t.error
        end }
    end,
    fingerprint = function(t, spec)
      return draw.icon("fingerprint", 20, function()
        local p = P()
        if t.finger == "matched" then return p.success_bg end
        if t.finger == "no_match" then return p.destructive_bg end
        if t.finger == "scanning" then return p.accent_bg end
        return fade(p.window_fg, 0.5)
      end, { anchors = inside(spec, 20), z = 2,
        visible = function() return t.fingerprint and t.phase ~= "pending" end })
    end,
    content = function() return ui.Item { anchors = { fill = true } } end,
  }
end
