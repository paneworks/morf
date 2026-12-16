-- A configuration that loads the adwaita kit as `require("kit")` and draws
-- nothing, for `morf check --kit library/lib/kit/skins/adwaita/check.lua`.
-- The variant comes from MORF_KIT_VARIANT (unset: the desktop's preference).
local variant = morf.env("MORF_KIT_VARIANT")
if variant == false or variant == "" then variant = nil end
package.loaded.kit = require("lib.kit.skins.adwaita").make { variant = variant }
morf.surface.blend = package.loaded.kit.blend
-- The one root a configuration must have: empty.
require("morf.ui").Item { width = 1, height = 1 }
