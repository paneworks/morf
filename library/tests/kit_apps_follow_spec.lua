-- The example applications draw with the skin the appearance file names,
-- and the gallery's style menu previews each installed skin in its window.
local test = morf.test

local REPO = morf.paths.shell() .. "/../.."
local CONFIG = "/tmp/morf-apps-follow-" .. tostring(morf.process_id)

local function appearance(fields)
  local parts = {}
  for k, v in pairs(fields) do parts[#parts + 1] = ("%q: %q"):format(k, v) end
  assert(morf.fs.write(CONFIG .. "/morf/appearance.json", "{" .. table.concat(parts, ", ") .. "}", { parents = true }))
end

local function load(app)
  local path = REPO .. "/examples/apps/" .. app .. "/app.lua"
  test.load { source = ([==[
    morf.ipc.package = function() return require("lib.kit.live").active().package.id end
    assert(load(morf.fs.read(%q), "@app.lua"))()
  ]==]):format(path), size = { 1280, 900 }, runtime_path = { REPO .. "/examples/apps/" .. app },
    env = { XDG_CONFIG_HOME = CONFIG, MORF_SKIN = "", MORF_KIT_VARIANT = "" } }
  test.settle(1200)
end

local function errors()
  local out = {}
  for _, line in ipairs(test.logs("error")) do out[#out + 1] = tostring(line.message or line) end
  return table.concat(out, "\n")
end

for _, app in ipairs { "adwaita", "settings", "editor" } do
  for _, id in ipairs { "base", "adwaita" } do
    test.it("runs the " .. app .. " example in " .. id, function()
      appearance { skin = id }
      load(app)
      test.eq(test.ipc("package"), id)
      test.eq(errors(), "")
    end)
  end
end

test.it("previews a skin from the gallery's menu in its window only", function()
  appearance { skin = "base" }
  load("adwaita")
  test.click("gallery-style-button")
  test.settle(300)
  local item = test.find { text = "Adwaita (this window)" }
  test.truthy(item, "the menu does not list adwaita")
  test.click(item)
  test.settle(1500)
  test.eq(test.ipc("package"), "adwaita")
  test.eq(morf.json.decode(morf.fs.read(CONFIG .. "/morf/appearance.json")).skin, "base")
  test.eq(errors(), "")
end)

test.it("leaves nothing behind", function()
  morf.fs.remove(CONFIG, { recursive = true })
  test.eq(morf.fs.exists(CONFIG), false)
end)
