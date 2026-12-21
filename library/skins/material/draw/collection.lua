-- The material skin's collection parts over base's rows, M3's: a lazy
-- tree's loading runs a linear indeterminate bar along the top; a list fed
-- page by page shows skeleton rows until its first come, else an empty
-- list its icon on a tonal disc; rows that carry a `section` get a sticky
-- subheader naming the current one's; more than one row chosen shows a
-- floating count; keyboard focus rings the whole view.
local morf = require("morf")
local ui = require("morf.ui")

return function(S, theme, draw)
  local P, fade, get = theme.P, draw.fade, draw.get
  local R, SZ = theme.radius, theme.size
  local C = S.Collection
  local function waiting(t, spec) return (t.count or 0) == 0 and spec.on_end_reached ~= nil end

  --- An empty view's icon on a tonal disc over its words.
  local function empty(t, spec)
    if spec.delegate then return nil end
    return ui.Column { anchors = { center_in = true }, gap = 12, align = "center",
      visible = function() return (t.count or 0) == 0 and not waiting(t, spec) end,
      draw.surface { width = 64, height = 64, size = "full", fill = function() return P().secondary_soft end,
        draw.icon(spec.empty_icon or "inbox", 32, function() return P().secondary_soft_ink end,
          { anchors = { center_in = true } }) },
      draw.text { text = spec.empty_text or "Nothing here", font_size = SZ.normal,
        color = function() return P().ink_dim end } }
  end
  for _, name in ipairs { "Collection", "list_view", "list_box", "grid_view", "flow_box", "column_view",
    "tree_expander" } do
    S[name].empty = empty
  end

  --- A linear indeterminate bar on its track along the top while a lazy
  --- tree node's children load.
  function C.loading(t, spec)
    if not spec.load_children then return nil end
    local function on()
      local rows = type(spec.tree_rows) == "function" and spec.tree_rows() or {}
      for _, row in ipairs(rows) do if tostring(row.key):match("::loading$") then return true end end
      return false
    end
    local lane = ui.Item { anchors = { left = true, right = true, top = true }, height = 4, z = 20, clip = true,
      visible = false,
      draw.surface { anchors = { fill = true }, size = "full", fill = function() return P().accent_soft end } }
    local tracks, running
    morf.effect("material.collection.loading." .. tostring(lane), function()
      local shown = on()
      lane.visible = shown
      if shown and not tracks then
        local bar
        bar, tracks = draw.motion.busy_bar(math.max(1, get(spec.width) or 300), 4, function() return P().accent_fill end)
        ui.reparent(bar, lane)
      end
      if shown and not running and not theme.reduced then
        running = morf.animation.play { loops = "forever", { parallel = tracks } }
      elseif not shown and running then
        running:stop()
        running = nil
      end
    end, { owner = lane })
    return lane
  end

  --- Skeleton rows, a disc and two bars each, until a paged list's first
  --- rows come.
  function C.placeholder_row(t, spec)
    if not spec.on_end_reached then return nil end
    local H = spec.row_height or 48
    local function ghost() return fade(P().ink, 0.08) end
    local column = ui.Column { anchors = { left = true, right = true, top = true }, z = 1,
      visible = function() return waiting(t, spec) end }
    for i = 1, 3 do
      ui.reparent(ui.Item { height = H, width = function() return t.width or 0 end,
        draw.surface { x = 16, y = (H - 24) / 2, width = 24, height = 24, size = "full", fill = ghost },
        draw.surface { x = 52, y = H / 2 - 9, height = 8, size = "full", fill = ghost,
          width = function() return math.max(0, ((t.width or 0) - 68) * (0.75 - 0.15 * (i % 2))) end },
        draw.surface { x = 52, y = H / 2 + 3, height = 6, size = "full", fill = ghost,
          width = function() return math.max(0, ((t.width or 0) - 68) * 0.4) end } }, column)
    end
    return column
  end

  --- A sticky subheader naming the current row's `section`, for rows that
  --- carry one.
  function C.section_header(t, spec)
    local rows = spec.rows
    if rows == nil then return nil end
    local function name()
      local i = tonumber(t.current) or 0
      local n = type(rows) == "table" and #rows or rows:len()
      if i < 1 or i > n then return nil end
      local row = type(rows) == "table" and rows[i] or rows:get(i)
      return type(row) == "table" and row.section ~= nil and tostring(row.section) or nil
    end
    return draw.surface { anchors = { left = true, right = true, top = true }, height = 28, z = 10, size = "none",
      fill = function() return P().surface end, visible = function() return name() ~= nil end,
      draw.text { x = 16, anchors = { vertical_center = true }, text = function() return name() or "" end,
        font_size = SZ.small, font_weight = 600, color = function() return P().accent_text end } }
  end

  --- A floating pill counting the chosen rows while more than one is.
  function C.footer(t)
    local function chosen()
      if type(t.selected) == "table" then return #t.selected end
      local n = 0
      for _ in tostring(t.selected or ""):gmatch("[^,]+") do n = n + 1 end
      return n
    end
    return draw.surface { anchors = { bottom = true, horizontal_center = true, bottom_margin = 12 }, z = 20,
      width = 120, height = 32, size = "full", depth = "shadow",
      fill = function() return P().surface_inverse end, visible = function() return chosen() > 1 end,
      draw.text { anchors = { center_in = true }, font_size = SZ.small, font_weight = 500,
        text = function() return ("%d selected"):format(chosen()) end,
        color = function() return P().ink_inverse end } }
  end

  --- The focus ring round the whole view while it has the keyboard.
  function C.content(t) return draw.ring(t, R.medium, "small")() end
end
