-- A sheet of every slot for every shipped skin: per skin, light and dark,
-- one picture per contract section (widgets, windows, shell) drawn by
-- library/tests/sheets.lua at a fixed size, its motion settled, held to
-- its baseline in snapshots/sheets (written when there is none, so a
-- missing one is drawn afresh). Skipped without a GPU; run with the test
-- fonts (`sh tools/test-fonts.sh DIR`) for the same pictures every time.
-- The baselines are drawn in the faces the project's nix shell gives
-- (`nix develop`); a skin whose sheets resolve to other faces is checked
-- but not held to them.
--
--     FONTCONFIG_FILE=... MORF_SPEC_FILTER=skin_slot_sheets nixLavapipe cargo test -p morf --test lua_specs

local test = morf.test

-- The faces each skin's baselines were drawn in.
local FACES = {
  base = "Adwaita Mono, Adwaita Sans, Material Symbols Rounded",
  adwaita = "Adwaita Mono, Adwaita Sans, Material Symbols Rounded",
  material = "IBM Plex Mono, Material Symbols Rounded, Roboto",
  pixel = "Jersey 10, Jersey 15, Jersey 20, Material Symbols Sharp, Pixel Operator, Pixel Operator Mono",
  tsugumori = "Material Symbols Sharp, Victor Mono",
}

local function errors()
  local out = {}
  for _, line in ipairs(test.logs("error")) do out[#out + 1] = tostring(line.message or line) end
  return table.concat(out, "\n")
end

for _, skin in ipairs { "base", "adwaita", "material", "pixel", "tsugumori" } do
  for _, scheme in ipairs { "light", "dark" } do
    test.it(("draws every slot of %s in %s"):format(skin, scheme), function()
      for _, section in ipairs { "widgets", "windows", "shell" } do
        local size = require("sheets").SIZE[section]
        test.load { source = require("sheets").SOURCE, size = { size.width, size.height },
          env = { SHEET_SKIN = skin, SHEET_SECTION = section } }
        test.prefer("color_scheme", scheme)
        test.prefer("contrast", "none")
        test.settle(2000)
        test.eq(test.ipc("problems"), "", section .. " samples that did not build")
        test.eq(test.ipc("overflow"), "", section)
        local name = ("sheets/%s-%s-%s.png"):format(skin, scheme, section)
        local faces = test.ipc("faces")
        if faces == FACES[skin] then
          test.snapshot(name, { baseline = true })
        else
          test.note(("%s not compared: drawn in %s, not %s"):format(name, faces, FACES[skin]))
        end
        test.eq(errors(), "", section)
      end
    end)
  end
end
