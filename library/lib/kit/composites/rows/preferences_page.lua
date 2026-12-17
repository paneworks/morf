-- AdwPreferencesPage: `groups` (nodes, or group specs) scrolled in a
-- column clamped to 600 px and centred, 12 px in from the sides; `gap`
-- (24) between them and at the top and the foot. Scrolled, a shade lies
-- along its top edge (`variant`, "undershoot_top" by default).
-- `description` (`use_markup`) is a paragraph over the groups, from the
-- start unless `description_centered`. `banner` (a node) lies across the
-- top. `title`, `icon_name`, `name` and `use_underline` are what a
-- preferences dialog shows it by. The handle: `node`, `flick`, `add(group)`,
-- `insert(group, index)`, `remove(group)`, `get_group(i)`,
-- `scroll_to_top()`, `set_banner(node)`.
local ui = require("morf.ui")
local scroll = require("lib.kit.archetypes.scroll")

return function(spec)
  spec = spec or {}
  local W, H = spec.width or 400, spec.height or 400
  local inner = math.max(1, math.min(600, W - 24))
  local col = { gap = spec.gap or 24, width = inner, x = (W - inner) / 2, ui.Item { width = 1, height = 0 } }
  -- AdwPreferencesPage's banner (1.7): across the top, over the scroll.
  local banner = spec.banner
  local top = 0
  if banner then top = function() return banner.visible == false and 0 or (banner.layout_height or 0) end end
  if spec.description and spec.description ~= "" then
    local key = spec.use_markup and "markup" or "text"
    col[#col + 1] = require("lib.kit.widgets").label { id = spec.id and (spec.id .. "-description") or nil,
      [key] = spec.description, width = inner, wrap = true,
      horizontal_alignment = spec.description_centered and "center" or "left" }
  end
  local function built(group)
    if type(group) == "table" and group.kind == nil and (group.rows or group.title) then
      local s = {}
      for k, v in pairs(group) do s[k] = v end
      s.width = s.width or inner
      group = (require("lib.kit.composites").preferences_group(s))
    end
    return group
  end
  local groups = {}
  for _, group in ipairs(spec.groups or {}) do
    group = built(group)
    groups[#groups + 1] = group
    col[#col + 1] = group
  end
  local foot = ui.Item { width = 1, height = 0 }
  col[#col + 1] = foot
  local column = ui.Column(col)
  local scroller, flick = scroll.make("scrolled_window", { y = top, width = W,
    height = function() return H - (type(top) == "function" and top() or top) end,
    clip = true, focus_policy = "none", variant = spec.variant or "undershoot_top", column })
  local node = ui.Item { id = spec.id, x = spec.x, y = spec.y, width = W, height = H, scroller }
  if banner then ui.reparent(banner, node) banner.width = W end
  local handle = { node = node, flick = flick }
  -- Groups in place: `add` at the foot, `insert` at a position.
  local function restack()
    for _, g in ipairs(groups) do ui.reparent(g, column) end
    ui.reparent(foot, column)
  end
  function handle.add(group) group = built(group) groups[#groups + 1] = group ui.reparent(group, column) ui.reparent(foot, column) return group end
  function handle.insert(group, index)
    group = built(group)
    table.insert(groups, math.max(1, math.min(#groups + 1, index or (#groups + 1))), group)
    restack()
    return group
  end
  function handle.remove(group)
    for i, g in ipairs(groups) do if g == group then table.remove(groups, i) break end end
    ui.destroy(group, true)
  end
  function handle.get_group(i) return groups[i] end
  function handle.scroll_to_top() flick.content_y = 0 end
  function handle.get_banner() return banner end
  function handle.set_banner(b)
    if banner then ui.destroy(banner, true) end
    banner = b
    if b then ui.reparent(b, node) b.width = W end
  end
  function handle.get_title() return spec.use_underline and tostring(spec.title or ""):gsub("_(.)", "%1") or spec.title end
  function handle.get_icon_name() return spec.icon_name or spec.icon end
  function handle.get_name() return spec.name end
  return node, handle
end
