-- The adwaita skin's field verbs (lib.kit.motion), libadwaita's and GNOME
-- Shell's own: a dragged tab rises on a soft shadow and follows the
-- pointer, let go on the swipe spring; AdwNavigationView dims the page
-- behind the one sliding over it, on the navigation spring; a notification
-- drops in as GNOME Shell's banner does; the lock screen's shield slides up
-- and away; the workspace indicator's pill widens as it arrives. Given the
-- skin's verbs `M` and its helpers: `motion(name)`, a motion token,
-- `shade(alpha)`, its shadow tone, and `corner(o, h)`, a plate's radius.
local ui = require("morf.ui")
local pose = require("skins.base.motion.pose")

return function(M, motion, shade, corner)
  local clamp, mix = pose.clamp, pose.mix

  local lifts = setmetatable({}, { __mode = "k" })
  -- The soft shadow a dragged item casts, under `node`, made once and hidden.
  local function lift_of(node)
    local field = lifts[node]
    if field then return field end
    field = ui.Sdf { z = -2, anchors = { fill = true }, visible = false, opacity = 0, fill_color = "transparent",
      shadow_color = function() return shade(0.2) end, shadow_blur = 10, shadow_offset_y = 3,
      ui.SdfShape { shape = "box", anchors = { fill = true },
        radius = function() return corner({ size = "medium" }, node.layout_height or 0) end } }
    ui.reparent(field, node)
    lifts[node] = field
    return field
  end

  --- Something held, `o.progress` lifted (0 at rest, 1 held): it follows
  --- `o.x`, `o.y` exactly and its shadow fades in under it, as a dragged
  --- AdwTabBar tab's; let go on the swipe spring.
  function M.drag(_, target, o)
    local node, p = pose.node(target), clamp(o.progress)
    if not node then return end
    local lift = lift_of(node)
    lift.visible = true
    local release = pose.after(o.release, function() if p == 0 then lift.visible = false end end)
    if not o.release and p == 0 then lift.visible = false end
    return pose.all({ { node, { translate_x = o.x, translate_y = o.y } }, { lift, { opacity = p } } }, release,
      motion("swipe"))
  end

  local dims = setmetatable({}, { __mode = "k" })
  -- AdwNavigationView's dimming over `page`, made once and hidden.
  local function dimming(page)
    local dim = dims[page]
    if dim then return dim end
    dim = ui.Sdf { z = 989, anchors = { fill = true }, visible = false, opacity = 0,
      fill_color = function() return shade(0.12) end, ui.SdfShape { shape = "box", anchors = { fill = true } } }
    ui.reparent(dim, page)
    dims[page] = dim
    return dim
  end

  --- A paged view between `pages.from` and `pages.to`, `o.progress` 0 to
  --- 1, `o.direction` 1 bringing `to` over and -1 taking `from` off: the
  --- page behind dims as it is covered and clears as it is uncovered, on
  --- the navigation spring; the dimming goes once it settles.
  function M.page(_, pages, o)
    local p = clamp(o.progress)
    local back, cover = pages.from, p
    if (o.direction or 1) < 0 then back, cover = pages.to, 1 - p end
    if not back then return pose.all({}, o.release) end
    local dim = dimming(back)
    dim.visible = true
    local function put_away() dim.visible, dim.opacity = false, 0 end
    if not o.release then
      pose.all { { dim, { opacity = cover } } }
      if cover == 0 then put_away() end
      return
    end
    local settled = p == 0 or p == 1
    return pose.all({ { dim, { opacity = cover } } }, pose.after(o.release, function() if settled then put_away() end end),
      motion("navigation"))
  end

  -- Where each side brings a notification in from.
  local FROM = { right = { 32, 0 }, left = { -32, 0 }, top = { 0, -32 }, bottom = { 0, 32 } }

  --- A notification arriving from `o.from` (`"top"` by default, as GNOME
  --- Shell's banners come), `o.progress` 0 to 1: it slides in and fades
  --- up on the banner's curve, which overshoots a little.
  function M.notify(_, target, o)
    local node, p = pose.node(target), clamp(o.progress)
    if not node then return end
    local from = FROM[o.from or "top"] or FROM.top
    return pose.all({ { node, { translate_x = from[1] * (1 - p), translate_y = from[2] * (1 - p), opacity = p } } },
      o.release, motion("banner"))
  end

  --- A lock giving way, `o.progress` 0 to 1 (gone): GNOME Shell's shield
  --- slides up by its height and fades.
  function M.unlock(_, target, o)
    local node, p = pose.node(target), clamp(o.progress)
    if not node then return end
    return pose.all({ { node, { translate_y = -(node.layout_height or 0) * p, opacity = 1 - p } } }, o.release,
      motion("unlock"))
  end

  --- A workspace indicator's mark arriving at `o.to`, `o.progress` 0 to 1:
  --- the pill widens from half its width and brightens, as GNOME Shell's
  --- workspace dot does.
  function M.workspace(_, target, o)
    local node, p = pose.node(target), clamp(o.progress)
    if not node then return end
    node.transform_origin_x, node.transform_origin_y = 0.5, 0.5
    return pose.all({ { node, { scale_x = mix(0.5, 1, p), opacity = mix(0.6, 1, p) } } }, o.release,
      motion("workspace"))
  end
end
