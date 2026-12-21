-- The rows a notification centre builds (the NotificationList archetype's
-- `section`, `group`, `undo` and `more`) in a skin's own words:
-- `look.title(text)` draws a heading from a binding, `look.dim` is the
-- quiet ink. Each returns the slot's drawing, `(t, spec)` to a builder.
local ui = require("morf.ui")

return function(draw, look)
  local function widgets() return require("lib.kit.widgets") end
  local function width(spec) return (spec.width or 380) - 2 * (spec.padding or 12) end
  local function round(id, icon, name, on_clicked)
    return widgets().button { id = id, icon = icon, variant = "flat circular", width = 28, height = 28,
      accessible_name = name, on_clicked = on_clicked }
  end
  local function flat(id, label, icon, w, on_clicked)
    return widgets().button { id = id, label = label, icon = icon, variant = "flat", width = w, height = 28,
      on_clicked = on_clicked }
  end
  local function part(id, suffix) return id and (id .. "-" .. suffix) or nil end
  local R = {}

  --- A section's heading: its title and count, its actions and its fold.
  function R.section(_, spec)
    return function(section, s)
      local tools = ui.Row { anchors = { right = true, vertical_center = true }, gap = 4 }
      for _, action in ipairs(section.actions or {}) do
        ui.reparent(flat(part(s.id, action.name), action.label, action.icon, nil, function() s.act(action.name) end),
          tools)
      end
      ui.reparent(round(part(s.id, "toggle"), "unfold_less", "Fold", function() s.toggle() end), tools)
      return ui.Item { id = s.id, width = width(spec), height = 32, accessible_role = "heading",
        accessible_name = s.title(),
        ui.Row { anchors = { left = true, vertical_center = true }, gap = 8, align = "center",
          look.title(s.title),
          draw.text { text = function() return tostring(s.count()) end, color = look.dim } },
        tools }
    end
  end

  --- A group's header over its rows, and what its page leaves out.
  function R.group(_, spec)
    return function(_, s)
      local w = width(spec)
      return ui.Column { gap = spec.spacing or 8,
        ui.Item { id = s.id, width = w, height = 32, accessible_role = "heading", accessible_name = s.title(),
          ui.Item { anchors = { left = true, vertical_center = true }, look.title(s.title) },
          ui.Row { anchors = { right = true, vertical_center = true }, gap = 4,
            round(part(s.id, "expand"), "expand_more", "Expand", function() s.toggle() end),
            round(part(s.id, "dismiss"), "close", "Dismiss", function() s.dismiss() end) } },
        s.rows,
        ui.Item { width = w, height = 28, visible = function() return s.hidden() > 0 end,
          flat(part(s.id, "more"), "Show more", nil, w, function() s.more() end) } }
    end
  end

  --- The row that brings the last dismissal back.
  function R.undo(_, spec)
    return function(s)
      return ui.Item { id = s.id, width = width(spec), height = 36,
        ui.Row { anchors = { left = true, vertical_center = true }, gap = 8, align = "center",
          draw.icon("undo", 18, look.dim),
          draw.text { color = look.dim, text = function() return ("%s · %d"):format(s.label(), s.count()) end } },
        ui.Item { anchors = { right = true, vertical_center = true }, width = 72, height = 28,
          flat(part(s.id, "button"), "Undo", nil, 72, function() s.restore() end) } }
    end
  end

  --- The row that asks the caller for more.
  function R.more(_, spec)
    return function(s)
      return ui.Item { id = s.id, width = width(spec), height = 36,
        flat(part(s.id, "button"), "Show more", "expand_more", width(spec), function() s.more() end) }
    end
  end
  return R
end
