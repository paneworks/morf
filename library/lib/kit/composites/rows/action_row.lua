-- AdwActionRow: a boxed-list row with a `title`, a `subtitle` under it,
-- prefixes (an `icon` first) before them and suffixes after, as the row
-- frame says (lib.kit.composites.rows). `on_activated` makes the row a
-- press, with a chevron at its end unless `chevron = false` or it has a
-- suffix; `activatable_widget` (a function, or a handle with `activate`,
-- `toggle` or `click`) is what activating it does too. The `property`
-- variant reads the subtitle as the value and the title as its name.
--
--     local node, row = composites.action_row { title = "About", on_activated = about }
--     row.set_subtitle("1.0") row.set_title("About Morf")
local widgets = require("lib.kit.widgets")
local rows = require("lib.kit.composites.rows")

local M = {}

function M.make(spec)
  spec = spec or {}
  local widget = spec.activatable_widget
  local activatable = spec.on_activated or widget
  local chevron
  if spec.on_activated and spec.chevron ~= false and not spec.suffix and not spec.activatable_widget then
    chevron = widgets.image { icon = "chevron_right", pixel_size = 20, variant = "dim" }
  end
  local node, frame = rows.frame(spec, { suffix = chevron,
    on_clicked = activatable and function()
      if widget then rows.activate(widget) end
      if spec.on_activated then spec.on_activated() end
    end or nil })
  function frame.get_activatable_widget() return widget end
  --- What activating the row does too; a row made without one or
  --- `on_activated` is not a press, and stays so.
  function frame.set_activatable_widget(w) widget = w end
  return node, frame
end

return M
