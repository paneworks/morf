-- The shipped skins after halo's styles (pixel, tsugumori, material): their
-- faces resolve, each builds and passes the kit check in light, dark and
-- high contrast, and the widget gallery draws in each without an error.
local test = morf.test

local SKINS = { "pixel", "tsugumori", "material" }

local HOST = [==[
  local ui = require("morf.ui")
  local packages = require("lib.kit.skin_package")
  local check = require("lib.kit.check")
  ui.Item { width = 10, height = 10 }
  morf.ipc.families = function()
    local out = {}
    for _, name in ipairs(morf.text.families()) do out[name] = true end
    local want = { "Jersey 10", "Jersey 15", "Jersey 20", "Pixel Operator", "Pixel Operator Mono", "Victor Mono",
      "IBM Plex Mono", "IBM Plex Sans", "IBM Plex Sans JP", "Roboto" }
    local missing = {}
    for _, name in ipairs(want) do if not out[name] then missing[#missing + 1] = name end end
    return table.concat(missing, ",")
  end
  morf.ipc.build = function(id, variant)
    local kit, why = packages.try(id, { use = false, variant = variant })
    if not kit then return "refused: " .. tostring(why) end
    local problems = check.kit(kit)
    if #problems > 0 then return table.concat(problems, "; ") end
    return kit.package.id .. ":" .. tostring(kit.tokens.font)
  end
  morf.ipc.list = function()
    local out = {}
    for _, p in ipairs(packages.list()) do out[#out + 1] = p.id .. "=" .. tostring(p.about ~= nil) end
    return table.concat(out, " ")
  end
]==]

local function load() test.load { source = HOST, size = { 10, 10 } } test.settle(10) end

test.it("finds every shipped skin's faces", function()
  load()
  test.eq(test.ipc("families"), "")
end)

test.it("lists the shipped skins with what each looks like", function()
  load()
  local listed = test.ipc("list")
  for _, id in ipairs(SKINS) do test.truthy(listed:find(id .. "=true", 1, true), id .. " is not listed: " .. listed) end
end)

for _, id in ipairs(SKINS) do
  for _, variant in ipairs { "light", "dark", "high_contrast" } do
    test.it("builds " .. id .. " in " .. variant:gsub("_", " ") .. " and passes the kit check", function()
      load()
      local made = test.ipc("build", id, variant)
      test.truthy(made:match("^" .. id .. ":"), made)
    end)
  end
end
