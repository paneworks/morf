-- Dusk (examples/skins/dusk), a package extending adwaita, copied into
-- the run's scratch site folder and chosen in the appearance file: the
-- gallery in it takes its palette and shape tokens, and its Buttons page
-- draws the notched plate and sinks under a press.
--
--     MORF_SPEC_FILTER=dusk_spec cargo test -p morf --test example_specs
local test = morf.test

local HERE = morf.paths.shell()
local FILES = { "skin.lua", "tokens.lua", "motion.lua", "draw.lua" }

-- The gallery, and what its kit's tokens hold.
local HOST = [==[
  require("app")
  local tokens = require("lib.kit.tokens")
  morf.ipc["dusk-tokens"] = function()
    local corner = tokens.shape("corner")
    return tostring(tokens.color("accent_bg")()), corner.small.kind, tokens.all().extra.plate_notch
  end
]==]

local function install()
  local site = morf.env("XDG_DATA_HOME") .. "/morf/site/skins/dusk"
  morf.fs.mkdir(site, { parents = true })
  for _, name in ipairs(FILES) do
    morf.fs.write(site .. "/" .. name, morf.fs.read(HERE .. "/../dusk/" .. name))
  end
  local dir = morf.env("XDG_CONFIG_HOME") .. "/morf"
  morf.fs.mkdir(dir, { parents = true })
  morf.fs.write(dir .. "/appearance.json", '{ "skin": "dusk" }')
end

local function errors()
  local out = {}
  for _, e in ipairs(test.logs("warn")) do out[#out + 1] = tostring(e.message or e.text or e) end
  return table.concat(out, "\n")
end

local function open(page)
  install()
  test.source(HOST, { size = { 1280, 900 }, runtime_path = { HERE .. "/../../apps/adwaita" } })
  test.prefer("color_scheme", "light")
  test.settle(1500)
  test.eq(test.ipc("gallery-skin"), "dusk")
  test.ipc("gallery-page", page)
  test.settle(1500)
end

-- The node `id` whose box holds the middle of the text `text`.
local function under(text, id)
  local label = test.get { text = text, visible = true }
  local x, y = label.x + label.width / 2, label.y + label.height / 2
  for _, node in ipairs(test.find_all { id = id }) do
    if x >= node.x and x <= node.x + node.width and y >= node.y and y <= node.y + node.height then
      return node
    end
  end
end

local function children(node, element)
  local out = {}
  for _, child in ipairs(test.nodes()) do
    if child.parent == node.handle and child.element == element then out[#out + 1] = child end
  end
  return out
end

test.it("takes its palette and shape tokens over adwaita's", function()
  open("buttons")
  local accent, corner, notch = test.ipc("dusk-tokens")
  test.eq(accent, "#b5461d", "the light accent")
  test.eq(corner, "chamfer", "a small corner")
  test.eq(notch, 10, "the plate's notch")
  test.prefer("color_scheme", "dark")
  test.settle(1500)
  test.eq((test.ipc("dusk-tokens")), "#b9541c", "the dark accent")
  test.eq(errors(), "", "warnings or errors were logged")
end)

test.it("draws a button's background as a notched field", function()
  open("buttons")
  for _, label in ipairs { "Regular", "Suggested", "Destructive" } do
    local plate = under(label, "dusk-plate")
    test.truthy(plate, label .. ": its plate")
    local fields = children(plate, "Sdf")
    test.eq(#fields, 1, label .. ": the plate's field")
    test.truthy(#children(fields[1], "SdfShape") >= 3, label .. ": its plate, hover and press layers")
  end
  test.eq(under("Flat", "dusk-plate"), nil, "a flat button keeps adwaita's ground")
  test.eq(errors(), "", "warnings or errors were logged")
end)

test.it("sinks a button while it is pressed", function()
  open("buttons")
  local plate = under("Regular", "dusk-plate")
  local function sink()
    for _, node in ipairs(test.find_all { id = "dusk-sink" }) do
      if node.x == plate.x and node.y == plate.y then return node end
    end
  end
  test.eq(sink().opacity, 0, "at rest")
  test.move(plate)
  test.press(plate)
  test.advance(200)
  test.truthy(sink().opacity > 0.9, "held down")
  test.release(plate)
  test.settle(1000)
  test.eq(sink().opacity, 0, "let go")
  test.eq(errors(), "", "warnings or errors were logged")
end)
