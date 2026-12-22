-- AdwPreferencesGroup: a `title` and a `description` over `rows` (nodes,
-- or row specs with `kind`) boxed on the card with hairlines between, or
-- each on its own card with `separate_rows`; `header_suffix` a node at the
-- title's end, else the skin's `section_mark` (`caption` its words). The
-- handle: `node`, `add(row)`, `remove(node)`, `get_row(i)`,
-- `bind_model(list, create_row)` (rows made from a list or a binding of
-- one, again when it changes; `model` and `create_row` in the spec too).
local ui = require("morf.ui")
local widgets = require("lib.kit.widgets")
local tokens = require("lib.kit.tokens")
local rows = require("lib.kit.composites.rows")
local skin = require("lib.kit.skin")

local M = {}

function M.make(spec)
  local props = require("lib.kit.props")
  local api = {}
  spec = props.settable(spec or {}, { "title", "description", "header_suffix", "separate_rows" }, api)
  local G = rows.get
  local W = spec.width or 360
  local W_dyn = type(W) == "function"
  local function Wn() return G(W) or 360 end
  local key = rows.key(spec, "prefs_group")
  -- The title (with its suffix or the skin's mark) and the description,
  -- made again when one is set.
  local top = ui.Column { width = W, gap = 6 }
  local suffix
  props.fill(top, key .. ".head", function()
    return { G(spec.title), G(spec.description), G(spec.header_suffix) }
  end, function(v)
    local out = {}
    local title, description = v[1], v[2]
    suffix = v[3]
    if title then
      local mark
      if not suffix then
        local fn = skin.find("section_mark")
        mark = type(fn) == "function" and fn { width = W, height = 24, title = title, caption = spec.caption } or nil
      end
      local function head_h()
        local sh = suffix and (suffix.layout_height or (type(suffix.height) == "number" and suffix.height) or 0) or 0
        return math.max(24, sh)
      end
      local function title_w()
        local tail = 0
        if suffix then
          local sw = suffix.layout_width or (type(suffix.width) == "number" and suffix.width) or 0
          if sw > 0 then tail = sw + 12 end
        elseif mark then
          local mw = mark.layout_width or (type(mark.width) == "number" and mark.width) or 0
          if mw > 0 then tail = math.min(mw + 24, math.floor(Wn() * 0.45)) end
        end
        return math.max(40, Wn() - 8 - tail)
      end
      local head = ui.Item { width = W, height = head_h,
        widgets.label { text = tostring(title), x = 4, width = title_w, elide = "right", variant = "heading",
          anchors = { vertical_center = true } } }
      if suffix then
        suffix.anchors = { right = true, vertical_center = true }
        ui.reparent(suffix, head)
      elseif mark then
        ui.reparent(mark, head)
      end
      out[#out + 1] = head
    end
    if description then
      local desc_w = W_dyn and function() return math.max(1, Wn() - 8) end or (W - 8)
      out[#out + 1] = widgets.label { text = tostring(description), width = desc_w, x = 4, wrap = true, variant = "dim" }
    end
    return out
  end, { rescue = function() return { suffix } end })
  -- The rows, on one card or each on its own; a hairline in the card's
  -- shade above each row but the first. Set again, the rows are laid anew.
  local placed, list, separate = {}, nil, false
  local function attach(node)
    local entry = { node = node, row = node }
    if separate then
      entry.node = widgets.box { variant = "boxed_list", width = W, node }
    elseif #placed > 0 then
      entry.rule = ui.Rect { width = W, height = tokens.hairline(), color = tokens.color("card_shade") }
      ui.reparent(entry.rule, list)
    end
    ui.reparent(entry.node, list)
    placed[#placed + 1] = entry
    return node
  end
  local function place(row) return attach(rows.build(row, W)) end
  local body = ui.Column { width = W, gap = 0 }
  props.fill(body, key .. ".rows", function() return G(spec.separate_rows) == true end, function(on)
    separate = on
    list = ui.Column { width = W, gap = on and 12 or 0 }
    local old = placed
    placed = {}
    for _, e in ipairs(old) do attach(e.row) end
    return { on and list or widgets.box { variant = "boxed_list", width = W, list } }
  end, { rescue = function()
    local out = {}
    for _, e in ipairs(placed) do out[#out + 1] = e.row end
    return out
  end })
  for _, row in ipairs(spec.rows or {}) do place(row) end
  local node = ui.Column { id = spec.id, width = W, gap = 6, top, body }
  node.accessible_role, node.accessible_name = "group", function() return tostring(G(spec.title) or "") end
  local handle = { node = node }
  for k, f in pairs(api) do handle[k] = f end
  handle.add = place
  local bound_rows, binds = {}, 0
  --- Rows made from `list` (a table, or a function read as a binding) by
  --- `create(entry, index)`, again whenever it changes; nil unbinds.
  function handle.bind_model(model, create)
    if handle.unbind then handle.unbind() handle.unbind = nil end
    local function clear()
      for _, row in ipairs(bound_rows) do handle.remove(row) end
      bound_rows = {}
    end
    if model == nil then clear() return end
    binds = binds + 1
    local stop = morf.effect(("kit.prefs.group.model.%s.%d"):format(tostring(handle), binds), function()
      local now = type(model) == "function" and model() or model
      props.untracked(function()
        clear()
        for i, entry in ipairs(now or {}) do
          local row = create and create(entry, i) or entry
          if row then bound_rows[#bound_rows + 1] = place(row) end
        end
      end)
    end, { owner = node })
    handle.unbind = function() if stop then stop:dispose() end clear() end
  end
  if spec.model then handle.bind_model(spec.model, spec.create_row) end
  function handle.get_row(i) local e = placed[i] return e and e.row end
  function handle.get_separate_rows() return G(spec.separate_rows) == true end
  function handle.remove(n)
    for i, entry in ipairs(placed) do
      if entry.row == n or entry.node == n then
        table.remove(placed, i)
        if entry.rule then ui.destroy(entry.rule, true)
        elseif placed[i] and placed[i].rule then ui.destroy(placed[i].rule, true) placed[i].rule = nil end
        ui.destroy(entry.node, true)
        return
      end
    end
    ui.destroy(n, true)
  end
  return node, handle
end

return M
