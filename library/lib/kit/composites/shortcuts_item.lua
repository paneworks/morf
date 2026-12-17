-- AdwShortcutsItem: one shortcut as a row, its title (and subtitle) at
-- the start and its keys as keycaps at the end.
--
--     local node = composites.shortcuts_item {
--       title = "Save", subtitle = "The open file", accelerator = "Ctrl+S",
--       width = 360,
--     }
--
-- `accelerator` takes the shortcuts dialog's forms: a chord, a sequence
-- of chords apart by spaces, alternatives apart by `|` or as a list.
-- `direction` ("ltr", "rtl") keeps the item to one direction only;
-- `action_name` without an accelerator shows the action's (lib.kit.actions).
local ui = require("morf.ui")
local widgets = require("lib.kit.widgets")

local function make(spec)
  spec = spec or {}
  local W = spec.width or 360
  local H = spec.height or ((spec.subtitle and spec.subtitle ~= "") and 52 or 40)
  local chords = require("lib.kit.composites.shortcuts_dialog").chords
  -- With `action_name` and no accelerator: the action's own (lib.kit.actions).
  if not spec.accelerator and not spec.keys and spec.action_name then
    local actions = require("lib.kit.actions")
    local list = {}
    for i, accel in ipairs(actions.get_accels_for_action(spec.action_name)) do
      list[i] = actions.shortcut_of(accel):gsub("(%a)(%a*)", function(a, b) return a:upper() .. b end)
    end
    spec.accelerator = table.concat(list, "|")
  end
  local caps = ui.Row { gap = 4, align = "center", anchors = { right = true, right_margin = 8, vertical_center = true } }
  for a, sequence in ipairs(chords(spec.accelerator or spec.keys or "")) do
    if a > 1 then ui.reparent(widgets.label { text = "/", variant = "dim" }, caps) end
    for c, chord in ipairs(sequence) do
      if c > 1 then ui.reparent(widgets.label { text = "then", variant = "caption dim" }, caps) end
      ui.reparent(widgets.shortcut_label { accelerator = table.concat(chord, "+"), height = 24 }, caps)
    end
  end
  local titles = ui.Column { gap = 2, width = W * 0.55, anchors = { left = true, left_margin = 8, vertical_center = true },
    widgets.label { text = spec.title or "", width = W * 0.55, elide = "right" } }
  if spec.subtitle and spec.subtitle ~= "" then
    ui.reparent(widgets.label { text = spec.subtitle, width = W * 0.55, elide = "right", variant = "caption dim" }, titles)
  end
  local node = ui.Item { id = spec.id, x = spec.x, y = spec.y, anchors = spec.anchors, width = W, height = H,
    layout_direction = spec.direction, accessible_role = "list_item",
    accessible_name = (spec.title or "") .. ", " .. tostring(spec.accelerator or spec.keys or ""):gsub("|", " or "),
    titles, caps }
  return node, { node = node }
end

return { make = make }
