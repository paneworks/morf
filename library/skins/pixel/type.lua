-- The pixel skin's type: bitmap faces, each set only at its own size or a
-- whole multiple of it, so one of its pixels is one of the screen's. A size
-- asked for takes the nearest face: Pixel Operator for captions and small
-- text, Jersey 10 for the interface, Jersey 15 and 20 for titles. A skin
-- that extends this one sets its own faces with `fitter`.
local M = {}

M.ui = "Jersey 10, Pixel Operator, monospace"
M.mono = "Pixel Operator Mono, monospace"
local SMALL = "Pixel Operator, Jersey 10, monospace"
local TITLE, DISPLAY = "Jersey 15, Pixel Operator, monospace", "Jersey 20, Pixel Operator, monospace"

--- Each face: its family, its size in px, its line in px, the largest size
--- asked for that takes it, and whether it has a `bold`.
M.faces = {
  caption = { family = SMALL, size = 16, line = 18, upto = 16.5, bold = true },
  body = { family = M.ui, size = 56 / 3, line = 22, upto = 23 },
  title = { family = TITLE, size = 27, line = 30, upto = 31 },
  display = { family = DISPLAY, size = 34, line = 38, upto = 45 },
}
local MONO = { family = M.mono, size = 16, line = 18, upto = 0, bold = true }

local function get(v) if type(v) == "function" then return v() end return v end

-- `face` as many times over as comes nearest to `size`.
local function multiple(face, size)
  local times = math.max(1, math.floor(size / face.size + 0.4))
  if times == 1 then return face end
  return { family = face.family, size = face.size * times, line = face.line * times, bold = face.bold }
end

--- A `fit_text` (`tokens.extra`) for `faces`, smallest first, the last of
--- them in whole multiples past its own size: it sets the props of a
--- `ui.Text` or `ui.TextInput` in one of them, drawn as its bitmap. The
--- first is the one text with no size gets unless `body` names another.
--- Text in a family that is none of theirs is left as it is.
function M.fitter(faces, body)
  local ours = { [M.mono] = true }
  for _, face in ipairs(faces) do ours[face.family] = true end
  body = body or faces[1]
  local function pick(size, mono)
    if mono then return multiple(MONO, size) end
    for _, face in ipairs(faces) do if size <= face.upto then return face end end
    return multiple(faces[#faces], size)
  end
  return function(props)
    local family = props.font_family
    if type(family) == "function" or (family ~= nil and not ours[family]) then return props end
    local mono, size, weight = family == M.mono, props.font_size, props.font_weight
    local function face() return pick(tonumber(get(size)) or body.size, mono) end
    local function heavy(f) return f.bold and (tonumber(get(weight)) or 400) >= 600 and 700 or 400 end
    if type(size) == "function" then
      props.font_size, props.font_family = function() return face().size end, function() return face().family end
      props.font_weight = function() return heavy(face()) end
    else
      local f = face()
      props.font_size, props.font_family = f.size, f.family
      if props.line_height == nil then props.line_height = f.line .. "px" end
      if type(weight) == "function" then props.font_weight = function() return heavy(f) end
      else props.font_weight = heavy(f) end
    end
    props.edge = "hard"
    return props
  end
end

local F = M.faces
--- This skin's own.
M.fit = M.fitter({ F.caption, F.body, F.title, F.display, { family = TITLE, size = 54, line = 60, upto = 61 },
  { family = DISPLAY, size = 68, line = 76, upto = 80 }, { family = DISPLAY, size = 34, line = 38, upto = 0 } }, F.body)

return M
