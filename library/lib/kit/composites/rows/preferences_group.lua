-- AdwPreferencesGroup: a `title` and a `description` over `rows` (nodes,
-- or row specs with `kind`) boxed on the card with hairlines between, or
-- each on its own card with `separate_rows`; `header_suffix` a node at the
-- title's end, else the skin's `section_mark` (`caption` its words). The
-- handle: `node`, `add(row)`, `remove(node)`.
local ui = require("morf.ui")
local widgets = require("lib.kit.widgets")
local tokens = require("lib.kit.tokens")
local rows = require("lib.kit.composites.rows")
local skin = require("lib.kit.skin")

return function(spec)
  spec = spec or {}
  local W = spec.width or 360
  local col = { id = spec.id, width = W, gap = 6 }
  if spec.title then
    local head = ui.Item { width = W, height = 24,
      widgets.label { text = spec.title, x = 4, width = W - 8, elide = "right", variant = "heading",
        anchors = { vertical_center = true } },
      spec.header_suffix }
    if spec.header_suffix then
      spec.header_suffix.anchors = { right = true, vertical_center = true }
    else
      local mark = skin.find("section_mark")
      mark = type(mark) == "function" and mark { width = W, height = 24, title = spec.title, caption = spec.caption }
      if mark then ui.reparent(mark, head) end
    end
    col[#col + 1] = head
  end
  if spec.description then
    col[#col + 1] = widgets.label { text = spec.description, width = W - 8, x = 4, wrap = true, variant = "dim" }
  end
  -- The rows' column, on one card or each on its own; a hairline in the
  -- card's shade above each row but the first.
  local list = ui.Column { width = W, gap = spec.separate_rows and 12 or 0 }
  local placed = {}
  local function place(row)
    local node = rows.build(row, W)
    local entry = { node = node, row = node }
    if spec.separate_rows then
      entry.node = widgets.box { variant = "boxed_list", width = W, node }
    elseif #placed > 0 then
      entry.rule = ui.Rect { width = W, height = 1, color = tokens.color("card_shade") }
      ui.reparent(entry.rule, list)
    end
    ui.reparent(entry.node, list)
    placed[#placed + 1] = entry
    return node
  end
  col[#col + 1] = spec.separate_rows and list or widgets.box { variant = "boxed_list", width = W, list }
  for _, row in ipairs(spec.rows or {}) do place(row) end
  local node = ui.Column(col)
  node.accessible_role, node.accessible_name = "group", spec.title
  local handle = { node = node }
  handle.add = place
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
