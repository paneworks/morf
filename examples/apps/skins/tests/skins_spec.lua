-- The skins page (examples/apps/skins) in every shipped skin, light and
-- dark: it opens without an error, shows a card per skin, and a card
-- switches the skin live.
--
--     MORF_SPEC_FILTER=skins_spec cargo test -p morf --test example_specs
local test = morf.test

local function has(id)
  for _, node in ipairs(test.nodes()) do if node.id == id then return true end end
  return false
end

local function errors()
  local out = {}
  for _, level in ipairs { "error", "warn" } do
    for _, line in ipairs(test.logs(level)) do out[#out + 1] = tostring(line.message or line) end
  end
  return table.concat(out, "\n")
end

for _, skin in ipairs { "pixel", "tsugumori", "material" } do
  for _, scheme in ipairs { "light", "dark" } do
    test.it("draws the page in " .. skin .. ", " .. scheme, function()
      test.load("../film.lua", { size = { 1440, 900 }, env = { MORF_SKIN = skin, MORF_SCHEME = scheme } })
      test.settle(600)
      for _, id in ipairs { "skins-card-adwaita", "skins-card-pixel", "skins-card-tsugumori", "skins-card-material", "skins-primary" } do
        test.truthy(has(id), id .. " is missing")
      end
      test.snapshot("skins-" .. skin .. "-" .. scheme .. ".png")
      test.eq(errors(), "")
    end)
  end
end

test.it("pours a material press from where it went down", function()
  test.load("../film.lua", { size = { 1440, 900 }, env = { MORF_SKIN = "material" } })
  test.settle(600)
  local function sdfs()
    local n = 0
    for _, node in ipairs(test.nodes()) do if node.element == "Sdf" and node.visible then n = n + 1 end end
    return n
  end
  local before = sdfs()
  test.press("skins-primary")
  test.advance(150)
  local during = sdfs()
  test.release("skins-primary")
  test.settle(600)
  test.eq(during, before + 1)
  test.eq(sdfs(), before)
  test.eq(errors(), "")
end)

test.it("switches the skin from a card and keeps the cards", function()
  test.load("../film.lua", { size = { 1440, 900 }, env = { MORF_SKIN = "pixel" } })
  test.settle(600)
  test.click("skins-card-material")
  test.settle(1500)
  test.eq(test.ipc("skins-set"), "material")
  test.truthy(test.find { text = "Quiet greys, thin lines and pixel lettering for what is large" })
  test.eq(errors(), "")
end)
