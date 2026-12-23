-- The pixel skin's type: Geist for what is read, Geist Pixel for what is
-- large -- titles, clocks, readings -- at its own size or a whole multiple
-- of it, so each of its pixels is a whole one of the screen's.
local M = {}

M.ui = "Geist, Inter, sans-serif"
M.mono = "Geist Mono, monospace"
M.display = "Geist Pixel Square, Geist Pixel, Geist, sans-serif"
--- The size at which one pixel of Geist Pixel is one of the screen's, and
--- the smallest size asked for that is set in it.
M.PIXEL = 1000 / 38
M.LARGE = 23

local function get(v) if type(v) == "function" then return v() end return v end

--- `size` as Geist Pixel is set: the nearest whole multiple of its own.
function M.whole(size) return M.PIXEL * math.max(1, math.floor(size / M.PIXEL + 0.45)) end

--- Sets the props of a `ui.Text` or `ui.TextInput` in Geist that ask for a
--- large size in Geist Pixel, drawn on whole pixels (`tokens.fit_text`).
function M.fit(props)
  local family, size = props.font_family, props.font_size
  if type(family) == "function" or (family ~= nil and family ~= M.ui and family ~= M.display) then return props end
  if type(size) == "function" then
    local function large() return (tonumber(get(size)) or 0) >= M.LARGE end
    local weight = props.font_weight
    props.font_size = function() local s = tonumber(get(size)) or 14 return large() and M.whole(s) or s end
    props.font_family = function() return large() and M.display or M.ui end
    props.font_weight = function() return large() and 400 or get(weight) or 400 end
    props.edge = function() return large() and "hard" or "smooth" end
  elseif (tonumber(size) or 0) >= M.LARGE then
    props.font_size, props.font_family, props.font_weight = M.whole(size), M.display, 400
    props.edge = "hard"
  end
  return props
end

return M
