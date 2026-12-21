-- The composites and the archetypes draw no shaped rectangle: a plate with
-- corners, a border or a shadow is a field (lib.kit.draw), cut, edged and
-- lifted as the skin in use says. Nothing in lib/kit reads a skin's look
-- from `extra.halo`: the shape tokens say it.
--
--     MORF_SPEC_FILTER=kit_no_shaped_rects_spec cargo test -p morf --test lua_specs

local test = morf.test

-- The keys at the top of the table opening at `at` in `text`.
local function keys_at(text, at)
  local keys, depth, i = {}, 0, at
  while i <= #text do
    local c, two = text:sub(i, i), text:sub(i, i + 1)
    if c == '"' or c == "'" then
      i = i + 1
      while i <= #text and text:sub(i, i) ~= c do
        if text:sub(i, i) == "\\" then i = i + 1 end
        i = i + 1
      end
    elseif two == "--" then
      i = text:find("\n", i, true) or #text
    elseif two == "[[" then
      i = select(2, text:find("]]", i, true)) or #text
    elseif c == "{" or c == "(" or c == "[" then
      depth = depth + 1
    elseif c == "}" or c == ")" or c == "]" then
      depth = depth - 1
      if depth == 0 then break end
    elseif depth == 1 and c:match("[%a_]") and not text:sub(i - 1, i - 1):match("[%w_.]") then
      local word, sign = text:match("^([%a_][%w_]*)%s*(=?=?)", i)
      if sign == "=" then keys[#keys + 1] = word end
      i = i + #word - 1
    end
    i = i + 1
  end
  return keys
end

local function shaping(key)
  return key:match("radius$") or key == "border_width" or key:match("^shadow")
end

-- Where `text` (named `name`) builds a ui.Rect with corners, a border or a shadow.
local function shaped(text, name, out)
  for start, open, after in text:gmatch("()ui%.Rect%s*([{(])()") do
    local line_start = text:sub(1, start):match(".*\n()") or 1
    local at = after - 1
    if open == "(" then
      local var = text:match("^%(%s*([%a_][%w_]*)%s*%)", at)
      local brace = text:match("^%(%s*(){", at)
      if var then
        local _, e = text:find("local%s+" .. var .. "%s*=%s*{")
        at = e
      else
        at = brace
      end
    end
    if at and not text:sub(line_start, start - 1):find("--", 1, true) then
      for _, key in ipairs(keys_at(text, at)) do
        if shaping(key) then
          local _, lines = text:sub(1, start):gsub("\n", "")
          out[#out + 1] = ("%s:%d"):format(name, lines + 1)
          break
        end
      end
    end
  end
  return out
end

-- Every shaped ui.Rect the composites and archetypes under `dir` build.
local function scan(dir)
  local out, files = {}, {}
  for _, pattern in ipairs { "/composites/*.lua", "/composites/*/*.lua", "/archetypes/*.lua" } do
    for _, path in ipairs(morf.fs.glob(dir .. pattern)) do files[#files + 1] = path end
  end
  for _, path in ipairs(files) do
    shaped(morf.fs.read(path) or "", path:match("lib/kit/(.*)$") or path, out)
  end
  return table.concat(out, ", "), #files
end

-- The lines of `text` (named `name`) reading the `extra.halo` token.
local function halo_reads(text, name, out)
  local n = 0
  for line in (text .. "\n"):gmatch("([^\n]*)\n") do
    n = n + 1
    local code = line:gsub("%-%-.*$", "")
    if code:find("extra%(%s*[\"']halo[\"']") or code:find("extra%.halo") or code:find("extra%[%s*[\"']halo") then
      out[#out + 1] = ("%s:%d"):format(name, n)
    end
  end
  return out
end

test.it("finds a rectangle with corners, a border or a shadow", function()
  test.eq(table.concat(shaped(table.concat({
    'ui.Rect { radius = 2, color = "red" }',
    "ui.Rect { width = 4, ui.Text { radius = 3 } }",
    "local p = { top_left_radius = 1 }",
    "ui.Rect(p)",
    "ui.Rect({ shadow_blur = 4 })",
    "ui.Rect { height = 1, border_color = \"red\" }",
    "-- ui.Rect { radius = 9 }",
    "draw.surface { size = \"small\", radius = 4 }",
  }, "\n"), "t", {}), ", "), "t:1, t:4, t:5")
end)

test.it("draws no plate of the composites or the archetypes as a shaped rectangle", function()
  local hits, files = scan("library/lib/kit")
  test.truthy(files > 40, "the scan read no files")
  test.eq(hits, "")
end)

test.it("finds a read of extra.halo", function()
  test.eq(table.concat(halo_reads(table.concat({
    'local halo = tokens.extra("halo")',
    "local h = X.halo",
    "local lines = theme.extra.halo.lines",
    "-- tokens.extra('halo')",
  }, "\n"), "t", {}), ", "), "t:1, t:3")
end)

test.it("reads no skin's look from extra.halo anywhere in lib/kit", function()
  local out, files = {}, 0
  for _, pattern in ipairs { "/*.lua", "/*/*.lua", "/*/*/*.lua", "/*/*/*/*.lua" } do
    for _, path in ipairs(morf.fs.glob("library/lib/kit" .. pattern)) do
      files = files + 1
      halo_reads(morf.fs.read(path) or "", path:match("lib/kit/(.*)$") or path, out)
    end
  end
  test.truthy(files > 60, "the scan read no files")
  test.eq(table.concat(out, ", "), "")
end)
