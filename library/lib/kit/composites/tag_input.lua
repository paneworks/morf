-- Multi-tag input combining removable chips with an inline text entry.
local morf = require("morf")
local ui = require("morf.ui")
local widgets = require("lib.kit.widgets")
local chip = require("lib.kit.composites.chip").make
local tokens = require("lib.kit.tokens")
local style = require("lib.kit.style")

local props = require("lib.kit.props")
local read = props.read

local M = {}

function M.make(spec)
  spec = spec or {}
  local tags_changed = props.handler(spec, "on_tags_changed", "on_changed")
  local W = spec.width or 360
  local list = {}
  for i, v in ipairs(spec.tags or {}) do list[i] = tostring(v) end
  local tags_sig = morf.signal("kit.tag_input." .. tostring(spec), list)
  local rev = morf.signal("kit.tag_input.rev." .. tostring(spec), 0)

  local function notify()
    rev:set(rev:get() + 1)
    if tags_changed then tags_changed(tags_sig:get()) end
  end

  local function add_tag(raw)
    local t = tostring(raw or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if t == "" then return false end
    local cur = tags_sig:get()
    for _, existing in ipairs(cur) do
      if existing:lower() == t:lower() then return false end
    end
    local next_list = {}
    for i, v in ipairs(cur) do next_list[i] = v end
    next_list[#next_list + 1] = t
    tags_sig:set(next_list)
    notify()
    return true
  end

  local function remove_at(idx)
    local cur = tags_sig:get()
    if idx < 1 or idx > #cur then return end
    local next_list = {}
    for i, v in ipairs(cur) do if i ~= idx then next_list[#next_list + 1] = v end end
    tags_sig:set(next_list)
    notify()
  end

  local chip_flow = ui.Flex { direction = "row", wrap = true, gap = 6,
    width = function() return math.max(80, read(W) - 20) end, align = "center" }
  local built = {}

  local entry_node, input
  entry_node, input = widgets.entry {
    id = spec.id and (spec.id .. "-input") or nil,
    width = function() return math.max(80, read(W) - 20) end,
    height = 34,
    placeholder = spec.placeholder or "Add a tag and press Enter…",
    on_accepted = function(text)
      if add_tag(text) and input then input.text = "" end
    end,
  }

  morf.effect("kit.tag_input.chips." .. tostring(chip_flow), function()
    rev:get()
    for _, n in ipairs(built) do ui.destroy(n, true) end
    built = {}
    local cur = tags_sig:get()
    for i, label in ipairs(cur) do
      local c = chip {
        id = spec.id and (spec.id .. "-tag-" .. i) or nil,
        label = label, height = 28, selectable = false, closable = true,
        tone = spec.tone or "accent",
        on_removed = function() remove_at(i) end,
      }
      built[#built + 1] = c
      ui.reparent(c, chip_flow)
    end
  end, { owner = chip_flow })

  local body = ui.Column { x = 10, y = 10, gap = 8,
    width = function() return math.max(80, read(W) - 20) end,
    chip_flow,
    entry_node,
  }

  local node = ui.Rect {
    id = spec.id, x = spec.x, y = spec.y, anchors = spec.anchors,
    width = W,
    height = function() return math.max(82, (body.layout_height or 64) + 20) end,
    radius = function() return tokens.shape("card_radius") or 12 end,
    color = tokens.color("card_bg"),
    border_width = 1,
    border_color = function()
      return style.high_contrast() and tokens.color("window_fg")() or tokens.color("border")()
    end,
    body,
  }

  local handle = {
    node = node,
    input = input,
    tags = function() return tags_sig:get() end,
    add = add_tag,
    remove = remove_at,
  }
  require("lib.kit.props").keep(node, handle)
  return node, handle
end

return M
