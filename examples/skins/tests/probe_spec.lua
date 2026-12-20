-- A skin from outside morf's library (examples/skins/probe), copied into
-- the run's scratch site folder and chosen in the appearance file: the
-- Adwaita gallery and a desktop's bar both change to it live, and back.
--
--     MORF_SPEC_FILTER=probe_spec cargo test -p morf --test example_specs
local test = morf.test

local HERE = morf.paths.shell()
local FILES = { "skin.lua", "palette.lua", "tokens.lua", "motion.lua", "draw.lua" }

local function install()
  local site = morf.env("XDG_DATA_HOME") .. "/morf/site/skins/probe"
  morf.fs.mkdir(site, { parents = true })
  for _, name in ipairs(FILES) do
    morf.fs.write(site .. "/" .. name, morf.fs.read(HERE .. "/../probe/" .. name))
  end
end

local function choose(skin)
  local dir = morf.env("XDG_CONFIG_HOME") .. "/morf"
  morf.fs.mkdir(dir, { parents = true })
  morf.fs.write(dir .. "/appearance.json", '{ "skin": "' .. skin .. '" }')
end

local function count(id)
  local n = 0
  for _, node in ipairs(test.nodes()) do
    if node.id == id and node.visible then n = n + 1 end
  end
  return n
end

local function errors()
  local out = {}
  for _, e in ipairs(test.logs("warn")) do out[#out + 1] = tostring(e.message or e.text or e) end
  return table.concat(out, "\n")
end

-- Each configuration starts in base, takes the probe and gives it back.
local function round_trip(load)
  install()
  choose("base")
  load()
  test.settle(1500)
  test.eq(count("probe-button") + count("probe-switch"), 0, "the probe before it was chosen")
  choose("probe")
  test.wait(function() return count("probe-button") > 0 end, 5000, "the probe's buttons")
  test.settle(1500)
  local buttons, switches = count("probe-button"), count("probe-switch")
  choose("base")
  test.wait(function() return count("probe-button") == 0 end, 5000, "base's buttons again")
  test.settle(1500)
  test.eq(count("probe-switch"), 0, "base's switches again")
  test.eq(errors(), "", "warnings or errors were logged")
  return buttons, switches
end

test.it("turns the Adwaita gallery to the probe and back", function()
  local buttons = round_trip(function() test.load("../../apps/adwaita/app.lua", { size = { 1280, 900 } }) end)
  test.eq(buttons > 0, true, "the gallery drew no probe button")
end)

test.it("turns a desktop's bar to the probe and back", function()
  local buttons, switches = round_trip(function() test.load("../desk.lua", { size = { 1280, 720 } }) end)
  test.eq(buttons, 1, "the bar's launcher")
  test.eq(switches, 1, "the bar's Wi-Fi switch")
end)

test.it("jumps the switch's block and flashes a press", function()
  install()
  choose("probe")
  test.load("../desk.lua", { size = { 1280, 720 } })
  test.settle(1500)
  local block = test.get { id = "probe-switch" }
  local from = block.x
  test.click(1170 + 26, 6 + 16)
  test.advance(40)
  test.eq(test.get({ id = "probe-switch" }).x, from, "still in place a moment in")
  test.advance(100)
  local mid = test.get({ id = "probe-switch" }).x
  test.eq(mid, from - 12, "halfway after a third")
  test.settle(1000)
  test.eq(test.get({ id = "probe-switch" }).x, from - 24, "landed")
  test.press(8 + 48, 6 + 16)
  test.advance(16)
  test.eq(test.get({ id = "probe-flash" }).opacity > 0.9, true, "the flash")
  test.release(8 + 48, 6 + 16)
  test.settle(1000)
  test.eq(test.get({ id = "probe-flash" }).opacity, 0, "the flash let go")
end)
