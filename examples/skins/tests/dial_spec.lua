-- Dial (examples/skins/dial), a package whose Range is written in Lua,
-- copied into the run's scratch site folder and chosen in the appearance
-- file: the gallery's Inputs page in it turns its scale as a knob, by the
-- angle of a press round the dial, by the keys and by a screen reader.
--
--     MORF_SPEC_FILTER=dial_spec cargo test -p morf --test example_specs
local test = morf.test

local HERE = morf.paths.shell()
local FILES = { "skin.lua", "draw.lua", "range.lua" }

-- The gallery, and whether its Range is written in Lua.
local HOST = [==[
  require("app")
  morf.ipc["dial-lua"] = function() return require("lib.kit.archetype").is_lua("Range") end
]==]

local function install()
  local site = morf.env("XDG_DATA_HOME") .. "/morf/site/skins/dial"
  morf.fs.mkdir(site, { parents = true })
  for _, name in ipairs(FILES) do
    morf.fs.write(site .. "/" .. name, morf.fs.read(HERE .. "/../dial/" .. name))
  end
  local dir = morf.env("XDG_CONFIG_HOME") .. "/morf"
  morf.fs.mkdir(dir, { parents = true })
  morf.fs.write(dir .. "/appearance.json", '{ "skin": "dial" }')
end

-- What was logged as a warning or worse, past the layout's lints.
local function errors()
  local out = {}
  for _, e in ipairs(test.logs("warn")) do
    local text = tostring(e.message or e.text or e)
    if not text:match("^lint:") then out[#out + 1] = text end
  end
  return table.concat(out, "\n")
end

local function open()
  install()
  test.source(HOST, { size = { 1280, 900 }, runtime_path = { HERE .. "/../../apps/adwaita" } })
  test.settle(1500)
  test.eq(test.ipc("gallery-skin"), "dial")
  test.ipc("gallery-page", "controls")
  test.settle(1500)
end

local function scale() return test.accessible({ id = "gallery-scale" })[1] end

test.it("draws the scale as a dial run by a Range in Lua", function()
  open()
  test.eq(test.ipc("dial-lua"), true, "the Range is the dial's")
  local face = test.get { id = "gallery-scale-track" }
  test.eq(face.element, "Sdf", "its track is a field")
  test.eq(face.width, face.height, "a round dial")
  local row = scale()
  test.eq(row.role, "slider")
  test.near(row.value, 0.62, 1e-6, "the gallery's level")
  test.eq(row.minimum, 0)
  test.eq(row.maximum, 1)
  test.eq(errors(), "", "warnings or errors were logged")
end)

test.it("shows the pip over the body", function()
  open()
  local face = test.get { id = "gallery-scale-track" }
  local pip
  for _, node in ipairs(test.find_all { id = "dial-pip" }) do
    if node.x >= face.x and node.x + node.width <= face.x + face.width and node.y >= face.y
      and node.y + node.height <= face.y + face.height then pip = node end
  end
  test.truthy(pip, "a pip on the dial's face")
  local frame = test.frame { surface = face.surface }
  if not frame then return end
  local function at(node) return frame.pixel(node.x + node.width / 2, node.y + node.height / 2) end
  test.truthy(at(pip) ~= at(face), "the pip is drawn as the body")
end)

test.it("turns to where a press lands round the dial", function()
  open()
  local face = test.get { id = "gallery-scale-track" }
  local on = { surface = face.surface }
  local cx, cy, r = face.x + face.width / 2, face.y + face.height / 2, face.width / 2 - 4
  test.click(cx + r, cy, on)
  test.settle(200)
  test.near(scale().value, 225 / 270, 0.02, "three o'clock")
  test.click(cx, cy - r, on)
  test.settle(200)
  test.near(scale().value, 0.5, 0.02, "twelve o'clock")
  test.click(cx - r, cy, on)
  test.settle(200)
  test.near(scale().value, 45 / 270, 0.02, "nine o'clock")
  test.eq(errors(), "", "warnings or errors were logged")
end)

test.it("keeps the range's keys and screen reader", function()
  open()
  local face = test.get { id = "gallery-scale-track" }
  test.click(face.x + face.width / 2, face.y + 4, { surface = face.surface })
  test.settle(200)
  test.near(scale().value, 0.5, 1e-6, "pressed at twelve o'clock")
  test.truthy(scale().focused, "a press gives it the keys")
  test.key("Up")
  test.settle(100)
  test.near(scale().value, 0.51, 1e-6, "Up, a hundredth")
  test.key("Page_Down")
  test.settle(100)
  test.near(scale().value, 0.41, 1e-6, "Page Down, a tenth")
  test.key("End")
  test.settle(100)
  test.eq(scale().value, 1, "End")
  test.key("Home")
  test.settle(100)
  test.eq(scale().value, 0, "Home")
  test.accessible_action(scale(), "set_value", 0.25)
  test.settle(100)
  test.near(scale().value, 0.25, 1e-6, "set by a screen reader")
  test.accessible_action(scale(), "increment")
  test.settle(100)
  test.near(scale().value, 0.26, 1e-6, "incremented")
  test.eq(test.get({ id = "gallery-scale-value_label" }).text, "0.26")
  test.eq(errors(), "", "warnings or errors were logged")
end)
