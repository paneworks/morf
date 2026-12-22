-- The tsugumori skin's launchers and session screens on fields: a
-- launcher and a window switcher chamfered floats where the current entry
-- is marked by a plate with a lit bar or framed in the primary, hopping to
-- it in held steps; a password field chamfered and edged, red and jolting
-- once refused; a greeter's chosen user framed in the primary; keys as
-- chamfered faces; a backdrop's ground with faint scanlines.
local morf = require("morf")
local ui = require("morf.ui")

return function(S, theme, draw)
  local H = require("skins.tsugumori.draw.parts")(theme, draw)
  local P, fade = theme.P, draw.fade
  local get = H.get
  local kept

  --- A plate marked current: the primary's wash and a lit bar down its start.
  local function marked(props)
    props.size, props.fill = props.size or "small", H.tint(0.14)
    props[#props + 1] = H.rule("left", H.accent, { thick = 3, z = 2, glow = true })
    return draw.surface(props)
  end

  -- The caption's and the filters' rooms: the configuration's nodes, as they are.
  local function room(t, spec, y, h)
    local pad = spec.padding or 12
    return ui.Item { anchors = { left = true, right = true, left_margin = pad, right_margin = pad },
      y = function() return t[y] end, height = function() return t[h] end, visible = function() return t[h] > 0 end }
  end

  S.Launcher = {
    background = function() return H.ground("float") end,
    caption = function(t, spec) return room(t, spec, "caption_y", "caption_height") end,
    field = function(t, spec)
      local pad = spec.padding or 12
      return draw.surface { anchors = { left = true, right = true, left_margin = pad, right_margin = pad },
        y = function() return t.field_y end, height = spec.field_height or 44, size = "medium", fill = H.tint(0.06),
        border = { width = 1, color = H.line },
        draw.icon("search", 18, H.dim, { anchors = { left = true, vertical_center = true, left_margin = 12 } }) }
    end,
    filters = function(t, spec) return room(t, spec, "filters_y", "filters_height") end,
    highlight = function(t, spec)
      local pad, hop = spec.padding or 12, H.hop(3)
      return marked { anchors = { left = true, right = true, left_margin = pad, right_margin = pad },
        y = function() return t.current_y end, height = function() return t.current_height end,
        visible = function() return t.current > 0 end, behavior = { y = hop } }
    end,
    result = function()
      return function(_, entry, s)
        return ui.Item { anchors = { fill = true },
          draw.surface { anchors = { fill = true }, size = "small", visible = function() return s.hovered() end,
            fill = H.wash(0.05) },
          draw.app_icon(entry, "apps", 24, H.ink, { anchors = { left = true, vertical_center = true, left_margin = 12 } }),
          draw.lines({ gap = 0,
              anchors = { left = true, right = true, vertical_center = true, left_margin = 48, right_margin = 12 } }, {
            { text = function() local e = s.entry() return tostring(e.title or e.name or "") end, font_weight = 600 },
            { text = function() local e = s.entry() return tostring(e.subtitle or e.description or "") end,
              visible = function() local e = s.entry() return (e.subtitle or e.description) ~= nil end,
              font_size = theme.size.small, color = H.dim } }) }
      end
    end,
    empty = function(t, spec)
      return draw.text { text = tostring(spec.empty_text or "No results"):upper(), letter_spacing = 2, color = H.dim,
        y = function() return t.list_y + 24 end, anchors = { horizontal_center = true }, visible = function() return t.empty and t.query ~= "" end }
    end,
    content = function() return ui.Item { anchors = { fill = true } } end,
  }

  S.WindowSwitcher = {
    background = function() return H.ground("float") end,
    highlight = function(t, spec)
      local hop = H.hop(3)
      return draw.surface { x = function() return t.current_x - 4 end, y = function() return t.current_y - 4 end,
        width = function() return t.current_width + 8 end, height = function() return t.current_height + 8 end,
        size = "medium", visible = function() return t.current > 0 end, fill = H.tint(0.14),
        border = { width = 2, color = H.accent }, depth = { "glow", color = H.tint(0.5) },
        behavior = { x = hop, y = hop, width = hop, height = hop } }
    end,
    item = function(_, spec)
      local w = spec.item_width or 120
      return function(_, entry, s)
        return ui.Item { anchors = { fill = true },
          draw.surface { anchors = { fill = true }, size = "medium", fill = H.wash(0.06),
            visible = function() return s.hovered() and not s.current() end },
          ui.Column { anchors = { center_in = true }, gap = 8, align = "center",
            draw.app_icon(entry, "web_asset", 48, H.ink),
            draw.text { text = tostring(entry.app or entry.title or ""):upper(), width = w - 16, elide = "right",
              horizontal_alignment = "center", font_size = theme.size.small, letter_spacing = 1, color = H.dim } } }
      end
    end,
    title = function(t, spec)
      local pad = spec.padding or 16
      return draw.text { anchors = { left = true, right = true, bottom = true, left_margin = pad, right_margin = pad },
        height = spec.title_height or 32, horizontal_alignment = "center", vertical_alignment = "center",
        elide = "right", font_weight = 600, text = function() return t.title end }
    end,
    content = function() return ui.Item { anchors = { fill = true } } end,
  }

  local function inside(spec, size)
    local pad, high = spec.padding or 12, spec.field_height or 40
    return { right = true, top = true, right_margin = pad + 10, top_margin = pad + (high - size) / 2 }
  end
  S.AuthForm = {
    background = function(_, spec)
      if spec.widget == "auth_dialog" then return H.ground("float") end
      return ui.Item { anchors = { fill = true } }
    end,
    field = function(t, spec)
      local pad = spec.padding or 12
      local box = draw.surface { anchors = { left = true, right = true, top = true, left_margin = pad,
          right_margin = pad, top_margin = pad }, height = spec.field_height or 40, size = "medium", fill = H.tint(0.06),
        border = { width = function() return t.phase == "failed" and 2 or 1 end,
          color = function() return t.phase == "failed" and P().destructive_bg or H.line() end } }
      return H.shake(box, function() return t.shake end)
    end,
    dot = function()
      return function()
        return draw.surface { anchors = { fill = true }, size = "small", fill = H.accent }
      end
    end,
    spinner = function(t, spec)
      local node = draw.motion.busy(16, H.accent, { active = function() return t.phase == "pending" end,
        visible = function() return t.phase == "pending" end })
      return ui.Item { anchors = inside(spec, 16), width = 16, height = 16, z = 2, node }
    end,
    error = function(t, spec)
      local pad = spec.padding or 12
      return draw.text { anchors = { left = true, right = true, bottom = true, left_margin = pad, right_margin = pad },
        height = 20, font_size = theme.size.small, elide = "right", color = function() return P().destructive end,
        text = function()
          if t.phase == "locked" then return t.error ~= "" and t.error or "Too many attempts" end
          return t.error
        end }
    end,
    fingerprint = function(t, spec)
      return draw.icon("fingerprint", 20, function()
        local p = P()
        if t.finger == "matched" then return p.success_bg end
        if t.finger == "no_match" then return p.destructive_bg end
        if t.finger == "scanning" then return p.accent_fill end
        return fade(p.ink, 0.5)
      end, { anchors = inside(spec, 20), z = 2, visible = function() return t.fingerprint and t.phase ~= "pending" end })
    end,
    content = function() return ui.Item { anchors = { fill = true } } end,
  }

  S.Greeter = {
    background = function() return ui.Item { anchors = { fill = true } } end,
    user = function(_, spec)
      local size = spec.user_size or 96
      local face = math.floor(size * 0.66)
      return function(_, entry, s)
        local name = tostring(entry.name or entry.real_name or "")
        return ui.Column { anchors = { horizontal_center = true }, gap = 6, align = "center",
          draw.surface { width = face + 8, height = face + 8, size = "medium",
            border = { width = 2, color = function() return s.current() and P().accent_fill or fade(P().ink, 0) end },
            depth = { "glow", color = function() return s.current() and fade(P().accent_fill, 0.5) or fade(P().ink, 0) end },
            (draw.skins or S).avatar { text = name, size = face, custom_image = entry.avatar,
              anchors = { center_in = true } } },
          draw.text { text = name:upper(), letter_spacing = 1, font_weight = function() return s.current() and 700 or 400 end,
            elide = "right" } }
      end
    end,
    session = function(t)
      return ui.Row { anchors = { center_in = true }, gap = 6, align = "center",
        draw.icon("desktop_windows", 16, H.dim),
        draw.text { text = function() return t.session_name end, color = H.dim, font_size = theme.size.small },
        draw.icon("expand_more", 16, H.dim) }
    end,
    content = function() return ui.Item { anchors = { fill = true } } end,
  }

  S.Keyboard = {
    background = function() return H.ground("bar") end,
    key = function()
      return function(key)
        local function on() return key.accent or (key.lit and key.lit()) end
        local function ink() return on() and P().accent_ink or P().ink end
        local label = key.icon and draw.icon(key.icon, math.floor(key.height * 0.45), ink,
            { anchors = { center_in = true }, scale_x = key.mirror and -1 or 1 })
          or draw.text { anchors = { center_in = true }, text = key.label, color = ink,
            font_size = math.floor(key.height * (key.kind == "char" and 0.42 or 0.3)) }
        return draw.surface { anchors = { fill = true }, size = "small", fill_motion = H.hop(1),
          fill = function()
            local p = P()
            if key.down() then return p.accent_soft end
            if on() then return p.accent_fill end
            return fade(p.ink, key.dim and 0.06 or 0.12)
          end,
          border = { width = 1, color = function() return key.down() and P().accent_fill or fade(P().ink, 0.08) end },
          label,
          key.hint and draw.text { anchors = { top = true, right = true, top_margin = 3, right_margin = 4 },
            text = key.hint, color = H.dim, font_size = math.floor(key.height * 0.24) } or ui.Item {} }
      end
    end,
    preview = function() return function() return H.ground("float") end end,
    alternates = function() return function() return H.ground("float") end end,
    content = function() return ui.Item { anchors = { fill = true } } end,
  }

  S.Backdrop = {
    background = function(_, spec)
      return ui.Sdf(draw.edged { anchors = { fill = true }, fill_color = function() return get(spec.color) or P().window_bg end,
        ui.SdfShape { shape = "box", anchors = { fill = true }, scanline_period = 3, scanline_strength = 0.12 } })
    end,
    -- The image where its fit puts it is base's drawing, kept as it is.
    image = function(t, spec, node)
      if not kept then
        kept = {}
        require("skins.base.draw.desktop.backdrop")(kept, theme, draw)
      end
      return kept.Backdrop.image(t, spec, node)
    end,
    scrim = function(t)
      return draw.surface { anchors = { fill = true }, z = 1, size = "none", fill_motion = H.hop(2),
        fill = function() return morf.color("#000000"):alpha(t.dim) end }
    end,
    content = function() return ui.Item { anchors = { fill = true }, z = 2 } end,
  }
end
