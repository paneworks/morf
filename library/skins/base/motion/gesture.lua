-- The base skin's gesture verbs (lib.kit.gesture feeds them): `dismiss` slides
-- a surface and fades it as it nears gone; `overscroll` runs a view on;
-- `drawer` is the spring a drawer's travel settles on.
local gesture = require("lib.kit.gesture")

return function(theme, draw, verbs)
  function verbs.dismiss(node, o)
    local along = o.axis == "y" and "translate_y" or "translate_x"
    local gone = math.min(1, o.progress or 0)
    return gesture.pose(node, { [along] = o.offset, opacity = 1 - gone * gone }, o.release, theme.motion.spring_gentle)
  end

  function verbs.overscroll(view, o)
    return gesture.pose(view, { [o.property] = o.rest - o.offset }, o.release, theme.motion.spring_gentle)
  end

  function verbs.drawer() return theme.motion.spring_gentle end
end
