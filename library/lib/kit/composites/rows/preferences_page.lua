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

local M = {}

function M.make(spec)
  local props = require("lib.kit.props")
  local api = {}
  local given = {}
  for k, v in pairs(spec or {}) do given[k] = v end
  if given.icon_name == nil then given.icon_name = given.icon end
  spec = props.settable(given, { "title", "icon_name", "name", "use_underline", "description", "use_markup",
    "description_centered" }, api)
  local G = function(v) if type(v) == "function" then return v() end return v end
  local W, H = spec.width or 400, spec.height or 400
  local inner = math.max(1, math.min(600, W - 24))
  local col = { gap = spec.gap or 24, width = inner, x = (W - inner) / 2, ui.Item { width = 1, height = 0 } }
  -- AdwPreferencesPage's banner (1.7): across the top, over the scroll.
  local banner = spec.banner
  local banner_rev, banner_revs = morf.signal(require("lib.kit.composites.rows").key(spec, "prefs_page.banner"), 0), 0
  local function top()
    banner_rev:get()
    if not banner or banner.visible == false then return 0 end
    return banner.layout_height or 0
  end
  -- The description over the groups, there while it has one, made again when set.
  local about = ui.Column { width = inner, gap = 0 }
  props.fill(about, require("lib.kit.composites.rows").key(spec, "prefs_page.description"), function()
    return { G(spec.description), G(spec.use_markup), G(spec.description_centered) }
  end, function(v)
    if v[1] == nil or v[1] == "" then return {} end
    return { require("lib.kit.widgets").label { id = spec.id and (spec.id .. "-description") or nil,
      [v[2] and "markup" or "text"] = tostring(v[1]), width = inner, wrap = true,
      horizontal_alignment = v[3] and "center" or "left" } }
  end)
  about.visible = function() local d = G(spec.description) return d ~= nil and d ~= "" end
  col[#col + 1] = about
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
    height = function() return H - top() end,
    clip = true, focus_policy = "none", variant = spec.variant or "undershoot_top undershoot_bottom", column })
  local node = ui.Item { id = spec.id, x = spec.x, y = spec.y, width = W, height = H, scroller }
  if banner then ui.reparent(banner, node) banner.width = W end
  local handle = { node = node, flick = flick }
  for k, f in pairs(api) do handle[k] = f end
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
    if banner and banner ~= b then ui.destroy(banner, true) end
    banner = b
    if b then ui.reparent(b, node) b.width = W end
    banner_revs = banner_revs + 1
    banner_rev:set(banner_revs)
  end
  --- The title as shown: with `use_underline`, without its underscores.
  function handle.shown_title()
    local t = api.get_title()
    if api.get_use_underline() then return (tostring(t or ""):gsub("_(.)", "%1")) end
    return t
  end
  return node, handle
end

return M
