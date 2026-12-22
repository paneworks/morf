-- AdwExpanderRow: a row that opens on `rows` (nodes, or row specs with
-- `kind`) under it; `title`, `subtitle`, `title_lines`, `subtitle_lines`,
-- `expanded`, `on_expanded`, `on_collapsed`, `prefix` and `suffix` (a
-- node or a list, at the header's ends), `enable_expansion` and
-- `show_enable_switch` (a switch in the header that allows it: off, the
-- row shuts and stays shut; on, it opens), `on_enable_expansion(on)`. The
-- handle: `node`, `t`, `add_row`, `add_prefix`, `add_suffix`, `remove`,
-- `set_expanded`, `set_enable_expansion`. Ids: `<id>-switch`.
local ui = require("morf.ui")
local widgets = require("lib.kit.widgets")
local disclosure = require("lib.kit.archetypes.disclosure")
local rows = require("lib.kit.composites.rows")
local tokens = require("lib.kit.tokens")

local function list_of(v)
  if v == nil then return {} end
  if type(v) == "table" and getmetatable(v) == nil and v[1] ~= nil then return v end
  return { v }
end

local M = {}

function M.make(spec)
  local api = {}
  spec = require("lib.kit.props").settable(spec or {}, { "title", "subtitle", "title_lines", "subtitle_lines",
    "show_enable_switch" }, api)
  local W = spec.width or 360
  local H = rows.height_of(spec)
  local key = rows.key(spec, "expander")
  local list = ui.Column { gap = 0, width = W }
  local count = 0
  -- Each nested row after the first under a hairline in the card's shade.
  local function add(row)
    if count > 0 then ui.reparent(ui.Rect { width = W, height = tokens.hairline(), color = tokens.color("card_shade") }, list) end
    count = count + 1
    local node = rows.build(row, W)
    ui.reparent(node, list)
    return node
  end
  for _, row in ipairs(spec.rows or {}) do add(row) end
  local starts = ui.Row { x = 12, gap = 8, align = "center" }
  local ends = ui.Row { gap = 6, align = "center" }
  local start_w = morf.signal(key .. ".start", 0)
  local end_w = morf.signal(key .. ".end", 0)
  local node, t, ctl = disclosure.make("expander_row", { id = spec.id, width = W, header_height = H,
    title = spec.title, subtitle = spec.subtitle, title_lines = spec.title_lines, subtitle_lines = spec.subtitle_lines,
    expanded = spec.expanded, enable_expansion = spec.enable_expansion, accessible_name = spec.title,
    header_start = function() return start_w:get() end, header_end = function() return end_w:get() end,
    on_expanded = spec.on_expanded, on_collapsed = spec.on_collapsed, content = list })
  for _, n in ipairs(list_of(spec.prefix)) do ui.reparent(n, starts) end
  for _, n in ipairs(list_of(spec.suffix)) do ui.reparent(n, ends) end
  -- The switch at the end, there while `show_enable_switch` holds.
  local switch_slot = ui.Row { gap = 0, align = "center",
    visible = function() return rows.get(spec.show_enable_switch) == true end }
  ui.reparent(switch_slot, ends)
  require("lib.kit.props").fill(switch_slot, key .. ".switch", function()
    return rows.get(spec.show_enable_switch) == true
  end, function(on)
    if not on then return {} end
    return { widgets.switch { id = spec.id and (spec.id .. "-switch") or nil, accessible_name = spec.title,
      checked = function() return t.enable_expansion ~= false end,
      on_toggled = function(on)
        ctl.send("enable", on)
        if spec.on_enable_expansion then spec.on_enable_expansion(on) end
      end } }
  end)
  starts.y = function() return (H - (starts.layout_height or 0)) / 2 end
  ends.y = function() return (H - (ends.layout_height or 0)) / 2 end
  ends.x = function() return (rows.get(W) or 360) - 44 - (ends.layout_width or 0) end
  ui.reparent(starts, node)
  ui.reparent(ends, node)
  morf.effect(key .. ".room", function()
    local s, e = starts.layout_width or 0, ends.layout_width or 0
    start_w:set(s > 0 and s + 12 or 0)
    end_w:set(e > 0 and e + 12 or 0)
  end, { owner = node })
  local handle = { node = node, t = t }
  handle.add_row = add
  function handle.add_prefix(n) ui.reparent(n, starts) end
  function handle.add_suffix(n) ui.reparent(n, ends) end
  handle.add_action = handle.add_suffix
  function handle.remove(n) ui.destroy(n, true) end
  for k, f in pairs(api) do handle[k] = f end
  function handle.get_expanded() return t.expanded == true end
  function handle.get_enable_expansion() return t.enable_expansion ~= false end
  function handle.set_expanded(on) ctl.configure("expanded", on) end
  function handle.set_enable_expansion(on) ctl.send("enable", on) end
  return node, handle
end

return M
