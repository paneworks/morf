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

return function(spec)
  spec = spec or {}
  local activatable = spec.on_activated or spec.activatable_widget
  local chevron
  if spec.on_activated and spec.chevron ~= false and not spec.suffix and not spec.activatable_widget then
    chevron = widgets.image { icon = "chevron_right", pixel_size = 20, variant = "dim" }
  end
  local node, frame = rows.frame(spec, { suffix = chevron,
    on_clicked = activatable and function()
      if spec.activatable_widget then rows.activate(spec.activatable_widget) end
      if spec.on_activated then spec.on_activated() end
    end or nil })
  return node, frame
end
