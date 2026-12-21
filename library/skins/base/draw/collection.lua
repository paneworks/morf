-- The default kit's Collection skin, in the Adwaita manner: plain rows
-- with a wash under the pointer and the selected wash on the chosen one; a
-- list box's rows split by hairlines, and as a `boxed_list` one rounded
-- card of them; column views with a dim header whose sort arrow turns,
-- stripes and the chosen row across every cell; tree rows with hairline
-- indent guides and a chevron that turns as a node opens; grid tiles and
-- flow box pills. Rows come in with a short rise and leave sliding away.
-- Its state drawings over the rows are skins.base.draw.collection_slots'.
local morf = require("morf")
local ui = require("morf.ui")

return function(S, theme, draw)
  local fade = draw.fade
  local P, R = theme.P, theme.radius
  local X = theme.extra or {}
  local SZ = theme.size
  local get, quick = draw.get, draw.quick
  local has = require("lib.kit.archetypes.press").has
  -- How a row comes (inserted) and goes (removed), on the tokens' row motions.
  local function row_motion()
    local enter, exit = draw.timing("row_enter"), draw.timing("row_exit")
    return { enter = { opacity = 0, translate_y = 10, duration = enter.duration, easing = enter.easing },
      exit = { opacity = 0, translate_x = -36, duration = exit.duration, easing = exit.easing } }
  end

  local function label_of(r)
    if type(r) == "table" then return tostring(r.label or r.name or r.title or r.text or r.key or "") end
    return tostring(r or "")
  end
  local function field(s, row, key)
    local r = s.row() or row
    return type(r) == "table" and r[key] or nil
  end
  --- A row's ground, a surface of `props` (its placement, `size`,
  --- `radius`): a stripe, and the washes it wears chosen, held and under the
  --- pointer as state layers, the keyboard's ring on the current row. A
  --- table's or a tree's chosen row takes the accent, as a file manager's
  --- does, a list's the selected wash, unless `chosen` gives its tone.
  local function ground(t, s, props, stripe, chosen)
    props.fill = function()
      local p = P()
      if stripe and s.index() % 2 == 0 then return fade(p.window_fg, p.dark and 0.025 or 0.02) end
      return fade(p.window_fg, 0)
    end
    props.states = { hover = draw.wash("hover"), press = draw.wash("active"), selected = chosen or function()
      local p = P()
      if s.layout == "table" or s.layout == "tree" then
        return fade(p.accent_bg, (p.dark and 0.32 or 0.16) + (s.hovered() and 0.05 or 0))
      end
      return fade(p.window_fg, p.wash.selected + (s.hovered() and 0.04 or 0))
    end }
    local function on() return s.selected() or s.current() end
    props.on = { hover = function() return s.hovered() and not on() end,
      press = function() return s.down() and not on() end, selected = on }
    props.focus = function() return t.visual_focus and s.current() end
    props.border = props.border or { width = 0 }
    return draw.surface(props)
  end
  -- A value as a cell shows it: whole numbers grouped by thousands.
  local function show(v)
    if type(v) ~= "number" then return tostring(v == nil and "" or v) end
    if v == math.floor(v) and math.abs(v) < 1e15 then
      local text = ("%d"):format(v)
      local sign, digits = text:match("^(-?)(%d+)$")
      digits = digits:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
      return sign .. digits
    end
    return ("%.1f"):format(v)
  end
  local EXT = { png = "image", jpg = "image", jpeg = "image", svg = "image", gif = "image", webp = "image",
    mp4 = "movie", mkv = "movie", webm = "movie", mov = "movie", mp3 = "music_note", flac = "music_note",
    ogg = "music_note", wav = "music_note", pdf = "picture_as_pdf", zip = "folder_zip", gz = "folder_zip",
    tar = "folder_zip", xz = "folder_zip", lua = "code", rs = "code", py = "code", js = "code", c = "code",
    h = "code", toml = "code", json = "code", md = "article", txt = "article", odt = "article", doc = "article" }
  local ICON_TONE = { folder = "accent", folder_open = "accent", image = "extra", movie = "error",
    music_note = "warning", picture_as_pdf = "error", folder_zip = "warning", code = "info", article = "dim" }
  local function is_folder(r) return type(r) == "table" and (r.is_dir or r.kind == "folder" or r.type == "folder") end
  local function file_icon(r, open)
    if type(r) == "table" and r.icon then return r.icon end
    if is_folder(r) then return open and "folder_open" or "folder" end
    local ext = label_of(r):match("%.([%w]+)$")
    return ext and EXT[ext:lower()] or "draft"
  end
  local function icon_color(name)
    return function()
      local p = P()
      local tone = ICON_TONE[name] or "dim"
      if tone == "dim" then return p.dim_fg end
      return p[tone] or p.accent
    end
  end
  -- A chevron that turns a quarter as its row opens -- animated only when
  -- the same row opens or closes, not when a recycled row is rebound.
  local function chevron(s, size, color, props)
    local holder = ui.Item { x = props.x, anchors = { vertical_center = true }, width = size, height = size,
      visible = props.visible, draw.icon("chevron_right", size, color, { anchors = { center_in = true } }) }
    local key, open
    morf.effect("kit.collection.chevron." .. tostring(holder), function()
      local r = s.row()
      local k, e = r and r.key, r and r.expanded or false
      local turn = e and 90 or 0
      if k == key and e ~= open then
        local m = draw.timing("turn")
        morf.animation.play { { node = holder, property = "rotation", to = turn, duration = m.duration, easing = m.easing } }
      else
        holder.rotation = turn
      end
      key, open = k, e
    end, { owner = holder })
    return holder
  end

  -- What shows when a collection has no rows (a layout's own delegate
  -- brings its own).
  local function empty(t, spec)
    if spec.delegate then return nil end
    return ui.Column { anchors = { center_in = true }, gap = 6, align = "center",
      visible = function() return (t.count or 0) == 0 and not spec.on_end_reached end,
      draw.icon(spec.empty_icon or "inbox", 32, function() return fade(P().dim_fg, 0.7) end),
      draw.text { text = spec.empty_text or "Nothing here", font_size = SZ.normal, color = function() return P().dim_fg end } }
  end

  -- -------------------------------------------------------------- rows --

  --- A list row: an icon, a title and a subtitle under it when the row is
  --- tall enough, a trailing value, a chevron for a row that leads on.
  --- `o`: `inset`, `radius`, `separator`, `chevron`, `number` (the index,
  --- for a long list), `stripe`.
  local function item_row(t, spec, o)
    local H = spec.row_height or 36
    local two = H >= 46
    return function(row, s)
      local function r(key) return field(s, row, key) end
      local inset = o.inset or 1
      local lead = 12 + inset
      local has_icon = function() return r("icon") ~= nil end
      local tx = function() return lead + (o.number and 44 or 0) + (has_icon() and 30 or 0) end
      local right = function() return 12 + inset + (o.chevron and 22 or 0) + ((r("trailing") or r("value")) and 70 or 0) end
      local node = ui.Item { anchors = { fill = true },
        ground(t, s, { anchors = { fill = true, margins = inset }, size = "small", radius = o.radius }, o.stripe),
        o.separator and ui.Rect { anchors = { left = true, right = true, bottom = true, left_margin = inset },
          height = 1, color = function() return P().border end,
          visible = function() return s.index() < s.count() end } or nil,
        o.number and draw.text { x = lead, width = 36, anchors = { vertical_center = true }, horizontal_alignment = "right",
          text = function() return tostring(s.index()) end, font_family = theme.mono, font_size = SZ.small,
          color = function() return P().dim_fg end } or nil,
        draw.icon(function() return r("icon") or "" end, 20, function() return P().window_fg end,
          { x = lead + (o.number and 44 or 0), anchors = { vertical_center = true }, visible = has_icon }),
        ui.Column { x = tx, anchors = { vertical_center = true }, gap = 2,
          draw.text { width = function() return math.max(0, s.width() - tx() - right()) end, elide = "right",
            text = function() return label_of(s.row() or row) end, font_size = SZ.normal,
            color = function() return P().window_fg end },
          two and draw.text { visible = function() return r("subtitle") ~= nil end,
            width = function() return math.max(0, s.width() - tx() - right()) end, elide = "right",
            text = function() return tostring(r("subtitle") or "") end, font_size = SZ.small,
            color = function() return P().dim_fg end } or nil },
        draw.text { anchors = { right = true, vertical_center = true, right_margin = 12 + inset + (o.chevron and 22 or 0) },
          text = function() return tostring(r("trailing") or r("value") or "") end, font_size = SZ.small,
          color = function() return P().dim_fg end },
        o.chevron and draw.icon("chevron_right", 18, function() return P().dim_fg end,
          { anchors = { right = true, vertical_center = true, right_margin = 8 + inset } }) or nil,
      }
      return node, function() end
    end
  end

  --- GtkListView: plain rows.
  S.list_view = { row = function(t, spec) return item_row(t, spec, {}) end, empty = empty }

  --- GtkListBox: rows split by hairlines; as a `boxed_list`, one card the
  --- height of its rows, each leading on with a chevron.
  S.list_box = {
    background = function(t, spec)
      if spec.delegate or not has(spec, "boxed_list") then return nil end
      local RH = spec.row_height or 50
      return draw.surface { width = function() return t.width end,
        height = function() return math.min(t.height or 0, (t.count or 0) * RH) end,
        size = "large", fill = function() return draw.card_fill(P()) end,
        border = { width = function()
          local p = P()
          if p.strong then return 2 end
          if X.halo and X.halo.lines then return 1 end
          return p.dark and 0 or 1
        end, color = function()
          local p = P()
          if p.strong then return p.border end
          if X.halo and X.halo.lines then return p.line_strong or p.border end
          return (p.shade or morf.color("#000006")):alpha(0.10)
        end },
        shadow = { color = function()
          local p = P()
          if p.strong or (X.halo and X.halo.lines) then return (p.shade or morf.color("#000006")):alpha(0) end
          return (p.shade or morf.color("#000006")):alpha(p.dark and 0.28 or 0.14)
        end, blur = 6, offset_y = 1 } }
    end,
    row = function(t, spec)
      if has(spec, "boxed_list") then
        return item_row(t, spec, { separator = true, chevron = spec.activatable ~= false, inset = 0, radius = 0 })
      end
      return item_row(t, spec, { separator = true, inset = 0, radius = 0 })
    end,
    empty = empty,
  }

  --- A grid tile: a large icon over its caption, the chosen one washed
  --- with an accent edge.
  S.grid_view = {
    row = function(t, spec)
      local CW, CH = spec.cell_width or 96, spec.cell_height or 96
      return function(row, s)
        local function r(key) return field(s, row, key) end
        local node = ui.Item { width = CW, height = CH,
          ground(t, s, { anchors = { fill = true, margins = 4 }, size = "large",
            border = { width = function() return (s.selected() or s.current()) and 2 or 0 end,
              color = function() return fade(P().accent_bg, 0.7) end } }, false,
            function() local p = P() return fade(p.accent_bg, p.dark and 0.24 or 0.14) end),
          ui.Item { anchors = { horizontal_center = true }, y = CH * 0.16, width = 40, height = 40,
            scale = function() return s.down() and 0.92 or (s.hovered() and 1.06 or 1) end,
            behavior = { scale = draw.timing("pop") },
            draw.icon(function() return r("icon") or "image" end, 36,
              function() local p = P() local tn = r("tone") return tn and p[tn] or p.accent end,
              { anchors = { center_in = true } }) },
          draw.text { x = 8, width = CW - 16, y = CH * 0.16 + 46, horizontal_alignment = "center", elide = "right",
            text = function() return label_of(s.row() or row) end, font_size = SZ.small,
            color = function() return P().window_fg end } }
        return node, function() end
      end
    end,
    empty = empty,
  }

  --- A flow box: pills that wrap, the chosen ones filled with the accent.
  S.flow_box = {
    row = function(t, spec)
      local CW, CH = spec.cell_width or 128, spec.cell_height or 44
      return function(row, s)
        local function on() return s.selected() or s.current() end
        local pill = not (R.small == 0 or (X.halo and X.halo.lines))
        local node = ui.Item { width = CW, height = CH,
          draw.surface { anchors = { fill = true, margins = 5 }, size = pill and "full" or "small",
            fill = draw.wash("button"),
            states = { hover = draw.wash("raised_hover"), press = draw.wash("checked"), selected = function()
              local p = P()
              return s.hovered() and p.accent_bg:mix(p.accent_fg, 0.1) or p.accent_bg
            end },
            on = { hover = function() return s.hovered() and not on() end,
              press = function() return s.down() and not on() end, selected = on },
            focus = function() return t.visual_focus and s.current() end,
            border = { width = function() return P().strong and 1 or 0 end } },
          draw.icon("check", 16, function() return P().accent_fg end,
            { x = 16, anchors = { vertical_center = true }, opacity = function() return on() and 1 or 0 end,
              behavior = { opacity = quick() } }),
          draw.text { anchors = { vertical_center = true }, x = function() return on() and 36 or 18 end, width = CW - 52,
            behavior = { x = draw.timing("glide") }, elide = "right",
            text = function() return label_of(s.row() or row) end, font_size = SZ.small, font_weight = 600,
            color = function() local p = P() return on() and p.accent_fg or p.window_fg end } }
        return node, function() end
      end
    end,
    empty = empty,
  }

  -- ------------------------------------------------------------ tables --

  --- A header cell: its title dim and bold, an arrow that turns between
  --- ascending and descending on the sorted column (and shows faintly on
  --- a sortable one under the pointer), a hairline under it and a grip at
  --- its edge.
  local function header(t, spec)
    return function(column)
      local numeric = column.align == "end" or column.key == "size"
      local sorted = function() return t.sort_column == column.key end
      return ui.Item { anchors = { fill = true },
        ui.Rect { anchors = { left = true, right = true, bottom = true }, height = 1, color = function() return P().border end },
        ui.Rect { anchors = { right = true, top = true, bottom = true, top_margin = 9, bottom_margin = 9 }, width = 1,
          color = function() return P().border end },
        draw.text { anchors = { fill = true, left_margin = 12, right_margin = 30 },
          vertical_alignment = "center", horizontal_alignment = numeric and "right" or "left",
          text = column.title or column.key, elide = "right", font_size = SZ.small, font_weight = 700,
          color = function() local p = P() return sorted() and p.window_fg or p.dim_fg end },
        draw.icon("arrow_upward", 16, function() return P().accent end,
          { anchors = { right = true, right_margin = 10, vertical_center = true },
            rotation = function() return t.sort_ascending and 0 or 180 end,
            opacity = function() return sorted() and 1 or 0 end,
            behavior = { rotation = draw.timing("sort"), opacity = quick() } }) }
    end
  end

  --- A table cell: the row's ground laid from the first cell across the
  --- whole row (stripes, the pointer's wash, the chosen wash), its value
  --- -- numbers to the right.
  local function cell_text(column, s, row, x, format)
    local numeric = column.align == "end" or column.key == "size"
    return draw.text { anchors = { fill = true, left_margin = x or 12, right_margin = numeric and 30 or 12 },
      vertical_alignment = "center",
      horizontal_alignment = numeric and "right" or "left", elide = "right", font_size = SZ.normal,
      text = function()
        local v = field(s, row, column.key)
        if format then return format(v) end
        return show(v)
      end,
      color = function() local p = P() return column.index == 1 and p.window_fg or p.dim_fg end }
  end
  local function row_ground(t, s)
    return ground(t, s, { width = function() return s.width() end, anchors = { top = true, bottom = true },
      size = "none" }, true)
  end
  local function table_cell(t, spec)
    return function(row, column, s)
      if column.index == 1 then
        return ui.Item { anchors = { fill = true }, row_ground(t, s), cell_text(column, s, row) }, function() end
      end
      return cell_text(column, s, row), function() end
    end
  end
  --- GtkColumnView: a header over the cells.
  S.column_view = { header = header, cell = table_cell, empty = empty }

  -- ------------------------------------------------------------- trees --

  local INDENT = 18
  --- What a tree row draws from `x0`: hairline guides down each level it
  --- sits in, the chevron, the icon and the label (a loading row: a
  --- spinner and its word).
  local function tree_parts(t, s, row, x0, width_of)
    local parts = {}
    for level = 1, 8 do
      parts[#parts + 1] = ui.Rect { x = x0 + (level - 1) * INDENT + 8, width = 1,
        anchors = { top = true, bottom = true }, color = function() return P().border end,
        visible = function() return s.depth() >= level end }
    end
    local function ix() return x0 + s.depth() * INDENT end
    parts[#parts + 1] = chevron(s, 18, function() return P().dim_fg end,
      { x = ix, visible = function() return s.expandable() end })
    parts[#parts + 1] = ui.Item { x = function() return ix() + 1 end, anchors = { vertical_center = true },
      width = 16, height = 16, visible = function() return s.loading() end,
      draw.motion.busy(16, function() return P().accent_bg end, { active = function() return s.loading() end }) }
    parts[#parts + 1] = draw.icon(function()
        local r = s.row() or row
        if type(r) == "table" and r.icon then return r.icon end
        if s.expandable() then return s.expanded() and "folder_open" or "folder" end
        return file_icon(r)
      end, 18,
      function()
        local r = s.row() or row
        local name = s.expandable() and "folder" or file_icon(r)
        return icon_color(name)()
      end,
      { x = function() return ix() + 20 end, anchors = { vertical_center = true },
        visible = function() return not s.loading() end })
    parts[#parts + 1] = draw.text { anchors = { vertical_center = true },
      x = function() return ix() + (s.loading() and 24 or 44) end,
      width = function() return math.max(0, width_of() - ix() - 52) end, elide = "right",
      text = function() return s.loading() and "Loading…" or label_of(s.row() or row) end, font_size = SZ.normal,
      color = function() local p = P() return s.loading() and p.dim_fg or p.window_fg end }
    return parts
  end
  local function tree_row(t, spec)
    return function(row, s)
      local node = ui.Item { anchors = { fill = true },
        ground(t, s, { anchors = { fill = true, margins = 1 }, size = "small" }) }
      for _, part in ipairs(tree_parts(t, s, row, 6, function() return s.width() end)) do ui.reparent(part, node) end
      return node, function() end
    end
  end
  --- GtkTreeExpander rows.
  S.tree_expander = { row = tree_row, empty = empty }


  -- Every row builder here carries how its rows come and go
  -- (lib.kit.archetypes.collection reads `motion` off a builder given as a table).
  for _, name in ipairs { "list_view", "list_box", "grid_view", "flow_box", "tree_expander" } do
    local build = S[name].row
    S[name].row = function(t, spec)
      local fn = build(t, spec)
      return setmetatable({ motion = row_motion() }, { __call = function(_, row, s) return fn(row, s) end })
    end
  end

  --- Any other collection: a row's label on the pointer's and the chosen
  --- row's washes; a column view's cells and header.
  S.Collection = {
    row = function(t, spec) return item_row(t, spec, {}) end,
    cell = table_cell, header = header, empty = empty,
  }
  for name, fill in pairs(require("skins.base.draw.collection_slots")(theme, draw)) do S.Collection[name] = fill end
end
