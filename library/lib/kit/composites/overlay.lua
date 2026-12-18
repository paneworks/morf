-- Overlay container (GtkOverlay): stacks floating child nodes over a primary
-- child at standard edge/corner alignments with configurable margins.
local ui = require("morf.ui")

local function get(v) if type(v) == "function" then return v() end return v end

local ANCHOR_MAP = {
  top_start = { top = true, left = true },
  top_center = { top = true, horizontal_center = true },
  top_end = { top = true, right = true },
  center_start = { vertical_center = true, left = true },
  center = { center_in = true },
  center_end = { vertical_center = true, right = true },
  bottom_start = { bottom = true, left = true },
  bottom_center = { bottom = true, horizontal_center = true },
  bottom_end = { bottom = true, right = true },
}

local function make_anchors(align, mx, my)
  local base = ANCHOR_MAP[align or "bottom_end"] or ANCHOR_MAP.bottom_end
  local a = {}
  for k, v in pairs(base) do a[k] = v end
  if a.left then a.left_margin = mx end
  if a.right then a.right_margin = mx end
  if a.top then a.top_margin = my end
  if a.bottom then a.bottom_margin = my end
  return a
end

return function(spec)
  spec = spec or {}
  local root = ui.Item { id = spec.id, x = spec.x, y = spec.y, anchors = spec.anchors,
    width = spec.width, height = spec.height, clip = spec.clip ~= false, visible = spec.visible }
  local child_slot = ui.Item { anchors = { fill = true }, z = 0 }
  local overlay_slot = ui.Item { anchors = { fill = true }, z = 10 }
  ui.reparent(child_slot, root)
  ui.reparent(overlay_slot, root)

  if spec.child then ui.reparent(spec.child, child_slot) end

  local entries = {}
  local function add_overlay(entry)
    local node = type(entry) == "table" and entry.node or entry
    if not node then return end
    local align = type(entry) == "table" and entry.align or "bottom_end"
    local margin = type(entry) == "table" and entry.margin or 16
    local mx = type(entry) == "table" and (entry.margin_x or margin) or margin
    local my = type(entry) == "table" and (entry.margin_y or margin) or margin
    local z = type(entry) == "table" and entry.z or (10 + #entries)
    local holder = ui.Item { z = z, anchors = make_anchors(align, mx, my),
      width = function() return node.layout_width or get(node.width) or 0 end,
      height = function() return node.layout_height or get(node.height) or 0 end }
    ui.reparent(node, holder)
    ui.reparent(holder, overlay_slot)
    entries[#entries + 1] = { node = node, holder = holder }
    return holder
  end

  for _, entry in ipairs(spec.overlays or {}) do add_overlay(entry) end

  local handle = { node = root, add_overlay = add_overlay }
  function handle.remove_overlay(node)
    for i = #entries, 1, -1 do
      if entries[i].node == node then
        ui.destroy(entries[i].holder, true)
        table.remove(entries, i)
      end
    end
  end
  require("lib.kit.props").keep(root, handle)
  return root, handle
end
