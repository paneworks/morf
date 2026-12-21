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
-- `direction` ("ltr", "rtl") keeps the item to one direction only, "none"
-- (the default) shows it in both;
-- `action_name` without an accelerator shows the action's (lib.kit.actions).
local ui = require("morf.ui")
local widgets = require("lib.kit.widgets")

local props = require("lib.kit.props")
local get = props.read

local M = {}

function M.make(given)
  local api = {}
  local spec = props.settable(given or {}, { "title", "subtitle", "accelerator", "direction", "action_name" }, api)
  local W = spec.width or 360
  local function sub() local s = get(spec.subtitle) return s ~= nil and s ~= "" and s or nil end
  local H = spec.height or function() return sub() and 52 or 40 end
  local chords = require("lib.kit.composites.shortcuts_dialog").chords
  -- The keys given, or with only `action_name` the action's own (lib.kit.actions).
  local function keys()
    local given_keys = get(spec.accelerator) or spec.keys
    if given_keys then return given_keys end
    local name = get(spec.action_name)
    if not name then return "" end
    local actions = require("lib.kit.actions")
    local list = {}
    for i, accel in ipairs(actions.get_accels_for_action(name)) do
      list[i] = actions.shortcut_of(accel):gsub("(%a)(%a*)", function(a, b) return a:upper() .. b end)
    end
    return table.concat(list, "|")
  end
  local caps = ui.Row { gap = 4, align = "center", anchors = { right = true, right_margin = 8, vertical_center = true } }
  props.fill(caps, "kit.shortcuts_item.caps." .. tostring(api), keys, function(accel)
    local out = {}
    for a, sequence in ipairs(chords(accel)) do
      if a > 1 then out[#out + 1] = widgets.label { text = "/", variant = "dim" } end
      for c, chord in ipairs(sequence) do
        if c > 1 then out[#out + 1] = widgets.label { text = "then", variant = "caption dim" } end
        out[#out + 1] = widgets.shortcut_label { accelerator = table.concat(chord, "+"), height = 24 }
      end
    end
    return out
  end)
  local function tw()
    local cw = caps.layout_width or 0
    return math.max(60, W - 16 - (cw > 0 and (cw + 12) or 0))
  end
  local titles = ui.Column { gap = 2, width = tw, anchors = { left = true, left_margin = 8, vertical_center = true },
    widgets.label { text = function() return get(spec.title) or "" end, width = tw, elide = "right" },
    widgets.label { text = function() return sub() or "" end, width = tw, elide = "right", variant = "caption dim",
      visible = function() return sub() ~= nil end } }
  local node = ui.Item { id = spec.id, x = spec.x, y = spec.y, anchors = spec.anchors, width = W, height = H,
    layout_direction = function()
      local d = get(spec.direction)
      return (d == "ltr" or d == "rtl") and d or ""
    end, accessible_role = "list_item",
    accessible_name = function() return (get(spec.title) or "") .. ", " .. (keys():gsub("|", " or ")) end,
    titles, caps }
  api.node = node
  props.keep(node, api)
  return node, api
end

return M
